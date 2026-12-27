import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:pgpulse/core/theme/app_colors.dart';
import 'package:pgpulse/core/utils/formatters.dart';
import 'package:pgpulse/core/widgets/empty_state.dart';
import 'package:pgpulse/data/models/booking.dart';
import 'package:pgpulse/data/providers.dart';
import 'package:pgpulse/features/auth/auth_provider.dart';
import 'package:pgpulse/features/tenant/payment_receipt.dart';

class TransactionsScreen extends ConsumerWidget {
  const TransactionsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final phone = ref.watch(authProvider)?.phone;
    final payments =
        ref
            .watch(bookingsProvider)
            .where(
              (booking) => booking.phone == phone && bookingHasPayment(booking),
            )
            .toList()
          ..sort((left, right) => right.createdAt!.compareTo(left.createdAt!));
    final byMonth = <DateTime, List<Booking>>{};
    for (final booking in payments) {
      final paidOn = booking.createdAt!;
      final month = DateTime(paidOn.year, paidOn.month);
      byMonth.putIfAbsent(month, () => []).add(booking);
    }
    final months = byMonth.keys.toList()
      ..sort((left, right) => right.compareTo(left));

    return Scaffold(
      appBar: AppBar(title: const Text('Transactions & Payments')),
      body: payments.isEmpty
          ? const EmptyState(
              icon: Icons.receipt_long_outlined,
              title: 'No transactions',
              message: 'Booking and payment records will show here.',
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                for (final month in months) ...[
                  Text(
                    DateFormat('MMM yyyy').format(month),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 10),
                  for (final booking in byMonth[month]!) ...[
                    _PaymentCard(booking: booking),
                    const SizedBox(height: 14),
                  ],
                ],
              ],
            ),
    );
  }
}

class _PaymentCard extends StatelessWidget {
  const _PaymentCard({required this.booking});

  final Booking booking;

  @override
  Widget build(BuildContext context) {
    final paidOn = booking.createdAt!;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'PAID',
            style: TextStyle(
              color: AppColors.paid,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            formatInr(booking.bookingAmount ?? booking.total),
            style: Theme.of(
              context,
            ).textTheme.headlineMedium?.copyWith(color: AppColors.text),
          ),
          const SizedBox(height: 4),
          Text(
            'Paid On ${DateFormat('d MMM, yyyy h:mm a').format(paidOn)}',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: AppColors.textMuted,
              fontWeight: FontWeight.w600,
            ),
          ),
          const Divider(height: 28),
          _PaymentDetailRow(
            label: 'Payment Mode',
            value: 'UPI · ${booking.upiApp}',
          ),
          const SizedBox(height: 8),
          _PaymentDetailRow(label: 'Ref. number', value: booking.id),
        ],
      ),
    );
  }
}

class _PaymentDetailRow extends StatelessWidget {
  const _PaymentDetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: AppColors.textMuted,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}
