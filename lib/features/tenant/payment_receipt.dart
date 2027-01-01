import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pgpulse/core/utils/formatters.dart';
import 'package:pgpulse/data/models/booking.dart';

typedef PaymentReceiptRow = ({String label, String value});

const paymentReceiptDemoNote = 'Demo receipt. No real money was transferred.';

bool bookingHasPayment(Booking booking) {
  return booking.createdAt != null &&
      (booking.upiApp?.trim().isNotEmpty ?? false);
}

String paymentReceiptFileName(Booking booking) {
  return 'ColivPulse_Receipt_${booking.id}.pdf';
}

List<PaymentReceiptRow> paymentReceiptRows(Booking booking) {
  final moveIn = DateFormat('d MMM, yyyy').format(booking.moveIn);
  final checkOut = booking.checkOut;
  final paidOn = booking.createdAt;
  final bedCode = booking.bedCode;
  final upiApp = booking.upiApp?.trim();
  return [
    (label: 'Receipt / Booking ID', value: booking.id),
    (label: 'Tenant name', value: booking.guestName),
    (label: 'Phone', value: booking.phone),
    (label: 'PG name', value: booking.pgName),
    if (bedCode != null && bedCode.trim().isNotEmpty)
      (label: 'Bed', value: bedCode),
    (
      label: 'Stay dates',
      value: checkOut == null
          ? 'From $moveIn'
          : '$moveIn - ${DateFormat('d MMM, yyyy').format(checkOut)}',
    ),
    (label: 'Rent', value: formatInr(booking.rent)),
    (label: 'Deposit', value: formatInr(booking.deposit)),
    (label: 'Platform fee', value: formatInr(booking.platformFee)),
    (
      label: 'Total paid',
      value: formatInr(booking.bookingAmount ?? booking.total),
    ),
    (
      label: 'Payment mode',
      value: upiApp == null || upiApp.isEmpty ? 'UPI' : 'UPI ($upiApp)',
    ),
    if (paidOn != null)
      (
        label: 'Paid on',
        value: DateFormat('d MMM, yyyy h:mm a').format(paidOn),
      ),
  ];
}

Future<Uint8List> createPaymentReceiptPdf(Booking booking) async {
  final regular = pw.Font.ttf(
    await rootBundle.load('assets/fonts/Inter-Regular.ttf'),
  );
  final bold = pw.Font.ttf(
    await rootBundle.load('assets/fonts/Inter-SemiBold.ttf'),
  );
  final document = pw.Document(
    title: 'ColivPulse Payment Receipt',
    author: 'ColivPulse',
  );
  final rows = paymentReceiptRows(booking);
  document.addPage(
    pw.MultiPage(
      theme: pw.ThemeData.withFont(base: regular, bold: bold),
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(36),
      build: (context) => [
        pw.Text(
          'ColivPulse',
          style: pw.TextStyle(font: bold, fontSize: 24, color: PdfColors.teal),
        ),
        pw.SizedBox(height: 4),
        pw.Text(
          'Payment receipt',
          style: pw.TextStyle(font: bold, fontSize: 16),
        ),
        pw.SizedBox(height: 20),
        for (final row in rows) ...[
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                flex: 2,
                child: pw.Text(row.label, style: pw.TextStyle(font: bold)),
              ),
              pw.SizedBox(width: 12),
              pw.Expanded(child: pw.Text(row.value)),
            ],
          ),
          pw.SizedBox(height: 10),
        ],
        pw.SizedBox(height: 12),
        pw.Divider(),
        pw.SizedBox(height: 8),
        pw.Text(paymentReceiptDemoNote),
      ],
    ),
  );
  return document.save();
}
