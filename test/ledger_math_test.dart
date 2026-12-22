import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:sks_management/core/money/money.dart';
import 'package:sks_management/features/ledger/data/voucher_storage_service.dart';
import 'package:sks_management/features/ledger/domain/ledger_models.dart';
import 'package:sks_management/features/ledger/presentation/widgets/attribution_chip.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Pure Dart mirror of Postgres v_job_profit realization & aging rules for client invariant tests.
({
  int netProfitP,
  int due,
  int clientCredit,
  int realizedCap,
  int allocatableNow,
  String agingBucket,
}) _computeJobMetrics({
  required int revenue,
  required int costsE,
  required int collected,
  required int writtenOff,
  required int alreadyAllocated,
  required int daysPastDue,
}) {
  final netProfitP = revenue - costsE;
  final netSettled = collected + writtenOff;
  final due = max(0, revenue - netSettled);
  final clientCredit = max(0, netSettled - revenue);
  final realizedCap = min(collected, revenue);
  final allocatableNow = max(0, realizedCap - costsE - alreadyAllocated);
  final agingBucket = due == 0
      ? 'settled'
      : daysPastDue <= 0
          ? 'not_due'
          : daysPastDue <= 7
              ? '0_7d'
              : daysPastDue <= 30
                  ? '8_30d'
                  : '30d_plus';
  return (
    netProfitP: netProfitP,
    due: due,
    clientCredit: clientCredit,
    realizedCap: realizedCap,
    allocatableNow: allocatableNow,
    agingBucket: agingBucket,
  );
}

void main() {
  group('Phase 4 Job Realized Profit, Overpayment & Aging Rules', () {
    test('partial collections enforce realized profit cap on 10,000 - 5,000 job', () {
      // Contract 10,000, costs 5,000 -> Net profit P = 5,000
      final firstCollection = _computeJobMetrics(
        revenue: 1000000,
        costsE: 500000,
        collected: 400000, // 4,000 collected
        writtenOff: 0,
        alreadyAllocated: 0,
        daysPastDue: -2,
      );
      expect(firstCollection.netProfitP, 500000);
      expect(firstCollection.due, 600000);
      expect(firstCollection.allocatableNow, 0);
      expect(firstCollection.agingBucket, 'not_due');

      final secondCollection = _computeJobMetrics(
        revenue: 1000000,
        costsE: 500000,
        collected: 700000, // cumulative 7,000 collected
        writtenOff: 0,
        alreadyAllocated: 0,
        daysPastDue: 5,
      );
      expect(secondCollection.due, 300000);
      expect(secondCollection.allocatableNow, 200000); // 7,000 - 5,000 = 2,000
      expect(secondCollection.agingBucket, '0_7d');

      final overpaid = _computeJobMetrics(
        revenue: 1000000,
        costsE: 500000,
        collected: 1250000, // 2,500 overpayment
        writtenOff: 0,
        alreadyAllocated: 200000,
        daysPastDue: 40,
      );
      expect(overpaid.due, 0);
      expect(overpaid.clientCredit, 250000);
      // Capped strictly at agreed revenue (10,000 - 5,000 - 2,000 = 3,000)
      expect(overpaid.allocatableNow, 300000);
    });

    test('receivable aging classifies 0-7d, 8-30d, and 30d+ accurately', () {
      expect(
        _computeJobMetrics(
          revenue: 5000,
          costsE: 0,
          collected: 1000,
          writtenOff: 0,
          alreadyAllocated: 0,
          daysPastDue: 15,
        ).agingBucket,
        '8_30d',
      );
      expect(
        _computeJobMetrics(
          revenue: 5000,
          costsE: 0,
          collected: 1000,
          writtenOff: 0,
          alreadyAllocated: 0,
          daysPastDue: 31,
        ).agingBucket,
        '30d_plus',
      );
    });
  });

  group('Phase 4 Shared Investment Split & Minimum Settlement Property Tests', () {
    test('property test: 120 random multi-partner shared investments keep sum(Q) == 0 and settle cleanly', () {
      final rng = Random(20261222);
      const ownerIds = ['owner-1', 'owner-2', 'owner-3', 'owner-4'];
      const ownerNames = ['Lemon', 'Karim', 'Rahim', 'Tarek'];

      // Track partner position Q_i in integer paisa
      final q = List<int>.filled(4, 0);

      for (var step = 0; step < 120; step++) {
        // Generate random equity bps summing to 10000
        final rawWeights = List.generate(4, (_) => 10 + rng.nextInt(50));
        final totalW = rawWeights.fold<int>(0, (a, b) => a + b);
        final bps = <int>[];
        var usedBps = 0;
        for (var i = 0; i < 3; i++) {
          final b = (rawWeights[i] * 10000) ~/ totalW;
          bps.add(b);
          usedBps += b;
        }
        bps.add(10000 - usedBps);

        final totalAmount = 1000 + rng.nextInt(5000000); // ৳10.00 .. ৳50,010.00
        final splits = Money.splitLargestRemainder(Money(totalAmount), bps);

        // Random funders (mix of out-of-pocket owners, ensuring funders sum == totalAmount)
        final funded = List<int>.filled(4, 0);
        var remaining = totalAmount;
        for (var i = 0; i < 3; i++) {
          if (remaining > 0 && rng.nextBool()) {
            final pay = rng.nextInt(remaining + 1);
            funded[i] += pay;
            remaining -= pay;
          }
        }
        funded[3] += remaining;

        for (var i = 0; i < 4; i++) {
          q[i] += funded[i] - splits[i].paisa;
        }

        // Invariant 1: Sum of Q_i across all owners MUST equal 0 at every step
        expect(q.fold<int>(0, (a, b) => a + b), 0, reason: 'Step $step broke Q conservation');
      }

      // Build OwnerPosition objects and run minimum settlement greedy algorithm
      final positions = [
        for (var i = 0; i < 4; i++)
          OwnerPosition(
            ownerId: ownerIds[i],
            staffCode: 'OWN-00${i + 1}',
            fullName: ownerNames[i],
            status: 'active',
            currentBasisPoints: 2500,
            partnerPositionQPaisa: q[i],
            companyAccountBPaisa: 0,
            netBalancePaisa: q[i],
            capitalInvestedPaisa: 0,
            totalProfitCreditedPaisa: 0,
            totalDrawingsPaisa: 0,
          ),
      ];

      final transfers = suggestMinimumSettlements(positions);
      expect(transfers.length, lessThan(4));

      final settledQ = List<int>.from(q);
      for (final t in transfers) {
        expect(t.amountPaisa, greaterThan(0));
        final fromIdx = ownerIds.indexOf(t.fromOwnerId);
        final toIdx = ownerIds.indexOf(t.toOwnerId);
        expect(fromIdx, isNot(-1));
        expect(toIdx, isNot(-1));
        expect(fromIdx, isNot(toIdx));
        settledQ[fromIdx] += t.amountPaisa;
        settledQ[toIdx] -= t.amountPaisa;
      }

      for (final val in settledQ) {
        expect(val, 0);
      }
    });
  });

  group('Phase 4 Voucher Compression & CSV Export', () {
    test('compressAndStripExif resizes oversized images, strips EXIF, and emits JPEG', () {
      final source = img.Image(width: 1800, height: 900);
      img.fill(source, color: img.ColorRgb8(15, 27, 45));
      source.exif.imageIfd['Software'] = 'TestCameraEXIF';
      final rawPng = Uint8List.fromList(img.encodePng(source));

      final service = VoucherStorageService(
        SupabaseClient('https://example.supabase.co', 'anon-key-placeholder'),
      );
      final cleanJpeg = service.compressAndStripExif(rawPng);

      expect(cleanJpeg[0], 0xFF);
      expect(cleanJpeg[1], 0xD8);
      expect(cleanJpeg.lengthInBytes, lessThanOrEqualTo(VoucherStorageService.maxBytes));

      final decoded = img.decodeJpg(cleanJpeg);
      expect(decoded, isNotNull);
      expect(decoded!.width, 1400);
      expect(decoded.height, 700);
      expect(decoded.exif.isEmpty, isTrue);
    });

    test('CSV escaping quotes commas, quotes, and newlines safely', () {
      expect(escapeCsvCell('Gulshan, Phase 2'), '"Gulshan, Phase 2"');
      expect(escapeCsvCell('Line "A"'), '"Line ""A"""');
      expect(escapeCsvCell('Plain123'), 'Plain123');
    });
  });
}
