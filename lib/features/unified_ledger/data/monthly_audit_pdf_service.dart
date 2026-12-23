import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../../core/money/money.dart';
import '../domain/unified_models.dart';

String formatAuditBdt(int paisa, {bool showPlus = false}) {
  final raw = Money(paisa).format(showPlusSign: showPlus);
  return raw.replaceAll('৳', 'BDT ').replaceAll('−', '-');
}

/// Executive Full-Color Monthly Audit PDF builder & print service (#10).
class MonthlyAuditPdfService {
  static final _navy = PdfColor.fromHex('#0F1B2D');
  static final _brass = PdfColor.fromHex('#9A7B3F');
  static final _brassLight = PdfColor.fromHex('#FDF4E6');
  static final _paper = PdfColor.fromHex('#F7F6F2');
  static final _border = PdfColor.fromHex('#D9D6CE');
  static final _green = PdfColor.fromHex('#1F6F4A');
  static final _greenBg = PdfColor.fromHex('#EBF5F0');
  static final _red = PdfColor.fromHex('#A23B32');
  static final _redBg = PdfColor.fromHex('#FBECEB');
  static final _amber = PdfColor.fromHex('#9A6316');
  static final _slate = PdfColor.fromHex('#4A5568');

  Future<Uint8List> buildAuditPdf(MonthlyAuditReport report) async {
    final doc = pw.Document(
      title: 'SKS MANAGEMENT Monthly Audit - ${report.monthLabel}',
      author: 'SKS MANAGEMENT ERP',
    );

    final cb = report.cashBox;
    final pm = report.profitMerge;
    final mergedPos = pm.mergedNetProfitPaisa >= 0;

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        header: (ctx) => pw.Container(
          margin: const pw.EdgeInsets.only(bottom: 14),
          padding: const pw.EdgeInsets.all(14),
          decoration: pw.BoxDecoration(
            color: _navy,
            borderRadius: pw.BorderRadius.circular(4),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'SKS MANAGEMENT | MONTHLY OVERALL AUDIT',
                    style: pw.TextStyle(
                      color: PdfColors.white,
                      fontSize: 14,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.SizedBox(height: 3),
                  pw.Text(
                    'Period: ${report.monthLabel} (${report.periodStart} to ${report.periodEnd})',
                    style: pw.TextStyle(
                      color: _brass,
                      fontSize: 9.5,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ],
              ),
              pw.Container(
                padding:
                    const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: pw.BoxDecoration(
                  color: report.isMonthClosed ? _green : _amber,
                  borderRadius: pw.BorderRadius.circular(3),
                ),
                child: pw.Text(
                  report.isMonthClosed ? 'MONTH CLOSED' : 'LIVE AUDIT',
                  style: pw.TextStyle(
                    color: PdfColors.white,
                    fontSize: 8.5,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),
        footer: (ctx) => pw.Container(
          margin: const pw.EdgeInsets.only(top: 10),
          padding: const pw.EdgeInsets.only(top: 6),
          decoration: pw.BoxDecoration(
            border: pw.Border(top: pw.BorderSide(color: _border)),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'Generated: ${report.generatedAt} (Asia/Dhaka) | Official Color Print Report',
                style: pw.TextStyle(fontSize: 8, color: _slate),
              ),
              pw.Text(
                'Page ${ctx.pageNumber} of ${ctx.pagesCount}',
                style: pw.TextStyle(fontSize: 8, color: _slate),
              ),
            ],
          ),
        ),
        build: (ctx) => [
          // 1. Color Executive KPI Row
          pw.Row(
            children: [
              pw.Expanded(
                child: _kpiCard(
                  'MERGED NET ${mergedPos ? 'PROFIT' : 'LOSS'}',
                  formatAuditBdt(pm.mergedNetProfitPaisa, showPlus: true),
                  mergedPos ? _green : _red,
                  mergedPos ? _greenBg : _redBg,
                ),
              ),
              pw.SizedBox(width: 8),
              pw.Expanded(
                child: _kpiCard(
                  'WORK PROFIT',
                  formatAuditBdt(pm.worksProfitPaisa, showPlus: true),
                  pm.worksProfitPaisa >= 0 ? _green : _red,
                  _paper,
                ),
              ),
              pw.SizedBox(width: 8),
              pw.Expanded(
                child: _kpiCard(
                  'COMPANY INVEST & OVERHEAD',
                  formatAuditBdt(pm.companyInvestTotalPaisa),
                  _amber,
                  _brassLight,
                ),
              ),
              pw.SizedBox(width: 8),
              pw.Expanded(
                child: _kpiCard(
                  'CLOSING CASH BOX',
                  formatAuditBdt(cb.closingBalancePaisa),
                  cb.closingBalancePaisa >= 0 ? _navy : _red,
                  _paper,
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 14),

          // 2. Cash Box Reconciliation Table
          _sectionTitle('1. COMPANY CASH BOX RECONCILIATION'),
          pw.Table(
            border: pw.TableBorder.all(color: _border, width: 0.8),
            children: [
              _headerRow(['METRIC', 'DETAIL', 'AMOUNT (BDT)'], [_paper, _paper, _paper]),
              _kvRow('Opening Cash Box Balance', 'Carried forward prior to ${report.periodStart}', formatAuditBdt(cb.openingBalancePaisa)),
              _kvRow('Month Cash In (+)', 'Work client collections received', '+${formatAuditBdt(cb.cashInPaisa)}', color: _green),
              _kvRow('Work Expenses (Cash Box Out)', 'Direct box work expenses', '-${formatAuditBdt(cb.workExpBoxPaisa)}', color: _red),
              _kvRow('Salaries Paid (Cash Box Out)', 'Staff & manager cash box disbursements', '-${formatAuditBdt(cb.staffPaidBoxPaisa)}', color: _red),
              _kvRow('Bills & Expenses (Cash Box Out)', 'Paid utilities & purchases from box', '-${formatAuditBdt(cb.billsPaidBoxPaisa)}', color: _red),
              _kvRow('Owner Withdrawals (Cash Box Out)', 'Owner drawings taken from Company Box', '-${formatAuditBdt(cb.ownerDrawBoxPaisa)}', color: _red),
              pw.TableRow(
                decoration: pw.BoxDecoration(
                  color: cb.closingBalancePaisa >= 0 ? _greenBg : _redBg,
                ),
                children: [
                  _cell('Closing Cash Box Balance', bold: true),
                  _cell('Opening + In - Out', color: _slate),
                  _cell(
                    formatAuditBdt(cb.closingBalancePaisa),
                    bold: true,
                    alignRight: true,
                    color: cb.closingBalancePaisa >= 0 ? _green : _red,
                  ),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 14),

          // 3. Works Ledger Table
          _sectionTitle("2. WORK'S LEDGER (${report.works.length})"),
          if (report.works.isEmpty)
            _emptyNotice('No works dated inside ${report.monthLabel}.')
          else
            pw.Table(
              border: pw.TableBorder.all(color: _border, width: 0.8),
              children: [
                _headerRow(
                  ['CODE / WORK', 'CLIENT', 'CONTRACT', 'COST', 'COLLECTED', 'NET PROFIT', 'STATUS'],
                  List.filled(7, _paper),
                ),
                for (var i = 0; i < report.works.length; i++)
                  pw.TableRow(
                    decoration: i.isOdd ? pw.BoxDecoration(color: _paper) : null,
                    children: [
                      _cell('${report.works[i].workCode}\n${report.works[i].title}'),
                      _cell(report.works[i].clientName ?? '-'),
                      _cell(formatAuditBdt(report.works[i].contractAmountPaisa), alignRight: true),
                      _cell(formatAuditBdt(report.works[i].expensePaisa), alignRight: true, color: _amber),
                      _cell(formatAuditBdt(report.works[i].collectedPaisa), alignRight: true),
                      _cell(
                        formatAuditBdt(report.works[i].netProfitPaisa, showPlus: true),
                        bold: true,
                        alignRight: true,
                        color: report.works[i].netProfitPaisa >= 0 ? _green : _red,
                      ),
                      _cell(report.works[i].status.toUpperCase()),
                    ],
                  ),
              ],
            ),
          pw.SizedBox(height: 14),

          // 4. Managers & Staff Payroll Summary
          _sectionTitle('3. MANAGERS & STAFF PAYROLL (${report.workforce.length})'),
          if (report.workforce.isEmpty)
            _emptyNotice('No active managers or staff recorded.')
          else
            pw.Table(
              border: pw.TableBorder.all(color: _border, width: 0.8),
              children: [
                _headerRow(
                  ['NAME', 'ROLE', 'MONTHLY RATE', 'ACCRUED', 'PAID IN MONTH', 'PENDING END'],
                  List.filled(6, _paper),
                ),
                for (var i = 0; i < report.workforce.length; i++)
                  pw.TableRow(
                    decoration: i.isOdd ? pw.BoxDecoration(color: _paper) : null,
                    children: [
                      _cell(report.workforce[i].fullName, bold: true),
                      _cell(report.workforce[i].roleType.toUpperCase()),
                      _cell(formatAuditBdt(report.workforce[i].monthlySalaryPaisa), alignRight: true),
                      _cell(formatAuditBdt(report.workforce[i].accruedInMonthPaisa), alignRight: true),
                      _cell(formatAuditBdt(report.workforce[i].paidInMonthPaisa), alignRight: true, color: _green),
                      _cell(
                        formatAuditBdt(report.workforce[i].pendingEndPaisa),
                        bold: true,
                        alignRight: true,
                        color: report.workforce[i].pendingEndPaisa > 0 ? _red : _green,
                      ),
                    ],
                  ),
              ],
            ),
          pw.SizedBox(height: 14),

          // 5. Bills & Company Expenses
          _sectionTitle('4. BILLS & COMPANY EXPENSES (${report.billsExpenses.length})'),
          if (report.billsExpenses.isEmpty)
            _emptyNotice('No bills or company expenses recorded in ${report.monthLabel}.')
          else
            pw.Table(
              border: pw.TableBorder.all(color: _border, width: 0.8),
              children: [
                _headerRow(
                  ['DATE', 'SECTOR', 'CATEGORY', 'TITLE', 'SOURCE', 'STATUS', 'AMOUNT'],
                  List.filled(7, _paper),
                ),
                for (var i = 0; i < report.billsExpenses.length; i++)
                  pw.TableRow(
                    decoration: i.isOdd ? pw.BoxDecoration(color: _paper) : null,
                    children: [
                      _cell(report.billsExpenses[i].txDate),
                      _cell(report.billsExpenses[i].sector.toUpperCase()),
                      _cell(report.billsExpenses[i].category),
                      _cell(report.billsExpenses[i].title, bold: true),
                      _cell(report.billsExpenses[i].paymentSource.replaceAll('_', ' ')),
                      _cell(
                        report.billsExpenses[i].isPaid ? 'PAID' : 'UNPAID',
                        color: report.billsExpenses[i].isPaid ? _green : _red,
                        bold: true,
                      ),
                      _cell(formatAuditBdt(report.billsExpenses[i].amountPaisa), alignRight: true),
                    ],
                  ),
              ],
            ),
          pw.SizedBox(height: 14),

          // 6. Owners Monthly Ledger Summary
          _sectionTitle('5. OWNERS ACTIVITY & BALANCES (${report.owners.length})'),
          if (report.owners.isEmpty)
            _emptyNotice('No owners added yet.')
          else
            pw.Table(
              border: pw.TableBorder.all(color: _border, width: 0.8),
              children: [
                _headerRow(
                  ['OWNER', 'DEPOSIT', 'OWN WITHDRAW', 'BOX WITHDRAW', 'DIRECT SPEND', 'CLOSING BAL'],
                  List.filled(6, _paper),
                ),
                for (var i = 0; i < report.owners.length; i++)
                  pw.TableRow(
                    decoration: i.isOdd ? pw.BoxDecoration(color: _paper) : null,
                    children: [
                      _cell(report.owners[i].name, bold: true),
                      _cell(formatAuditBdt(report.owners[i].depositMonthPaisa), alignRight: true, color: _green),
                      _cell(formatAuditBdt(report.owners[i].ownerWithdrawMonthPaisa), alignRight: true, color: _red),
                      _cell(formatAuditBdt(report.owners[i].boxWithdrawMonthPaisa), alignRight: true, color: _amber),
                      _cell(formatAuditBdt(report.owners[i].directSpendMonthPaisa), alignRight: true),
                      _cell(
                        formatAuditBdt(report.owners[i].currentBalancePaisa, showPlus: true),
                        bold: true,
                        alignRight: true,
                        color: report.owners[i].currentBalancePaisa >= 0 ? _green : _red,
                      ),
                    ],
                  ),
              ],
            ),
        ],
      ),
    );

    return doc.save();
  }

  Future<void> printAuditColor(MonthlyAuditReport report) async {
    final bytes = await buildAuditPdf(report);
    await Printing.layoutPdf(
      name: 'SKS_Monthly_Audit_${report.month.substring(0, 7)}.pdf',
      onLayout: (_) async => bytes,
    );
  }

  Future<void> shareOrDownloadAudit(MonthlyAuditReport report) async {
    final bytes = await buildAuditPdf(report);
    await Printing.sharePdf(
      bytes: bytes,
      filename: 'SKS_Monthly_Audit_${report.month.substring(0, 7)}.pdf',
    );
  }

  pw.Widget _kpiCard(String label, String val, PdfColor fg, PdfColor bg) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(
        color: bg,
        border: pw.Border.all(color: fg, width: 0.9),
        borderRadius: pw.BorderRadius.circular(4),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            label,
            style: pw.TextStyle(
              fontSize: 7.5,
              fontWeight: pw.FontWeight.bold,
              color: _slate,
            ),
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            val,
            style: pw.TextStyle(
              fontSize: 11.5,
              fontWeight: pw.FontWeight.bold,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }

  pw.Widget _sectionTitle(String text) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 6),
      child: pw.Text(
        text,
        style: pw.TextStyle(
          fontSize: 10,
          fontWeight: pw.FontWeight.bold,
          color: _navy,
        ),
      ),
    );
  }

  pw.Widget _emptyNotice(String msg) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(
        color: _paper,
        border: pw.Border.all(color: _border, width: 0.8),
      ),
      child: pw.Text(msg, style: pw.TextStyle(fontSize: 9, color: _slate)),
    );
  }

  pw.TableRow _headerRow(List<String> titles, List<PdfColor> bgs) {
    return pw.TableRow(
      decoration: pw.BoxDecoration(color: _navy),
      children: [
        for (final t in titles)
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            child: pw.Text(
              t,
              style: pw.TextStyle(
                fontSize: 7.5,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.white,
              ),
            ),
          ),
      ],
    );
  }

  pw.TableRow _kvRow(String k, String d, String v, {PdfColor? color}) {
    return pw.TableRow(
      children: [
        _cell(k, bold: true),
        _cell(d, color: _slate),
        _cell(v, alignRight: true, bold: true, color: color),
      ],
    );
  }

  pw.Widget _cell(
    String text, {
    bool bold = false,
    bool alignRight = false,
    PdfColor? color,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      child: pw.Text(
        text,
        textAlign: alignRight ? pw.TextAlign.right : pw.TextAlign.left,
        style: pw.TextStyle(
          fontSize: 8.5,
          fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
          color: color,
        ),
      ),
    );
  }
}
