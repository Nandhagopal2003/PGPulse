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
import 'package:pgpulse/features/tenant/payment_receipt.dart';
import 'package:share_plus/share_plus.dart';

class BookingsPage extends ConsumerWidget {
  const BookingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
      itemBuilder: (context, index) => _BookingCard(booking: bookings[index]),
    );
  }
}

class _BookingCard extends StatelessWidget {
  const _BookingCard({required this.booking});

  final Booking booking;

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
    final canPay =
        booking.status == BookingStatus.confirmed &&
        !bookingHasPayment(booking);
    final color = switch (booking.status) {
      BookingStatus.requested => const Color(0xFFB45309),
      BookingStatus.confirmed => AppColors.paid,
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
            const Text(
              'Waiting for owner approval',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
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
    final app = await showMockUpiSheet(
      context,
      amount: booking.rent,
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
          subject: 'PGPulse payment receipt',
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

  void _showReceiptError(BuildContext context) {
    if (!context.mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Could not create or share the receipt.')),
    );
  }
}
