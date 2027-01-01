import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pgpulse/core/theme/app_colors.dart';
import 'package:pgpulse/core/utils/formatters.dart';
import 'package:pgpulse/core/widgets/status_chip.dart';
import 'package:pgpulse/data/models/pg.dart';
import 'package:pgpulse/data/providers.dart';
import 'package:pgpulse/features/admin/admin_platform_revenue.dart';
import 'package:pgpulse/features/owner/charges_calculation.dart';
import 'package:pgpulse/features/owner/demo_owner_payments.dart';

class AdminRevenuePage extends ConsumerStatefulWidget {
  const AdminRevenuePage({super.key});

  @override
  ConsumerState<AdminRevenuePage> createState() => _AdminRevenuePageState();
}

class _AdminRevenuePageState extends ConsumerState<AdminRevenuePage> {
  late DateTime _billingMonth;
  String _statusFilter = 'All';
  String _pgFilter = 'all';
  String _ownerFilter = 'all';

  @override
  void initState() {
    super.initState();
    _billingMonth = chargesBillingMonth(DateTime.now());
  }

  @override
  Widget build(BuildContext context) {
    final pgs = ref.watch(ownerPgsProvider);
    final bookings = ref.watch(bookingsProvider);
    final payments = ref.watch(demoOwnerPaymentsProvider);
    final allBills = buildOwnerMonthlyPlatformBills(
      pgs: pgs,
      bookings: bookings,
      payments: payments,
      billingMonth: _billingMonth,
      today: DateTime.now(),
    );
    final filteredBills = allBills.where(_matchesFilters).toList();
    final availablePgs = [
      for (final pg in pgs)
        if (allBills.any((bill) => bill.ownerId == pg.ownerId)) pg,
    ];
    final owners = <String, String>{
      for (final bill in allBills) bill.ownerId: bill.ownerName,
    };

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        Text('Revenue', style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 4),
        Text(
          'ColivPulse platform revenue',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        _demoBanner(context),
        const SizedBox(height: 16),
        _filters(context, availablePgs: availablePgs, owners: owners),
        const SizedBox(height: 16),
        _overview(context, filteredBills),
        const SizedBox(height: 18),
        Text(
          'Owner bills · ${formatMonth(_billingMonth)}',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        if (filteredBills.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(18),
              child: Text('No owner bills match these filters.'),
            ),
          )
        else
          for (final bill in filteredBills) ...[
            _OwnerBillCard(
              bill: bill,
              onTap: () => _showBillDetails(context, bill),
            ),
            const SizedBox(height: 10),
          ],
        const SizedBox(height: 4),
        Text(
          'The ₹999 subscription is charged once per owner, not once per PG. '
          'PG rows show the commission contribution included in that owner bill.',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: AppColors.textMuted),
        ),
      ],
    );
  }

  Widget _demoBanner(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AppColors.accent.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Text(
      'Platform charges only; tenant rent is excluded. Frontend demo only: '
      'successful demo outcomes are not real payments or verified revenue, '
      'and this state resets when the app session ends.',
      style: Theme.of(context).textTheme.bodySmall,
    ),
  );

  Widget _filters(
    BuildContext context, {
    required List<Pg> availablePgs,
    required Map<String, String> owners,
  }) {
    final months = [
      for (var offset = 0; offset < 12; offset++)
        DateTime(DateTime.now().year, DateTime.now().month - offset),
    ];
    final selectedMonthKey = _monthKey(_billingMonth);
    final pgValue = availablePgs.any((pg) => pg.id == _pgFilter)
        ? _pgFilter
        : 'all';
    final ownerValue = owners.containsKey(_ownerFilter) ? _ownerFilter : 'all';

    return Column(
      children: [
        DropdownButtonFormField<String>(
          value: selectedMonthKey,
          decoration: const InputDecoration(labelText: 'Billing month'),
          items: [
            for (final month in months)
              DropdownMenuItem(
                value: _monthKey(month),
                child: Text(formatMonth(month)),
              ),
          ],
          onChanged: (value) {
            if (value != null) {
              setState(() {
                final parts = value.split('-');
                _billingMonth = DateTime(
                  int.parse(parts.first),
                  int.parse(parts.last),
                );
              });
            }
          },
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          value: pgValue,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'PG'),
          items: [
            const DropdownMenuItem(value: 'all', child: Text('All PGs')),
            for (final pg in availablePgs)
              DropdownMenuItem(value: pg.id, child: Text(pg.name)),
          ],
          onChanged: (value) => setState(() => _pgFilter = value ?? 'all'),
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          value: ownerValue,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Owner'),
          items: [
            const DropdownMenuItem(value: 'all', child: Text('All owners')),
            for (final entry in owners.entries)
              DropdownMenuItem(value: entry.key, child: Text(entry.value)),
          ],
          onChanged: (value) => setState(() => _ownerFilter = value ?? 'all'),
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final status in const [
                'All',
                'Paid',
                'Pending',
                'Overdue',
                'Failed',
              ]) ...[
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(status),
                    selected: _statusFilter == status,
                    showCheckmark: false,
                    onSelected: (_) => setState(() => _statusFilter = status),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _overview(BuildContext context, List<OwnerMonthlyPlatformBill> bills) {
    final subscription = bills.fold<int>(
      0,
      (total, bill) => total + bill.subscription,
    );
    final commission = bills.fold<int>(
      0,
      (total, bill) => total + bill.commission,
    );
    final billed = bills.fold<int>(
      0,
      (total, bill) => total + bill.totalPayable,
    );
    final collected = bills.fold<int>(
      0,
      (total, bill) => total + bill.amountReceived,
    );
    final pending = bills
        .where(
          (bill) =>
              bill.status == AdminBillStatus.pending ||
              bill.status == AdminBillStatus.upcoming,
        )
        .fold<int>(0, (total, bill) => total + bill.totalPayable);
    final overdue = bills
        .where((bill) => bill.status == AdminBillStatus.overdue)
        .fold<int>(0, (total, bill) => total + bill.totalPayable);
    final successfulPgIds = <String>{
      for (final bill in bills)
        if (bill.status == AdminBillStatus.paid) ...bill.pgs.map((pg) => pg.id),
    };

    final metrics = [
      ('Subscription billed', formatInr(subscription)),
      ('Commission billed', formatInr(commission)),
      ('Total billed', formatInr(billed)),
      ('Total collected · demo paid', formatInr(collected)),
      ('Pending payments', formatInr(pending)),
      ('Overdue payments', formatInr(overdue)),
      ('PGs with successful demo payment', '${successfulPgIds.length}'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final itemWidth = (constraints.maxWidth - 10) / 2;
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final metric in metrics)
                  SizedBox(
                    width: itemWidth,
                    child: _RevenueMetric(label: metric.$1, value: metric.$2),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  bool _matchesFilters(OwnerMonthlyPlatformBill bill) {
    if (_ownerFilter != 'all' && bill.ownerId != _ownerFilter) {
      return false;
    }
    if (_pgFilter != 'all' && !bill.pgs.any((pg) => pg.id == _pgFilter)) {
      return false;
    }
    return switch (_statusFilter) {
      'Paid' => bill.status == AdminBillStatus.paid,
      'Pending' =>
        bill.status == AdminBillStatus.pending ||
            bill.status == AdminBillStatus.upcoming,
      'Overdue' => bill.status == AdminBillStatus.overdue,
      'Failed' => bill.hasFailedAttempt,
      _ => true,
    };
  }

  void _showBillDetails(BuildContext context, OwnerMonthlyPlatformBill bill) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('${bill.ownerName} · ${formatMonth(bill.billingMonth)}'),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _DetailRow(label: 'Payment status', value: bill.status.label),
                _DetailRow(
                  label: 'Monthly subscription · once per owner',
                  value: formatInr(bill.subscription),
                ),
                _DetailRow(
                  label: 'Successful bookings',
                  value: '${bill.bookingCount}',
                ),
                _DetailRow(
                  label: 'Successful booking value',
                  value: formatInr(bill.bookingValue),
                ),
                _DetailRow(
                  label: 'Booking commission (1%)',
                  value: formatInr(bill.commission),
                ),
                _DetailRow(
                  label: 'Total payable',
                  value: formatInr(bill.totalPayable),
                ),
                _DetailRow(
                  label: 'Amount received',
                  value: formatInr(bill.amountReceived),
                ),
                _DetailRow(
                  label: 'Payment deadline',
                  value: formatDate(chargesPaymentDeadline(bill.billingMonth)),
                ),
                _DetailRow(
                  label: 'Demo transaction reference',
                  value: bill.payment?.transactionReference ?? '—',
                ),
                if (bill.payment != null) ...[
                  _DetailRow(
                    label: 'Demo payment method',
                    value: bill.payment!.method.label,
                  ),
                  _DetailRow(
                    label: 'Latest demo attempt',
                    value: bill.payment!.status.label,
                  ),
                ],
                const Divider(height: 28),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'PG-wise commission breakdown',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                for (final pgSummary in bill.pgSummaries)
                  _PgDetail(
                    pgSummary: pgSummary,
                    billingMonth: bill.billingMonth,
                    billStatus: bill.status,
                    paymentReference: bill.payment?.transactionReference,
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}

class _RevenueMetric extends StatelessWidget {
  const _RevenueMetric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 88),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      boxShadow: const [
        BoxShadow(
          color: Color(0x0A0F172A),
          blurRadius: 16,
          offset: Offset(0, 4),
        ),
      ],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: AppColors.textMuted),
        ),
        const SizedBox(height: 6),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            color: AppColors.primaryDark,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );
}

class _OwnerBillCard extends StatelessWidget {
  const _OwnerBillCard({required this.bill, required this.onTap});

  final OwnerMonthlyPlatformBill bill;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
    child: InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    bill.ownerName,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                _BillStatusChip(status: bill.status),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '${formatMonth(bill.billingMonth)} · '
              '${bill.pgs.length} PG${bill.pgs.length == 1 ? '' : 's'}',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: AppColors.textMuted),
            ),
            const Divider(height: 22),
            _DetailRow(
              label: 'Subscription · owner-level',
              value: formatInr(bill.subscription),
            ),
            _DetailRow(
              label: 'Bookings · value',
              value: '${bill.bookingCount} · ${formatInr(bill.bookingValue)}',
            ),
            _DetailRow(
              label: 'Booking commission',
              value: formatInr(bill.commission),
            ),
            _DetailRow(
              label: 'Total payable',
              value: formatInr(bill.totalPayable),
              emphasized: true,
            ),
            _DetailRow(
              label: 'Amount received',
              value: formatInr(bill.amountReceived),
            ),
            if (bill.payment != null) ...[
              const SizedBox(height: 6),
              Text(
                '${bill.payment!.method.label} · '
                '${bill.payment!.status.label}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              Text(
                'Demo ref: ${bill.payment!.transactionReference}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: AppColors.textMuted),
              ),
            ],
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: onTap,
                child: const Text('View transaction details'),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _PgDetail extends StatelessWidget {
  const _PgDetail({
    required this.pgSummary,
    required this.billingMonth,
    required this.billStatus,
    required this.paymentReference,
  });

  final PgCommissionSummary pgSummary;
  final DateTime billingMonth;
  final AdminBillStatus billStatus;
  final String? paymentReference;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(top: 10),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: AppColors.background,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(pgSummary.pg.name, style: Theme.of(context).textTheme.titleSmall),
        _DetailRow(label: 'Owner', value: pgSummary.pg.ownerName),
        _DetailRow(label: 'Billing month', value: formatMonth(billingMonth)),
        _DetailRow(
          label: 'Subscription',
          value: 'Owner-level · not repeated per PG',
        ),
        _DetailRow(
          label: 'Successful bookings · value',
          value:
              '${pgSummary.bookingCount} · ${formatInr(pgSummary.bookingValue)}',
        ),
        _DetailRow(
          label: '1% commission contribution',
          value: formatInr(pgSummary.commission),
        ),
        _DetailRow(
          label: 'PG payable contribution',
          value: formatInr(pgSummary.commission),
        ),
        _DetailRow(label: 'Owner bill status', value: billStatus.label),
        _DetailRow(
          label: 'Demo transaction reference',
          value: paymentReference ?? '—',
        ),
      ],
    ),
  );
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
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            label,
            style: emphasized
                ? Theme.of(context).textTheme.titleSmall
                : Theme.of(context).textTheme.bodySmall,
          ),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: emphasized
                ? Theme.of(context).textTheme.titleSmall
                : Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ],
    ),
  );
}

class _BillStatusChip extends StatelessWidget {
  const _BillStatusChip({required this.status});

  final AdminBillStatus status;

  @override
  Widget build(BuildContext context) => StatusChip(
    label: status.label,
    color: switch (status) {
      AdminBillStatus.paid => AppColors.paid,
      AdminBillStatus.pending => AppColors.due,
      AdminBillStatus.overdue => AppColors.vacant,
      AdminBillStatus.upcoming => AppColors.textMuted,
    },
  );
}

String _monthKey(DateTime month) =>
    '${month.year}-${month.month.toString().padLeft(2, '0')}';
