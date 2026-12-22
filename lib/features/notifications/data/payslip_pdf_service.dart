import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/money/money.dart';
import '../../workforce/domain/workforce_models.dart';

/// ASCII-safe currency formatting for Type1 Helvetica PDF rendering.
String formatPdfBdt(int paisa) {
  final raw = Money(paisa).format();
  return raw.replaceAll('৳', 'BDT ').replaceAll('−', '-');
}

class PayslipPdfService {
  PayslipPdfService(this._client);

  final SupabaseClient _client;

  Future<Uint8List> buildPayoutSlipPdf({
    required PayoutRecord payout,
    required String recipientName,
    required String recipientStaffCode,
    String? designation,
  }) async {
    final doc = pw.Document(
      title: 'SKS MANAGEMENT Salary Slip ${payout.payoutNo}',
      author: 'SKS MANAGEMENT',
    );

    final inkNavy = PdfColor.fromHex('#0F1B2D');
    final brass = PdfColor.fromHex('#9A7B3F');
    final paper = PdfColor.fromHex('#F7F6F2');
    final border = PdfColor.fromHex('#D9D6CE');
    final positive = PdfColor.fromHex('#1F6F4A');

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            pw.Container(
              padding: const pw.EdgeInsets.all(16),
              decoration: pw.BoxDecoration(
                color: inkNavy,
                borderRadius: pw.BorderRadius.circular(4),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'SKS MANAGEMENT',
                        style: pw.TextStyle(
                          color: PdfColors.white,
                          fontSize: 18,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        'OFFICIAL PAYOUT & SALARY VOUCHER RECEIPT',
                        style: pw.TextStyle(
                          color: brass,
                          fontSize: 9.5,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Text(
                        payout.payoutNo,
                        style: pw.TextStyle(
                          color: PdfColors.white,
                          fontSize: 13,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                      pw.Text(
                        'Status: ${payout.status.toUpperCase()}',
                        style: const pw.TextStyle(
                          color: PdfColors.grey300,
                          fontSize: 9.5,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 18),
            pw.Container(
              padding: const pw.EdgeInsets.all(14),
              decoration: pw.BoxDecoration(
                color: paper,
                border: pw.Border.all(color: border),
                borderRadius: pw.BorderRadius.circular(4),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'RECIPIENT',
                        style: const pw.TextStyle(
                          fontSize: 8.5,
                          color: PdfColors.grey700,
                        ),
                      ),
                      pw.SizedBox(height: 3),
                      pw.Text(
                        '$recipientName ($recipientStaffCode)',
                        style: pw.TextStyle(
                          fontSize: 12,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                      if (designation != null && designation.isNotEmpty)
                        pw.Text(
                          designation,
                          style: const pw.TextStyle(fontSize: 10),
                        ),
                    ],
                  ),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Text(
                        'PAYMENT DATE: ${payout.payoutDate}',
                        style: pw.TextStyle(
                          fontSize: 10,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                      pw.Text(
                        'CHANNEL: ${payout.channel} | KIND: ${payout.payoutKind.toUpperCase()}',
                        style: const pw.TextStyle(fontSize: 9.5),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 18),
            pw.Table(
              border: pw.TableBorder.all(color: border),
              children: [
                pw.TableRow(
                  decoration: pw.BoxDecoration(color: paper),
                  children: [
                    _cell('COMPONENT', bold: true),
                    _cell('AMOUNT (BDT)', bold: true, alignRight: true),
                  ],
                ),
                pw.TableRow(
                  children: [
                    _cell('Gross Earnings Settled'),
                    _cell(
                      formatPdfBdt(payout.grossSettledPaisa),
                      alignRight: true,
                    ),
                  ],
                ),
                pw.TableRow(
                  children: [
                    _cell('Less: Salary Advance Recovered'),
                    _cell(
                      payout.advanceRecoveredPaisa > 0
                          ? '-${formatPdfBdt(payout.advanceRecoveredPaisa)}'
                          : formatPdfBdt(0),
                      alignRight: true,
                    ),
                  ],
                ),
                pw.TableRow(
                  decoration: pw.BoxDecoration(
                    color: PdfColor.fromHex('#EBF5F0'),
                  ),
                  children: [
                    _cell('Net Cash Disbursed (${payout.channel})', bold: true),
                    _cell(
                      formatPdfBdt(payout.cashPaidPaisa),
                      bold: true,
                      alignRight: true,
                      color: positive,
                    ),
                  ],
                ),
              ],
            ),
            if (payout.notes != null && payout.notes!.trim().isNotEmpty) ...[
              pw.SizedBox(height: 14),
              pw.Text(
                'Notes: ${payout.notes}',
                style: const pw.TextStyle(fontSize: 10),
              ),
            ],
            pw.Spacer(),
            pw.Divider(color: border),
            pw.SizedBox(height: 6),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  'Hishab by: ${payout.createdByName} (${payout.createdByRole}) | v${payout.version}',
                  style: const pw.TextStyle(
                    fontSize: 8.5,
                    color: PdfColors.grey700,
                  ),
                ),
                pw.Text(
                  'Generated by SKS MANAGEMENT ERP',
                  style: const pw.TextStyle(
                    fontSize: 8.5,
                    color: PdfColors.grey700,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );

    return doc.save();
  }

  pw.Widget _cell(
    String text, {
    bool bold = false,
    bool alignRight = false,
    PdfColor? color,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: pw.Text(
        text,
        textAlign: alignRight ? pw.TextAlign.right : pw.TextAlign.left,
        style: pw.TextStyle(
          fontSize: 10.5,
          fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
          color: color,
        ),
      ),
    );
  }

  Future<void> shareOrDownloadPayslip({
    required PayoutRecord payout,
    required String recipientName,
    required String recipientStaffCode,
    String? designation,
  }) async {
    final bytes = await buildPayoutSlipPdf(
      payout: payout,
      recipientName: recipientName,
      recipientStaffCode: recipientStaffCode,
      designation: designation,
    );
    await Printing.sharePdf(
      bytes: bytes,
      filename: '${payout.payoutNo}_$recipientStaffCode.pdf',
    );
  }

  /// Optional upload to private Storage bucket (`payslips/<person_id>/<payout_no>.pdf`).
  Future<String?> archivePayslipToStorage({
    required PayoutRecord payout,
    required String recipientName,
    required String recipientStaffCode,
    String? designation,
  }) async {
    final bytes = await buildPayoutSlipPdf(
      payout: payout,
      recipientName: recipientName,
      recipientStaffCode: recipientStaffCode,
      designation: designation,
    );
    final path = '${payout.personId}/${payout.payoutNo}.pdf';
    await _client.storage.from('payslips').uploadBinary(
          path,
          bytes,
          fileOptions: const FileOptions(
            contentType: 'application/pdf',
            upsert: true,
          ),
        );
    return path;
  }
}
