import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pgpulse/core/theme/app_colors.dart';
import 'package:pgpulse/core/utils/formatters.dart';
import 'package:pgpulse/core/widgets/primary_button.dart';
import 'package:pgpulse/core/widgets/status_chip.dart';
import 'package:pgpulse/data/models/booking.dart';
import 'package:pgpulse/data/models/enums.dart';
import 'package:pgpulse/data/models/rent_ledger.dart';
import 'package:pgpulse/data/models/tenant.dart';
import 'package:pgpulse/data/providers.dart';
import 'package:pgpulse/features/tenant/mock_upi_sheet.dart';
import 'package:pgpulse/features/tenant/rent_payment_calculation.dart';
import 'package:pgpulse/screens/my_stay/active_stay_card.dart';

class RentPaymentDetailsPage extends ConsumerStatefulWidget {
  const RentPaymentDetailsPage({
    super.key,
    required this.stay,
    required this.tenantName,
  });

  final Booking stay;
  final String tenantName;

  @override
  ConsumerState<RentPaymentDetailsPage> createState() =>
      _RentPaymentDetailsPageState();
}

class _RentPaymentDetailsPageState
    extends ConsumerState<RentPaymentDetailsPage> {
  bool _continuingToPay = false;

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final tenants = ref.watch(tenantsProvider);
    final tenant = _linkedTenant(tenants);
    final ledger = ref.watch(rentLedgerProvider);
    final currentMonth = DateTime(today.year, today.month);
    final currentMark = tenant == null
        ? null
        : ledger.marks[RentLedger.keyFor(tenant.id, currentMonth)];
    final billingMonth = _billingMonth(
      today: today,
      joiningDate: widget.stay.moveIn,
      currentMonthPaid: currentMark?.status == RentCollectionStatus.paid,
    );
    final calculation = calculateRentPayment(
      monthlyRent: widget.stay.rent,
      joiningDate: widget.stay.moveIn,
      billingMonth: billingMonth,
    );
    final mark = tenant == null
        ? null
        : ledger.marks[RentLedger.keyFor(tenant.id, billingMonth)];
    final isPaid = mark?.status == RentCollectionStatus.paid;
    final isInitialMonth = _sameMonth(billingMonth, widget.stay.moveIn);
    final todayDate = DateTime(today.year, today.month, today.day);
    final dueDate = calculation.isProrated
        ? DateTime(
            widget.stay.moveIn.year,
            widget.stay.moveIn.month,
            widget.stay.moveIn.day,
          )
        : DateTime(billingMonth.year, billingMonth.month, 5);
    final isUpcoming =
        billingMonth.isAfter(currentMonth) ||
        (isInitialMonth &&
            todayDate.isBefore(
              DateTime(
                widget.stay.moveIn.year,
                widget.stay.moveIn.month,
                widget.stay.moveIn.day,
              ),
            ));
    final paymentStatus = rentPaymentStatus(
      isPaid: isPaid,
      isUpcoming: isUpcoming,
      dueDate: dueDate,
      today: today,
    );
    final status = switch (paymentStatus) {
      RentPaymentStatus.paid => 'Paid',
      RentPaymentStatus.pending => 'Payment Due',
      RentPaymentStatus.overdue => 'Overdue',
      RentPaymentStatus.upcoming => 'Upcoming Rent',
    };
    final canPay =
        paymentStatus != RentPaymentStatus.paid &&
        (paymentStatus != RentPaymentStatus.upcoming || isInitialMonth);
    final roomBed = roomAndBed(widget.stay);
    final nextBillingDate = DateTime(
      billingMonth.year,
      billingMonth.month + 1,
      1,
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Rent payment details')),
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
                    StatusChip(
                      label: status,
                      color: _statusColor(paymentStatus),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _DetailRow(label: 'PG', value: widget.stay.pgName),
                _DetailRow(label: 'Tenant', value: widget.tenantName),
                _DetailRow(
                  label: 'Room / Bed',
                  value: 'Room ${roomBed.room} · Bed ${roomBed.bed}',
                ),
                _DetailRow(
                  label: 'Monthly rent',
                  value: formatInr(calculation.monthlyRent),
                ),
                if (calculation.isProrated) ...[
                  _DetailRow(
                    label: 'Joining date',
                    value: formatDate(widget.stay.moveIn),
                  ),
                  _DetailRow(
                    label: 'Payable days',
                    value:
                        '${calculation.payableDays} of ${calculation.daysInMonth}',
                  ),
                  _DetailRow(
                    label: 'First-month prorated rent',
                    value: formatInr(calculation.amount),
                  ),
                ],
                _DetailRow(
                  label: 'Current billing month',
                  value: formatMonth(calculation.billingMonth),
                ),
                _DetailRow(
                  label: 'Payment due date',
                  value: formatDate(dueDate),
                ),
                _DetailRow(
                  label: 'Previous outstanding balance',
                  value: 'Not recorded',
                  valueColor: AppColors.textMuted,
                ),
                const Divider(height: 24),
                _DetailRow(
                  label: 'Current amount payable',
                  value: formatInr(calculation.amount),
                  emphasized: true,
                ),
                const SizedBox(height: 8),
                _DetailRow(
                  label: 'Next billing date',
                  value: formatDate(nextBillingDate),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            calculation.isProrated
                ? 'First-month rent is prorated from your joining date through '
                      'the last day of the month.'
                : 'Monthly rent is due by the 5th of the billing month.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: AppColors.textMuted),
          ),
          if (tenant == null) ...[
            const SizedBox(height: 8),
            Text(
              'This stay is not linked to an owner rent record, so its rent '
              'status cannot be synchronized.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: AppColors.due),
            ),
          ],
          if (canPay) ...[
            const SizedBox(height: 16),
            PrimaryButton(
              label: 'Continue to Pay',
              busy: _continuingToPay,
              onPressed: _continuingToPay
                  ? null
                  : () => _continueToPay(calculation.amount, status),
            ),
            const SizedBox(height: 8),
            Text(
              'The available UPI flow is a demo. It does not process or record '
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

  Tenant? _linkedTenant(List<Tenant> tenants) {
    final bedCode = widget.stay.bedCode;
    if (bedCode == null || bedCode.isEmpty) {
      return null;
    }
    return tenants
        .where(
          (tenant) =>
              tenant.phone == widget.stay.phone &&
              tenant.pgId == widget.stay.pgId &&
              tenant.bedId == bedCode &&
              !tenant.left,
        )
        .firstOrNull;
  }

  Future<void> _continueToPay(int amount, String status) async {
    if (_continuingToPay) {
      return;
    }
    setState(() => _continuingToPay = true);
    try {
      final method = await showMockUpiSheet(
        context,
        amount: amount,
        title: 'Rent payment',
      );
      if (method == null || !mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '$method selected in demo mode. No payment was processed; rent '
            'remains $status.',
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _continuingToPay = false);
      }
    }
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.label,
    required this.value,
    this.valueColor,
    this.emphasized = false,
  });

  final String label;
  final String value;
  final Color? valueColor;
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
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: style?.copyWith(color: valueColor),
            ),
          ),
        ],
      ),
    );
  }
}

DateTime _billingMonth({
  required DateTime today,
  required DateTime joiningDate,
  required bool currentMonthPaid,
}) {
  final currentMonth = DateTime(today.year, today.month);
  if (DateTime(
    joiningDate.year,
    joiningDate.month,
    joiningDate.day,
  ).isAfter(DateTime(today.year, today.month, today.day))) {
    return DateTime(joiningDate.year, joiningDate.month);
  }

  final lastDayOfMonth = DateTime(today.year, today.month + 1, 0).day;
  if (currentMonthPaid && today.day == lastDayOfMonth) {
    return DateTime(today.year, today.month + 1);
  }
  return currentMonth;
}

Color _statusColor(RentPaymentStatus status) => switch (status) {
  RentPaymentStatus.paid => AppColors.paid,
  RentPaymentStatus.overdue => AppColors.vacant,
  RentPaymentStatus.pending => AppColors.due,
  _ => AppColors.textMuted,
};

bool _sameMonth(DateTime first, DateTime second) =>
    first.year == second.year && first.month == second.month;
