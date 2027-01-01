import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/format.dart';
import '../../data/models.dart';

String _money(num v) => 'Rs. ${v.toStringAsFixed(v % 1 == 0 ? 0 : 2)}';

/// Builds the printable ticket. The built-in PDF font has no rupee glyph, so amounts use "Rs.".
Future<Uint8List> buildTicketPdf(Booking b) async {
  final doc = pw.Document(title: 'SmartPark ticket ${b.code}', author: 'SmartPark');
  const navy = PdfColor.fromInt(0xFF001428);
  const grey = PdfColor.fromInt(0xFF43474D);
  const line = PdfColor.fromInt(0xFFC3C6CE);

  pw.Widget row(String k, String v, {bool mono = false}) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 4),
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.SizedBox(width: 120, child: pw.Text(k, style: const pw.TextStyle(fontSize: 10, color: grey))),
          pw.Expanded(
            child: pw.Text(
              v,
              textAlign: pw.TextAlign.right,
              style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, font: mono ? pw.Font.courierBold() : null),
            ),
          ),
        ]),
      );

  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a5,
      margin: const pw.EdgeInsets.all(24),
      build: (ctx) => pw.Container(
        decoration: pw.BoxDecoration(border: pw.Border.all(color: line), borderRadius: pw.BorderRadius.circular(14)),
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
          pw.Container(
            padding: const pw.EdgeInsets.all(18),
            decoration: const pw.BoxDecoration(
              color: navy,
              borderRadius: pw.BorderRadius.only(topLeft: pw.Radius.circular(14), topRight: pw.Radius.circular(14)),
            ),
            child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
              pw.Row(children: [
                pw.Container(
                  width: 28,
                  height: 28,
                  alignment: pw.Alignment.center,
                  decoration: pw.BoxDecoration(color: PdfColors.white, borderRadius: pw.BorderRadius.circular(8)),
                  child: pw.Text('P', style: pw.TextStyle(color: navy, fontWeight: pw.FontWeight.bold, fontSize: 16)),
                ),
                pw.SizedBox(width: 8),
                pw.Text('SmartPark', style: pw.TextStyle(color: PdfColors.white, fontSize: 16, fontWeight: pw.FontWeight.bold)),
              ]),
              pw.Text(statusLabelPdf(b.displayStatus).toUpperCase(),
                  style: pw.TextStyle(color: PdfColors.white, fontSize: 10, fontWeight: pw.FontWeight.bold)),
            ]),
          ),
          pw.Padding(
            padding: const pw.EdgeInsets.fromLTRB(18, 14, 18, 6),
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text(b.locationName, style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold)),
              pw.SizedBox(height: 2),
              pw.Text(b.locationAddress, style: const pw.TextStyle(fontSize: 9, color: grey)),
              pw.SizedBox(height: 10),
              pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
                pw.Expanded(
                  child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                    pw.Text('BOOKING ID', style: const pw.TextStyle(fontSize: 8, color: grey)),
                    pw.Text(b.code, style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold, font: pw.Font.courierBold())),
                    pw.SizedBox(height: 6),
                    pw.Text('SLOT', style: const pw.TextStyle(fontSize: 8, color: grey)),
                    pw.Text(b.slotCode, style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold, font: pw.Font.courierBold())),
                  ]),
                ),
                pw.Container(
                  padding: const pw.EdgeInsets.all(6),
                  decoration: pw.BoxDecoration(border: pw.Border.all(color: line), borderRadius: pw.BorderRadius.circular(8)),
                  child: pw.BarcodeWidget(barcode: pw.Barcode.qrCode(), data: b.qrData, width: 96, height: 96),
                ),
              ]),
              pw.SizedBox(height: 8),
              pw.Divider(color: line),
              row('Name', b.customerName),
              row('Mobile', b.customerMobile),
              row('Vehicle number', b.vehicleNumber, mono: true),
              row('Vehicle type', vehicleLabel(b.vehicleType)),
              row('Booking date', fmtDate(b.createdAt)),
              row('Entry', fmtDT(b.startTime)),
              row('Expected exit', fmtDT(b.endTime)),
              pw.Divider(color: line),
              row('Amount', _money(b.finalAmount)),
              row('Payment', statusLabelPdf(b.paymentStatus)),
              row('Booking status', statusLabelPdf(b.displayStatus)),
              pw.SizedBox(height: 8),
              pw.Center(
                child: pw.Text('Show this QR code at the parking entry and exit.',
                    style: const pw.TextStyle(fontSize: 8, color: grey)),
              ),
            ]),
          ),
        ]),
      ),
    ),
  );
  return doc.save();
}

String statusLabelPdf(String s) {
  switch (s) {
    case 'checked_in':
      return 'Checked in';
    default:
      return s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
  }
}
