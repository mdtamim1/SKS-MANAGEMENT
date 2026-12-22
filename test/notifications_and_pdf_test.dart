import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sks_management/features/notifications/data/payslip_pdf_service.dart';
import 'package:sks_management/features/notifications/domain/notification_models.dart';
import 'package:sks_management/features/workforce/domain/workforce_models.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  group('Phase 6 PDF Payslip Generator', () {
    test('formatPdfBdt uses ASCII-clean Type1 grouping and minus sign', () {
      expect(formatPdfBdt(1400000), 'BDT 14,000.00');
      expect(formatPdfBdt(-300000), '-BDT 3,000.00');
      expect(formatPdfBdt(18540050), 'BDT 1,85,400.50');
    });

    test('buildPayoutSlipPdf emits valid vector PDF bytes with %PDF- header', () async {
      final service = PayslipPdfService(
        SupabaseClient('https://example.supabase.co', 'anon-key-placeholder'),
      );
      final payout = PayoutRecord(
        id: 'pay-1',
        payoutNo: 'PAY-261222-TEST',
        personId: 'staff-1',
        walletId: 'wallet-1',
        payoutDate: '2026-12-22',
        payoutKind: 'mixed',
        grossSettledPaisa: 800000,
        advanceRecoveredPaisa: 300000,
        cashPaidPaisa: 500000,
        channel: 'bKash',
        status: 'posted',
        notes: 'December salary and finishing bonus',
        createdByName: 'Lemon Owner',
        createdByRole: 'owner',
        lastEditedByName: 'Lemon Owner',
        lastEditedByRole: 'owner',
        lastEditedAt: DateTime.utc(2026, 12, 22, 10, 0),
        version: 1,
      );

      final bytes = await service.buildPayoutSlipPdf(
        payout: payout,
        recipientName: 'Kamrul Hasan',
        recipientStaffCode: 'STF-001',
        designation: 'Senior Technician',
      );

      expect(bytes.lengthInBytes, greaterThan(500));
      expect(ascii.decode(bytes.sublist(0, 5)), '%PDF-');
    });
  });

  group('Phase 6 Bilingual Notifications & Delivery Models', () {
    test('AppNotification switches EN and BN localization cleanly', () {
      final n = AppNotification.fromJson({
        'id': 'notif-1',
        'recipient_id': 'staff-1',
        'category': 'payout_received',
        'title_en': 'Salary / Payout Received',
        'title_bn': 'বেতন / পেমেন্ট সম্পন্ন হয়েছে',
        'body_en': 'Payout PAY-261222-TEST processed via bKash.',
        'body_bn': 'bKash মাধ্যমে PAY-261222-TEST পেমেন্ট সম্পন্ন হয়েছে।',
        'metadata': {'cash_paid_paisa': 500000},
        'created_at': '2026-12-22T04:00:00Z',
      });

      expect(n.isUnread, isTrue);
      expect(n.titleFor('en'), 'Salary / Payout Received');
      expect(n.titleFor('bn'), 'বেতন / পেমেন্ট সম্পন্ন হয়েছে');
      expect(n.bodyFor('bn'), contains('PAY-261222-TEST'));
    });

    test('NotificationDeliveryRecord parses queue and retry state accurately', () {
      final d = NotificationDeliveryRecord.fromJson({
        'id': 'del-1',
        'notification_id': 'notif-1',
        'channel': 'email',
        'status': 'failed',
        'attempt_count': 2,
        'last_error': 'Temporary DNS error',
        'updated_at': '2026-12-22T04:05:00Z',
        'created_at': '2026-12-22T04:00:00Z',
      });

      expect(d.channel, 'email');
      expect(d.status, 'failed');
      expect(d.attemptCount, 2);
      expect(d.lastError, 'Temporary DNS error');
    });
  });
}
