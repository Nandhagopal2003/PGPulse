import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pgpulse/core/theme/app_colors.dart';
import 'package:pgpulse/core/utils/formatters.dart';
import 'package:pgpulse/core/widgets/empty_state.dart';
import 'package:pgpulse/core/widgets/status_chip.dart';
import 'package:pgpulse/data/complaint_access.dart';
import 'package:pgpulse/data/models/booking.dart';
import 'package:pgpulse/data/models/enums.dart';
import 'package:pgpulse/data/models/rent_ledger.dart';
import 'package:pgpulse/data/models/tenant.dart';
import 'package:pgpulse/data/providers.dart';
import 'package:pgpulse/features/auth/auth_provider.dart';
import 'package:pgpulse/features/tenant/tenant_experience.dart';
import 'package:pgpulse/features/owner/charges_calculation.dart';
import 'package:pgpulse/features/owner/charges_page.dart';
import 'package:pgpulse/features/owner/demo_owner_payments.dart';
import 'package:pgpulse/features/tenant/rent_payment_calculation.dart';
import 'package:pgpulse/features/tenant/rent_payment_details_page.dart';
import 'package:pgpulse/screens/my_stay/active_stay_card.dart';

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider);
    final profile = ref.watch(tenantExperienceProvider).profile;
    final stay = findActiveStay(
      ref.watch(bookingsProvider),
      user?.phone,
      idChecked: profile?.idStatus == 'Checked',
    );
    final complaints = complaintsForRole(
      complaints: ref.watch(activeComplaintsProvider),
      role: user?.role,
      tenantId: user?.phone,
      pgId: stay?.pgId,
    )..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final leaveRequests = [
      for (final request in ref.watch(leaveRequestsProvider))
        if (request.bookingId == stay?.id) request,
    ]..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    final today = DateTime.now();
    final todayDate = DateTime(today.year, today.month, today.day);
    final currentMonth = DateTime(today.year, today.month);
    final isOwner = user?.role == UserRole.owner;
    final ownerChargeMonth = chargesBillingMonth(today);
    final ownerPgs = ref.watch(currentOwnerPgsProvider);
    final ownerChargeSummary = isOwner
        ? calculateOwnerChargeSummary(
            bookings: ref.watch(bookingsProvider),
            ownerPgIds: ownerPgs.map((pg) => pg.id).toSet(),
            billingMonth: ownerChargeMonth,
          )
        : null;
    final ownerPaymentKey = isOwner && user != null
        ? DemoOwnerPaymentsNotifier.keyFor(user.phone, ownerChargeMonth)
        : null;
    final ownerPayment = ownerPaymentKey == null
        ? null
        : ref.watch(demoOwnerPaymentsProvider)[ownerPaymentKey];
    final ownerReminder = isOwner
        ? ownerChargeReminderMessage(
            today: today,
            isPaid: ownerPayment?.status == DemoPaymentStatus.successful,
          )
        : null;
    final rentTenant = stay == null
        ? null
        : _linkedTenant(ref.watch(tenantsProvider), stay);
    final rentMark = rentTenant == null
        ? null
        : ref.watch(rentLedgerProvider).marks[RentLedger.keyFor(
            rentTenant.id,
            currentMonth,
          )];
    final hasCurrentStay =
        stay != null &&
        !DateTime(
          stay.moveIn.year,
          stay.moveIn.month,
          stay.moveIn.day,
        ).isAfter(todayDate) &&
        (stay.checkOut == null ||
            !DateTime(
              stay.checkOut!.year,
              stay.checkOut!.month,
              stay.checkOut!.day,
            ).isBefore(todayDate));
    final isPaid = rentMark?.status == RentCollectionStatus.paid;
    final reminder = hasCurrentStay
        ? rentPaymentReminder(today: today, isPaid: isPaid)
        : null;
    final rentAmount = hasCurrentStay
        ? calculateRentPayment(
            monthlyRent: stay.rent,
            joiningDate: stay.moveIn,
            billingMonth: currentMonth,
          ).amount
        : null;

    return Scaffold(
      appBar: AppBar(title: const Text('Notifications')),
      body:
          stay == null &&
              complaints.isEmpty &&
              leaveRequests.isEmpty &&
              reminder == null &&
              ownerReminder == null
          ? const EmptyState(
              icon: Icons.notifications_none,
              title: 'No notifications',
              message: 'Stay, complaint and leave updates will show here.',
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                if (reminder != null && rentAmount != null && stay != null) ...[
                  _NotificationCard(
                    key: ValueKey(
                      'rent_reminder_${currentMonth.year}_${currentMonth.month}',
                    ),
                    icon: Icons.account_balance_wallet_outlined,
                    title: 'Rent payment · ${formatMonth(currentMonth)}',
                    message:
                        '$reminder Amount payable: ${formatInr(rentAmount)}',
                    actionLabel: 'Pay rent',
                    onAction: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => RentPaymentDetailsPage(
                          stay: stay,
                          tenantName: user?.name ?? stay.guestName,
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      'Date-based in-app reminder. No push notification was sent.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.textMuted,
                      ),
                    ),
                  ),
                ],
                if (ownerReminder != null && ownerChargeSummary != null) ...[
                  _NotificationCard(
                    key: ValueKey(
                      'owner_charge_reminder_${ownerChargeMonth.year}_'
                      '${ownerChargeMonth.month}_${today.day}',
                    ),
                    icon: Icons.account_balance_wallet_outlined,
                    title:
                        'ColivPulse charges · ${formatMonth(ownerChargeMonth)}',
                    message:
                        '$ownerReminder Estimated amount: '
                        '${formatInr(ownerChargeSummary.totalPayable)}',
                    actionLabel: 'View charges',
                    onAction: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const OwnerChargesRoute(),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      'Date-based in-app reminder. No push notification was sent.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.textMuted,
                      ),
                    ),
                  ),
                ],
                if (stay != null)
                  _NotificationCard(
                    icon: Icons.home_work_outlined,
                    title: 'Active stay',
                    message:
                        '${stay.pgName} · ${stay.sharing.cardLabel} · ${stay.status.label}',
                  ),
                for (final complaint in complaints)
                  _NotificationCard(
                    icon: Icons.report_outlined,
                    title: complaint.title,
                    message: complaint.status.label,
                    status: complaint.status.label,
                    statusColor: switch (complaint.status) {
                      ComplaintStatus.open => AppColors.due,
                      ComplaintStatus.inProgress => const Color(0xFFB45309),
                      ComplaintStatus.resolved => AppColors.paid,
                    },
                  ),
                for (final request in leaveRequests)
                  _NotificationCard(
                    icon: Icons.logout,
                    title: 'Leave request',
                    message: '${request.status.label} · ${request.reason}',
                    status: request.status.label,
                    statusColor: switch (request.status) {
                      LeaveRequestStatus.pending => AppColors.notice,
                      LeaveRequestStatus.approved => AppColors.paid,
                      LeaveRequestStatus.rejected => AppColors.vacant,
                      LeaveRequestStatus.cancelled => AppColors.textMuted,
                      LeaveRequestStatus.completed => AppColors.primary,
                    },
                  ),
              ],
            ),
    );
  }

  Tenant? _linkedTenant(List<Tenant> tenants, Booking stay) {
    final bedCode = stay.bedCode;
    if (bedCode == null || bedCode.isEmpty) {
      return null;
    }
    return tenants
        .where(
          (item) =>
              item.phone == stay.phone &&
              item.pgId == stay.pgId &&
              item.bedId == bedCode &&
              !item.left,
        )
        .firstOrNull;
  }
}

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.status,
    this.statusColor,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? status;
  final Color? statusColor;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: AppColors.primary),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Text(message),
                  if (status != null && statusColor != null) ...[
                    const SizedBox(height: 8),
                    StatusChip(label: status!, color: statusColor!),
                  ],
                  if (actionLabel != null && onAction != null) ...[
                    const SizedBox(height: 8),
                    TextButton(onPressed: onAction, child: Text(actionLabel!)),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
