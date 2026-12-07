import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../core/app_utils.dart';
import '../models/models.dart';

/// Builds an 80mm thermal-style receipt as PDF and prints / downloads it.
/// Works on Android and Web (the browser print dialog / file download).
class ReceiptService {
  static Future<Uint8List> build(Sale s, String businessName) async {
    final doc = pw.Document();
    const small = pw.TextStyle(fontSize: 8);
    final bold = pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold);

    pw.Widget kv(String k, String v, {bool strong = false}) => pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 1),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(k, style: strong ? bold : small),
              pw.Text(v, style: strong ? bold : small),
            ],
          ),
        );

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.roll80,
        margin: const pw.EdgeInsets.all(10),
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            pw.Center(child: pw.Text(businessName, style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold))),
            pw.SizedBox(height: 2),
            pw.Center(child: pw.Text('SALES RECEIPT', style: small)),
            pw.Divider(thickness: 0.5),
            kv('Invoice', s.invoiceNo),
            kv('Date', Fmt.dateTime(s.createdAt)),
            if (s.cashier != null) kv('Cashier', s.cashier!),
            if (s.customerName != null) kv('Customer', s.customerName!),
            if (s.customerPhone != null) kv('Phone', s.customerPhone!),
            pw.Divider(thickness: 0.5),
            for (final i in s.items) ...[
              pw.Text(i.name, style: bold),
              kv('  ${i.quantity} x ${Fmt.pdfMoney(i.unitPrice)}', Fmt.pdfMoney(i.lineTotal)),
              pw.SizedBox(height: 2),
            ],
            pw.Divider(thickness: 0.5),
            kv('Subtotal', Fmt.pdfMoney(s.subtotal)),
            if (s.discount > 0) kv('Discount', '-${Fmt.pdfMoney(s.discount)}'),
            if (s.taxAmount > 0) kv('Tax (${s.taxRate.toStringAsFixed(s.taxRate % 1 == 0 ? 0 : 2)}%)', Fmt.pdfMoney(s.taxAmount)),
            pw.Divider(thickness: 0.5),
            kv('TOTAL', Fmt.pdfMoney(s.total), strong: true),
            pw.SizedBox(height: 4),
            kv('Payment', Fmt.paymentLabel(s.paymentMethod)),
            kv('Received', Fmt.pdfMoney(s.amountReceived)),
            if (s.changeAmount > 0) kv('Change', Fmt.pdfMoney(s.changeAmount)),
            pw.Divider(thickness: 0.5),
            pw.Center(child: pw.Text('Thank you for your purchase!', style: small)),
          ],
        ),
      ),
    );
    return doc.save();
  }

  static Future<void> printReceipt(Sale s, String businessName) async {
    final bytes = await build(s, businessName);
    await Printing.layoutPdf(name: s.invoiceNo, onLayout: (_) async => bytes, format: PdfPageFormat.roll80);
  }

  static Future<void> downloadReceipt(Sale s, String businessName) async {
    final bytes = await build(s, businessName);
    await Printing.sharePdf(bytes: bytes, filename: '${s.invoiceNo}.pdf');
  }
}
