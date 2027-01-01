import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pgpulse/core/theme/app_colors.dart';
import 'package:pgpulse/core/utils/formatters.dart';
import 'package:pgpulse/data/models/pg.dart';
import 'package:pgpulse/data/providers.dart';
import 'package:pgpulse/features/auth/auth_provider.dart';
import 'package:pgpulse/features/owner/charges_calculation.dart';
import 'package:pgpulse/features/owner/charges_payment_details_page.dart';
import 'package:pgpulse/features/owner/demo_owner_payments.dart';

final _chargesDataProvider = Provider<_ChargesData>((ref) {
  final ownerPgIds = ref
      .watch(currentOwnerPgsProvider)
      .map((pg) => pg.id)
      .toSet();
  final bookings = ref.watch(bookingsProvider);
  final today = DateTime.now();
  final chargeMonth = chargesBillingMonth(today);
  final currentMonth = DateTime(today.year, today.month);

  return _ChargesData(
    chargeSummary: calculateOwnerChargeSummary(
      bookings: bookings,
      ownerPgIds: ownerPgIds,
      billingMonth: chargeMonth,
    ),
    currentMonthSummary: calculateOwnerChargeSummary(
      bookings: bookings,
      ownerPgIds: ownerPgIds,
      billingMonth: currentMonth,
    ),
  );
});

class ChargesPage extends ConsumerWidget {
  const ChargesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider);
    final data = ref.watch(_chargesDataProvider);
    final paymentKey = user == null
        ? null
        : DemoOwnerPaymentsNotifier.keyFor(
            user.phone,
            data.chargeSummary.billingMonth,
          );
    final payment = paymentKey == null
        ? null
        : ref.watch(demoOwnerPaymentsProvider)[paymentKey];
    return _ChargesContent(
      data: data,
      ownerId: user?.phone ?? '',
      ownerName: user?.name ?? 'Owner',
      pgs: ref.watch(currentOwnerPgsProvider),
      payment: payment,
    );
  }
}

class OwnerChargesRoute extends StatelessWidget {
  const OwnerChargesRoute({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('ColivPulse Charges')),
    body: const ChargesPage(),
  );
}

class _ChargesContent extends StatelessWidget {
  const _ChargesContent({
    required this.data,
    required this.ownerId,
    required this.ownerName,
    required this.pgs,
    required this.payment,
  });

  final _ChargesData data;
  final String ownerId;
  final String ownerName;
  final List<Pg> pgs;
  final DemoOwnerPayment? payment;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        _SummaryCard(
          summary: data.chargeSummary,
          payment: payment,
          onPay: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => ChargesPaymentDetailsPage(
                ownerId: ownerId,
                ownerName: ownerName,
                pgs: pgs,
                summary: data.chargeSummary,
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        _ChargeBreakdownCard(summary: data.chargeSummary),
        const SizedBox(height: 16),
        _CurrentMonthCard(summary: data.currentMonthSummary),
      ],
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.summary,
    required this.payment,
    required this.onPay,
  });

  final OwnerChargeSummary summary;
  final DemoOwnerPayment? payment;
  final VoidCallback onPay;

  @override
  Widget build(BuildContext context) {
    final deadline = chargesPaymentDeadline(summary.billingMonth);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.primary, AppColors.primaryDark],
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
            color: Color(0x160F172A),
            blurRadius: 20,
            offset: Offset(0, 6),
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
                  'Charges for ${formatMonth(summary.billingMonth)}',
                  style: Theme.of(
                    context,
                  ).textTheme.titleMedium?.copyWith(color: Colors.white),
                ),
              ),
              _LightStatusPill(
                label:
                    payment?.status.label ??
                    ownerChargeStatus(
                      today: DateTime.now(),
                      billingMonth: summary.billingMonth,
                    ).label,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            formatInr(summary.totalPayable),
            style: Theme.of(context).textTheme.headlineLarge?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Payment deadline: ${formatDate(deadline)}',
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: Colors.white),
          ),
          const SizedBox(height: 4),
          Text(
            payment == null
                ? 'Demo billing only · no real payment is processed'
                : 'Demo transaction · not a real financial payment',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: Colors.white70),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: onPay,
              icon: const Icon(Icons.account_balance_wallet_outlined),
              label: Text(
                payment?.status == DemoPaymentStatus.successful
                    ? 'View Demo Receipt'
                    : 'Pay Now',
              ),
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: AppColors.primaryDark,
                minimumSize: const Size.fromHeight(48),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LightStatusPill extends StatelessWidget {
  const _LightStatusPill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.18),
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      label,
      style: Theme.of(context).textTheme.bodySmall?.copyWith(
        color: Colors.white,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

class _ChargeBreakdownCard extends StatelessWidget {
  const _ChargeBreakdownCard({required this.summary});

  final OwnerChargeSummary summary;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _surfaceDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Charge breakdown',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          if (summary.bookingCount == 0) ...[
            const SizedBox(height: 8),
            Text(
              'No successful ColivPulse bookings in '
              '${formatMonth(summary.billingMonth)}.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: AppColors.textMuted),
            ),
          ],
          const SizedBox(height: 16),
          _AmountRow(
            label: 'Monthly subscription',
            value: formatInr(summary.subscription),
          ),
          const SizedBox(height: 16),
          _AmountRow(
            label: 'Successful bookings',
            value: '${summary.bookingCount}',
          ),
          const SizedBox(height: 16),
          _AmountRow(
            label: 'Successful booking value',
            value: formatInr(summary.bookingValue),
          ),
          const SizedBox(height: 16),
          _AmountRow(
            label: 'Booking commission (1%)',
            value: formatInr(summary.commission),
            subtitle: '1% of ${formatInr(summary.bookingValue)}',
          ),
          const Divider(height: 32),
          _AmountRow(
            label: 'Total payable',
            value: formatInr(summary.totalPayable),
            isEmphasized: true,
          ),
        ],
      ),
    );
  }
}

class _CurrentMonthCard extends StatelessWidget {
  const _CurrentMonthCard({required this.summary});

  final OwnerChargeSummary summary;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _surfaceDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Current-month activity · ${formatMonth(summary.billingMonth)}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(
            'Activity only; these charges are payable next month.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: AppColors.textMuted),
          ),
          const SizedBox(height: 16),
          _AmountRow(
            label: 'Successful bookings',
            value: '${summary.bookingCount}',
          ),
          const SizedBox(height: 12),
          _AmountRow(
            label: 'Successful booking value',
            value: formatInr(summary.bookingValue),
          ),
          const SizedBox(height: 12),
          _AmountRow(
            label: 'Commission accumulated',
            value: formatInr(summary.commission),
          ),
        ],
      ),
    );
  }
}

class _AmountRow extends StatelessWidget {
  const _AmountRow({
    required this.label,
    required this.value,
    this.subtitle,
    this.isEmphasized = false,
  });

  final String label;
  final String value;
  final String? subtitle;
  final bool isEmphasized;

  @override
  Widget build(BuildContext context) {
    final style = isEmphasized
        ? Theme.of(context).textTheme.titleMedium
        : Theme.of(context).textTheme.bodyMedium;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: style),
              if (subtitle != null) ...[
                const SizedBox(height: 4),
                Text(
                  subtitle!,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: AppColors.textMuted),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Text(value, textAlign: TextAlign.end, style: style),
        ),
      ],
    );
  }
}

class _ChargesData {
  const _ChargesData({
    required this.chargeSummary,
    required this.currentMonthSummary,
  });

  final OwnerChargeSummary chargeSummary;
  final OwnerChargeSummary currentMonthSummary;
}

final _surfaceDecoration = BoxDecoration(
  color: Colors.white,
  borderRadius: BorderRadius.circular(16),
  boxShadow: const [
    BoxShadow(color: Color(0x0A0F172A), blurRadius: 20, offset: Offset(0, 6)),
  ],
);
