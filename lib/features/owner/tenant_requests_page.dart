import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pgpulse/core/theme/app_colors.dart';
import 'package:pgpulse/core/theme/app_theme.dart';
import 'package:pgpulse/core/utils/formatters.dart';
import 'package:pgpulse/core/widgets/empty_state.dart';
import 'package:pgpulse/core/widgets/status_chip.dart';
import 'package:pgpulse/data/models/booking.dart';
import 'package:pgpulse/data/models/enums.dart';
import 'package:pgpulse/data/models/tenant_request.dart';
import 'package:pgpulse/data/providers.dart';
import 'package:pgpulse/features/auth/auth_provider.dart';

class TenantRequestsPage extends ConsumerWidget {
  const TenantRequestsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pgIds = ref.watch(currentOwnerPgsProvider).map((pg) => pg.id).toSet();
    final requests =
        ref
            .watch(bookingsProvider)
            .where(
              (booking) =>
                  pgIds.contains(booking.pgId) &&
                  booking.status == BookingStatus.requested,
            )
            .toList()
          ..sort(
            (a, b) =>
                (b.createdAt ?? b.moveIn).compareTo(a.createdAt ?? a.moveIn),
          );
    final maintenanceRequests =
        ref
            .watch(tenantRequestsProvider)
            .where((request) => pgIds.contains(request.pgId))
            .toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    return Scaffold(
      appBar: AppBar(title: const Text('Tenant Requests')),
      body: requests.isEmpty && maintenanceRequests.isEmpty
          ? const EmptyState(
              icon: Icons.inbox_outlined,
              title: 'No pending booking requests',
              message: 'Tenant booking requests will appear here.',
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                if (requests.isNotEmpty) ...[
                  const Text(
                    'Booking Requests',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 12),
                  for (final request in requests) ...[
                    _BookingRequestCard(
                      request: request,
                      onApprove: () {
                        final approved = ref
                            .read(bookingsProvider.notifier)
                            .approve(request.id);
                        final message = approved
                            ? 'Booking approved'
                            : 'Bed is no longer available';
                        ScaffoldMessenger.of(
                          context,
                        ).showSnackBar(SnackBar(content: Text(message)));
                      },
                      onReject: () => _reject(context, ref, request),
                    ),
                    const SizedBox(height: 12),
                  ],
                ],
                if (maintenanceRequests.isNotEmpty) ...[
                  const Text(
                    'Requests & Complaints',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 12),
                  for (final request in maintenanceRequests) ...[
                    _MaintenanceRequestCard(request: request),
                    const SizedBox(height: 12),
                  ],
                ],
              ],
            ),
    );
  }

  Future<void> _reject(
    BuildContext context,
    WidgetRef ref,
    Booking request,
  ) async {
    final reasonController = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reject booking request'),
        content: TextField(
          controller: reasonController,
          autofocus: true,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Reason',
            hintText: 'Why is this request being rejected?',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(context).pop(reasonController.text.trim()),
            child: const Text('Reject'),
          ),
        ],
      ),
    );
    reasonController.dispose();
    if (reason == null || reason.isEmpty || !context.mounted) {
      return;
    }
    final rejected = ref
        .read(bookingsProvider.notifier)
        .reject(request.id, reason);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            rejected ? 'Booking request rejected' : 'Could not reject request',
          ),
        ),
      );
    }
  }
}

class _MaintenanceRequestCard extends StatelessWidget {
  const _MaintenanceRequestCard({required this.request});

  final TenantRequest request;

  @override
  Widget build(BuildContext context) {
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
                  request.title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              StatusChip(label: request.status.label, color: AppColors.due),
            ],
          ),
          const SizedBox(height: 4),
          Text('${request.tenantName} · Room ${request.roomNumber}'),
          const SizedBox(height: 8),
          Text(request.detail),
        ],
      ),
    );
  }
}

class _BookingRequestCard extends StatelessWidget {
  const _BookingRequestCard({
    required this.request,
    required this.onApprove,
    required this.onReject,
  });

  final Booking request;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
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
                  request.guestName,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              const StatusChip(label: 'Pending', color: AppColors.due),
            ],
          ),
          const SizedBox(height: 4),
          Text('${request.pgName} · ${request.phone}'),
          const SizedBox(height: 8),
          Text(
            'Bed ${request.bedCode ?? '-'} · Move-in ${formatDate(request.moveIn)}',
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: onReject,
                  child: const Text('Reject'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: onApprove,
                  child: const Text('Approve'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
