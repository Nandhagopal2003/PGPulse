import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pgpulse/core/theme/app_colors.dart';
import 'package:pgpulse/core/utils/formatters.dart';
import 'package:pgpulse/core/widgets/status_chip.dart';
import 'package:pgpulse/features/owner/charges_calculation.dart';
import 'package:pgpulse/features/owner/demo_owner_payments.dart';

class DemoPaymentConfirmationPage extends ConsumerWidget {
  const DemoPaymentConfirmationPage({
    super.key,
    required this.ownerId,
    required this.ownerName,
    required this.summary,
  });

  final String ownerId;
  final String ownerName;
  final OwnerChargeSummary summary;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = DemoOwnerPaymentsNotifier.keyFor(ownerId, summary.billingMonth);
    final payment = ref.watch(demoOwnerPaymentsProvider)[key];
    if (payment == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Demo payment status')),
        body: const Center(child: Text('Choose a demo payment method first.')),
      );
    }

    final successful = payment.status == DemoPaymentStatus.successful;
    final color = switch (payment.status) {
      DemoPaymentStatus.pending => AppColors.notice,
      DemoPaymentStatus.successful => AppColors.paid,
      DemoPaymentStatus.failed => AppColors.vacant,
    };

    return Scaffold(
      appBar: AppBar(title: const Text('Demo payment confirmation')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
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
                Center(
                  child: Icon(
                    successful ? Icons.check_circle : Icons.receipt_long,
                    color: color,
                    size: 52,
                  ),
                ),
                const SizedBox(height: 10),
                Center(
                  child: StatusChip(label: payment.status.label, color: color),
                ),
                const SizedBox(height: 20),
                _ConfirmationRow(
                  label: 'Amount',
                  value: formatInr(payment.amount),
                ),
                const SizedBox(height: 12),
                _ConfirmationRow(
                  label: 'Billing month',
                  value: formatMonth(payment.billingMonth),
                ),
                const SizedBox(height: 12),
                _ConfirmationRow(label: 'Owner', value: ownerName),
                const SizedBox(height: 12),
                _ConfirmationRow(
                  label: 'PG name',
                  value: payment.pgNames.join(', '),
                ),
                const SizedBox(height: 12),
                _ConfirmationRow(
                  label: 'Payment method',
                  value: payment.method.label,
                ),
                const SizedBox(height: 12),
                _ConfirmationRow(
                  label: 'Demo transaction reference',
                  value: payment.transactionReference,
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              'Frontend demonstration only. This status is stored in memory '
              'for this app session; no financial transaction occurred and '
              'it is not payment verification.',
            ),
          ),
          if (!successful) ...[
            const SizedBox(height: 18),
            Text(
              'Simulate a demo result',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: () => _setOutcome(ref, DemoPaymentStatus.successful),
              icon: const Icon(Icons.check),
              label: const Text('Simulate Payment Successful'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => _setOutcome(ref, DemoPaymentStatus.pending),
              icon: const Icon(Icons.hourglass_top),
              label: const Text('Keep Payment Pending'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => _setOutcome(ref, DemoPaymentStatus.failed),
              icon: const Icon(Icons.close),
              label: const Text('Simulate Payment Failed'),
            ),
          ],
        ],
      ),
    );
  }

  void _setOutcome(WidgetRef ref, DemoPaymentStatus status) {
    ref
        .read(demoOwnerPaymentsProvider.notifier)
        .setOutcome(
          ownerId: ownerId,
          billingMonth: summary.billingMonth,
          status: status,
        );
  }
}

class _ConfirmationRow extends StatelessWidget {
  const _ConfirmationRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: Text(
          label,
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(color: AppColors.textMuted),
        ),
      ),
      const SizedBox(width: 12),
      Flexible(child: Text(value, textAlign: TextAlign.end)),
    ],
  );
}
