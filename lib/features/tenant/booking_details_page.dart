import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:pgpulse/core/theme/app_theme.dart';
import 'package:pgpulse/core/utils/formatters.dart';
import 'package:pgpulse/data/models/booking.dart';
import 'package:pgpulse/data/models/enums.dart';
import 'package:pgpulse/features/tenant/payment_receipt.dart';

class BookingDetailsPage extends StatelessWidget {
  const BookingDetailsPage({super.key, required this.booking});

  final Booking booking;

  @override
  Widget build(BuildContext context) {
    final checkOut = booking.checkOut;
    final upiApp = booking.upiApp?.trim();
    final bedCode = booking.bedCode;
    final createdAt = booking.createdAt;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: AppDecorations.card,
          child: Column(
            children: [
              _DetailRow(label: 'PG name', value: booking.pgName),
              _DetailRow(label: 'Booking ID', value: booking.id),
              _DetailRow(label: 'Status', value: booking.status.label),
              _DetailRow(label: 'Guest name', value: booking.guestName),
              _DetailRow(label: 'Phone', value: booking.phone),
              if (bedCode != null && bedCode.trim().isNotEmpty)
                _DetailRow(label: 'Bed', value: bedCode),
              _DetailRow(label: 'Sharing type', value: booking.sharing.label),
              _DetailRow(
                label: 'Room type',
                value: booking.ac ? 'AC' : 'Non-AC',
              ),
              _DetailRow(
                label: 'Check-in',
                value: DateFormat('d MMM, yyyy').format(booking.moveIn),
              ),
              if (checkOut != null)
                _DetailRow(
                  label: 'Check-out',
                  value: DateFormat('d MMM, yyyy').format(checkOut),
                ),
              _DetailRow(label: 'Rent', value: formatInr(booking.rent)),
              _DetailRow(label: 'Deposit', value: formatInr(booking.deposit)),
              _DetailRow(
                label: 'Platform fee',
                value: formatInr(booking.platformFee),
              ),
              if (booking.bookingAmount != null || bookingHasPayment(booking))
                _DetailRow(
                  label: 'Total paid',
                  value: formatInr(booking.bookingAmount ?? booking.total),
                ),
              if (upiApp != null && upiApp.isNotEmpty)
                _DetailRow(label: 'Payment mode', value: 'UPI ($upiApp)'),
              if (createdAt != null)
                _DetailRow(
                  label: 'Paid on',
                  value: DateFormat('d MMM, yyyy h:mm a').format(createdAt),
                ),
            ].where((row) => row.value.trim().isNotEmpty).toList(),
          ),
        ),
      ],
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(label, style: Theme.of(context).textTheme.bodyMedium),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
        ],
      ),
    );
  }
}
