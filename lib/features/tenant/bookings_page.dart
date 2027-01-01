import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:pgpulse/core/theme/app_colors.dart';
import 'package:pgpulse/core/theme/app_theme.dart';
import 'package:pgpulse/core/widgets/empty_state.dart';
import 'package:pgpulse/core/widgets/status_chip.dart';
import 'package:pgpulse/data/models/booking.dart';
import 'package:pgpulse/data/models/enums.dart';
import 'package:pgpulse/data/providers.dart';
import 'package:pgpulse/features/auth/auth_provider.dart';
import 'package:pgpulse/features/tenant/booking_details_page.dart';
import 'package:pgpulse/features/tenant/mock_upi_sheet.dart';
import 'package:pgpulse/features/tenant/booking_quote.dart';
import 'package:pgpulse/features/tenant/payment_receipt.dart';
import 'package:share_plus/share_plus.dart';

class BookingsPage extends ConsumerWidget {
  const BookingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(bookingsProvider.notifier).expireApproved();
    });
    final phone = ref.watch(authProvider)?.phone;
    final bookings =
        [
          for (final booking in ref.watch(bookingsProvider))
            if (booking.phone == phone) booking,
        ]..sort(
          (left, right) => (right.createdAt ?? right.moveIn).compareTo(
            left.createdAt ?? left.moveIn,
          ),
        );

    if (bookings.isEmpty) {
      return const Center(
        child: EmptyState(
          icon: Icons.event_available_outlined,
          title: 'No bookings yet',
          message: 'Request a bed from Explore and it will show up here.',
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      itemCount: bookings.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) => _BookingCard(
        booking: bookings[index],
        queuePosition: _queuePosition(bookings, bookings[index]),
      ),
    );
  }
}

int _queuePosition(List<Booking> bookings, Booking booking) {
  if (booking.status != BookingStatus.requested) return 0;
  final queue =
      bookings
          .where(
            (item) =>
                item.pgId == booking.pgId &&
                item.bedCode == booking.bedCode &&
                item.status == BookingStatus.requested,
          )
          .toList()
        ..sort(
          (a, b) =>
              (a.createdAt ?? a.moveIn).compareTo(b.createdAt ?? b.moveIn),
        );
  return queue.indexWhere((item) => item.id == booking.id) + 1;
}

class _BookingCard extends StatelessWidget {
  const _BookingCard({required this.booking, required this.queuePosition});

  final Booking booking;
  final int queuePosition;

  @override
  Widget build(BuildContext context) {
    final dateFormat = DateFormat('d MMM, yyyy');
    final moveIn = dateFormat.format(booking.moveIn);
    final checkOut = booking.checkOut;
    final dateRange = checkOut == null
        ? 'From $moveIn'
        : '$moveIn - ${dateFormat.format(checkOut)}';
    final canDownload =
        booking.status == BookingStatus.confirmed && bookingHasPayment(booking);
    final canPay = booking.status == BookingStatus.approved;
    final color = switch (booking.status) {
      BookingStatus.requested => const Color(0xFFB45309),
      BookingStatus.approved => AppColors.due,
      BookingStatus.confirmed => AppColors.paid,
      BookingStatus.expired => AppColors.textMuted,
      BookingStatus.cancelled => AppColors.textMuted,
    };

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: AppDecorations.card,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  booking.pgName,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              const SizedBox(width: 8),
              StatusChip(label: booking.status.label, color: color),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            dateRange,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 16),
          if (booking.status == BookingStatus.requested) ...[
            Text(
              queuePosition == 1
                  ? 'Waiting for owner approval'
                  : 'In queue - ${_ordinal(queuePosition)}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 16),
          ],
          if (booking.status == BookingStatus.approved) ...[
            const Text(
              'Approved - pay within 6 hours',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            Text(_paymentTimeLeft(booking)),
            const SizedBox(height: 16),
          ],
          if (booking.status == BookingStatus.cancelled &&
              booking.rejectionReason?.isNotEmpty == true) ...[
            Text('Rejected: ${booking.rejectionReason}'),
            const SizedBox(height: 16),
          ],
          Row(
            children: [
              if (canPay) ...[
                Expanded(
                  child: FilledButton(
                    onPressed: () => _pay(context),
                    child: const Text('Pay demo amount'),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              if (canDownload) ...[
                Expanded(
                  child: OutlinedButton(
                    key: ValueKey('download-${booking.id}'),
                    style: OutlinedButton.styleFrom(
                      shape: const StadiumBorder(),
                      minimumSize: const Size(0, 44),
                    ),
                    onPressed: () => _downloadReceipt(context),
                    child: const Text('Download'),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: OutlinedButton(
                  key: ValueKey('details-${booking.id}'),
                  style: OutlinedButton.styleFrom(
                    shape: const StadiumBorder(),
                    minimumSize: const Size(0, 44),
                  ),
                  onPressed: () => _viewDetails(context),
                  child: const Text('View Details'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _viewDetails(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('Booking Details')),
          body: BookingDetailsPage(booking: booking),
        ),
      ),
    );
  }

  Future<void> _pay(BuildContext context) async {
    final amount = stayQuote(
      monthlyRent: booking.rent,
      moveInDate: booking.moveIn,
    ).rent;
    final app = await showMockUpiSheet(
      context,
      amount: amount,
      title: 'Demo payment after approval',
    );
    if (app == null || !context.mounted) {
      return;
    }
    final container = ProviderScope.containerOf(context);
    container.read(bookingsProvider.notifier).recordPayment(booking.id, app);
  }

  Future<void> _downloadReceipt(BuildContext context) async {
    try {
      final bytes = await createPaymentReceiptPdf(booking);
      final fileName = paymentReceiptFileName(booking);
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(bytes, mimeType: 'application/pdf', name: fileName),
          ],
          fileNameOverrides: [fileName],
          subject: 'ColivPulse payment receipt',
        ),
      );
    } on Exception {
      if (!context.mounted) {
        return;
      }
      _showReceiptError(context);
    } on FlutterError {
      if (!context.mounted) {
        return;
      }
      _showReceiptError(context);
    }
  }

  String _paymentTimeLeft(Booking booking) {
    final approvedAt = booking.approvedAt;
    if (approvedAt == null) return 'Approval time unavailable';
    final remaining = approvedAt
        .add(const Duration(hours: 6))
        .difference(DateTime.now());
    if (remaining.isNegative) return 'Payment window expired';
    final hours = remaining.inHours;
    final minutes = remaining.inMinutes.remainder(60);
    return '$hours h ${minutes.toString().padLeft(2, '0')} m left';
  }

  String _ordinal(int position) {
    if (position >= 11 && position <= 13) return '${position}th';
    return '$position${switch (position % 10) {
      1 => 'st',
      2 => 'nd',
      3 => 'rd',
      _ => 'th',
    }}';
  }

  void _showReceiptError(BuildContext context) {
    if (!context.mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Could not create or share the receipt.')),
    );
  }
}
