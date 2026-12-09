import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../core/brand.dart';
import '../core/formatters.dart';

/// Koi bhi report => ek saaf PDF table (phone par hi banti hai, bina net bhi), phir share (WhatsApp / Drive / print).
/// Sab reports isi ek function se.
class ReportPdf {
  /// PDF ke default font me ₹ nahi hota, isliye "Rs.".
  static String rs(Object? amount) => Fmt.rupees(amount).replaceFirst('₹', 'Rs. ');

  static Future<Uint8List> build(String title, List<String> headers, List<List<String>> rows, {String? summary}) {
    final doc = pw.Document(title: title, author: Brand.companyName);
    final made = '${Fmt.date(Fmt.apiDate(Fmt.todayIndia()))} - ${rows.length} line';
    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(28),
      header: (ctx) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Text(Brand.companyName, style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
        pw.Text('$title - $made', style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
        if (summary != null) pw.Text(summary, style: const pw.TextStyle(fontSize: 10)),
        pw.SizedBox(height: 8),
      ]),
      footer: (ctx) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Text('Page ${ctx.pageNumber} / ${ctx.pagesCount}',
            style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600)),
      ),
      build: (ctx) => [
        pw.TableHelper.fromTextArray(
          headers: headers,
          data: rows,
          headerStyle: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
          headerDecoration: pw.BoxDecoration(color: PdfColor.fromInt(Brand.primary.toARGB32())),
          cellStyle: const pw.TextStyle(fontSize: 9),
          oddRowDecoration: const pw.BoxDecoration(color: PdfColors.grey100),
          cellPadding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3),
        ),
      ],
    ));
    return doc.save();
  }

  /// PDF bana ke share sheet kholo.
  static Future<void> share(String title, List<String> headers, List<List<String>> rows, {String? summary}) async {
    final bytes = await build(title, headers, rows, summary: summary);
    final name = '${title.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_')}_${Fmt.apiDate(Fmt.todayIndia())}.pdf';
    await SharePlus.instance.share(ShareParams(
      files: [XFile.fromData(bytes, mimeType: 'application/pdf', name: name)],
      fileNameOverrides: [name],
    ));
  }
}
