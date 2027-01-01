import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pgpulse/core/theme/app_colors.dart';
import 'package:pgpulse/core/utils/formatters.dart';
import 'package:pgpulse/core/widgets/primary_button.dart';
import 'package:pgpulse/core/widgets/status_chip.dart';
import 'package:pgpulse/data/models/pg.dart';
import 'package:pgpulse/features/owner/charges_calculation.dart';
import 'package:pgpulse/features/owner/demo_owner_payments.dart';
import 'package:pgpulse/features/owner/demo_payment_confirmation_page.dart';
import 'package:pgpulse/features/tenant/mock_upi_sheet.dart';

class ChargesPaymentDetailsPage extends ConsumerStatefulWidget {
  const ChargesPaymentDetailsPage({
    super.key,
    required this.ownerId,
    required this.ownerName,
    required this.pgs,
    required this.summary,
  });

  final String ownerId;
  final String ownerName;
  final List<Pg> pgs;
  final OwnerChargeSummary summary;

  @override
  ConsumerState<ChargesPaymentDetailsPage> createState() =>
      _ChargesPaymentDetailsPageState();
}

class _ChargesPaymentDetailsPageState
    extends ConsumerState<ChargesPaymentDetailsPage> {
  bool _continuingToPay = false;

  @override
  Widget build(BuildContext context) {
    final key = DemoOwnerPaymentsNotifier.keyFor(
      widget.ownerId,
      widget.summary.billingMonth,
    );
    final payment = ref.watch(demoOwnerPaymentsProvider)[key];
    final successful = payment?.status == DemoPaymentStatus.successful;
    final statusLabel =
        payment?.status.label ??
        ownerChargeStatus(
          today: DateTime.now(),
          billingMonth: widget.summary.billingMonth,
        ).label;
    final statusColor = switch (payment?.status) {
      DemoPaymentStatus.pending => AppColors.notice,
      DemoPaymentStatus.successful => AppColors.paid,
      DemoPaymentStatus.failed => AppColors.vacant,
      null => switch (ownerChargeStatus(
        today: DateTime.now(),
        billingMonth: widget.summary.billingMonth,
      )) {
        OwnerChargeStatus.upcoming => AppColors.textMuted,
        OwnerChargeStatus.paymentDue => AppColors.due,
        OwnerChargeStatus.overdue => AppColors.vacant,
      },
    };

    return Scaffold(
      appBar: AppBar(title: const Text('Charges payment details')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x140F172A),
                  blurRadius: 18,
                  offset: Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Payment summary',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    StatusChip(label: statusLabel, color: statusColor),
                  ],
                ),
                const SizedBox(height: 16),
                _DetailRow(
                  label: 'Billing month',
                  value: formatMonth(widget.summary.billingMonth),
                ),
                _DetailRow(
                  label: 'Payment due date',
                  value: formatDate(
                    chargesPaymentDeadline(widget.summary.billingMonth),
                  ),
                ),
                _DetailRow(
                  label: 'Monthly subscription',
                  value: formatInr(widget.summary.subscription),
                ),
                _DetailRow(
                  label: 'Booking commission (1%)',
                  value: formatInr(widget.summary.commission),
                ),
                const Divider(height: 24),
                _DetailRow(
                  label: 'Current amount payable',
                  value: formatInr(widget.summary.totalPayable),
                  emphasized: true,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            '${widget.pgs.length} PG${widget.pgs.length == 1 ? '' : 's'} · '
            '${widget.pgs.map((pg) => pg.name).join(', ')}',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: AppColors.textMuted),
          ),
          if (successful) ...[
            const SizedBox(height: 16),
            Card(
              child: ListTile(
                leading: const Icon(Icons.check_circle, color: AppColors.paid),
                title: const Text('Demo payment already marked successful'),
                subtitle: const Text('This is not a real payment.'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _openConfirmation(context),
              ),
            ),
          ] else ...[
            const SizedBox(height: 16),
            PrimaryButton(
              label: 'Continue to Pay',
              busy: _continuingToPay,
              onPressed: _continuingToPay ? null : _continueToPay,
            ),
            const SizedBox(height: 8),
            Text(
              'The available UPI flow is a demo. It does not process or verify '
              'a payment.',
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: AppColors.textMuted),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _continueToPay() async {
    if (_continuingToPay) {
      return;
    }
    setState(() => _continuingToPay = true);
    try {
      final app = await showMockUpiSheet(
        context,
        amount: widget.summary.totalPayable,
        title: 'ColivPulse charges',
      );
      if (app == null || !mounted) {
        return;
      }

      final method = switch (app) {
        'GPay' => DemoPaymentMethod.googlePay,
        'PhonePe' => DemoPaymentMethod.phonePe,
        'Paytm' => DemoPaymentMethod.paytm,
        _ => throw StateError('Unsupported demo payment app: $app'),
      };
      ref
          .read(demoOwnerPaymentsProvider.notifier)
          .selectMethod(
            ownerId: widget.ownerId,
            billingMonth: widget.summary.billingMonth,
            amount: widget.summary.totalPayable,
            method: method,
            pgNames: widget.pgs.map((pg) => pg.name).toList(),
          );
      _openConfirmation(context);
    } finally {
      if (mounted) {
        setState(() => _continuingToPay = false);
      }
    }
  }

  void _openConfirmation(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DemoPaymentConfirmationPage(
          ownerId: widget.ownerId,
          ownerName: widget.ownerName,
          summary: widget.summary,
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.label,
    required this.value,
    this.emphasized = false,
  });

  final String label;
  final String value;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final style = emphasized
        ? Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(color: AppColors.primary)
        : Theme.of(context).textTheme.bodyMedium;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(label, style: style)),
          const SizedBox(width: 12),
          Flexible(
            child: Text(value, textAlign: TextAlign.end, style: style),
          ),
        ],
      ),
    );
  }
}
