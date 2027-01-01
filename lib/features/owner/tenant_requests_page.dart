import 'dart:convert';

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
import 'package:pgpulse/features/tenant/tenant_experience.dart';
import 'package:pgpulse/features/tenant/tenant_profile_photo.dart';

bool bookingBelongsToOwnerPg(Booking booking, Set<String> pgIds) =>
    pgIds.contains(booking.pgId);

class TenantRequestsPage extends ConsumerWidget {
  const TenantRequestsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(bookingsProvider.notifier).expireApproved();
    });
    final pgIds = ref.watch(currentOwnerPgsProvider).map((pg) => pg.id).toSet();
    final allBookingRequests =
        ref
            .watch(bookingsProvider)
            .where(
              (booking) =>
                  bookingBelongsToOwnerPg(booking, pgIds) &&
                  (booking.status == BookingStatus.requested ||
                      booking.status == BookingStatus.approved ||
                      booking.status == BookingStatus.confirmed),
            )
            .toList()
          ..sort(
            (a, b) =>
                (a.createdAt ?? a.moveIn).compareTo(b.createdAt ?? b.moveIn),
          );
    final requests = allBookingRequests;
    final bookingGroups = <String, List<Booking>>{};
    for (final request in requests) {
      final key = '${request.pgId}|${request.bedCode ?? request.id}';
      bookingGroups.putIfAbsent(key, () => []).add(request);
    }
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
                  for (final group in bookingGroups.values) ...[
                    _BookingRequestGroupCard(
                      requests: group,
                      allRequests: allBookingRequests,
                      onApprove: (request) {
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
                      onReject: (request) => _reject(context, ref, request),
                      onViewDetails: (request) =>
                          _showDetails(context, ref, request),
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
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => const _RejectReasonDialog(),
    );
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

class _RejectReasonDialog extends StatefulWidget {
  const _RejectReasonDialog();

  @override
  State<_RejectReasonDialog> createState() => _RejectReasonDialogState();
}

class _RejectReasonDialogState extends State<_RejectReasonDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Reject booking request'),
      content: TextField(
        controller: _controller,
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
          onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
          child: const Text('Reject'),
        ),
      ],
    );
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

Future<void> _showDetails(
  BuildContext context,
  WidgetRef ref,
  Booking request,
) async {
  final prefs = ref.read(sharedPreferencesProvider);
  final raw = prefs.getString(TenantExperienceKeys.profile(request.phone));
  TenantProfile? profile;
  if (raw != null) {
    try {
      profile = TenantProfile.fromJson(jsonDecode(raw));
    } on FormatException {
      profile = null;
    }
  }
  if (!context.mounted) return;
  final photo = tenantProfilePhotoImage(profile?.photoPath);
  await showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Tenant details'),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (photo != null) CircleAvatar(radius: 36, backgroundImage: photo),
            const SizedBox(height: 12),
            Text('Name: ${profile?.fullName ?? request.guestName}'),
            Text('Phone: ${request.phone}'),
            Text('Email: ${profile?.email ?? '-'}'),
            Text('Gender: ${profile?.gender ?? '-'}'),
            Text('Occupation: ${profile?.occupation ?? '-'}'),
            Text('Workplace / college: ${profile?.workplaceLocation ?? '-'}'),
            Text('Food preference: ${profile?.foodPreference ?? '-'}'),
            Text('Permanent address: ${profile?.permanentAddress ?? '-'}'),
            Text(
              'Emergency / parent contact: ${profile?.emergencyContactName ?? '-'}',
            ),
            Text(
              'Emergency / parent phone: ${profile?.emergencyContactPhone ?? '-'}',
            ),
            Text('ID type: ${profile?.idType ?? '-'}'),
            Text('ID status: ${profile?.idStatus ?? 'Not checked'}'),
            if (request.status == BookingStatus.confirmed &&
                profile?.idStatus != 'Checked')
              FilledButton(
                onPressed: () async {
                  if (profile == null) return;
                  final updated = TenantProfile(
                    fullName: profile.fullName,
                    email: profile.email,
                    gender: profile.gender,
                    preferredCity: profile.preferredCity,
                    preferredArea: profile.preferredArea,
                    workplaceLocation: profile.workplaceLocation,
                    moveInDate: profile.moveInDate,
                    accommodation: profile.accommodation,
                    occupation: profile.occupation,
                    monthlyBudget: profile.monthlyBudget,
                    roomSharing: profile.roomSharing,
                    foodPreference: profile.foodPreference,
                    facilities: profile.facilities,
                    photoPath: profile.photoPath,
                    permanentAddress: profile.permanentAddress,
                    emergencyContactName: profile.emergencyContactName,
                    emergencyContactPhone: profile.emergencyContactPhone,
                    idType: profile.idType,
                    idStatus: 'Checked',
                  );
                  await prefs.setString(
                    TenantExperienceKeys.profile(request.phone),
                    jsonEncode(updated.toJson()),
                  );
                  if (context.mounted) Navigator.of(context).pop();
                },
                child: const Text('Mark ID as Checked'),
              ),
          ],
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

bool _isFirstInQueue(Booking request, List<Booking> all) {
  final queue =
      all
          .where(
            (item) =>
                item.pgId == request.pgId &&
                item.bedCode == request.bedCode &&
                item.status == BookingStatus.requested,
          )
          .toList()
        ..sort(
          (a, b) =>
              (a.createdAt ?? a.moveIn).compareTo(b.createdAt ?? b.moveIn),
        );
  return queue.firstOrNull?.id == request.id;
}

class _BookingRequestGroupCard extends StatelessWidget {
  const _BookingRequestGroupCard({
    required this.requests,
    required this.allRequests,
    required this.onApprove,
    required this.onReject,
    required this.onViewDetails,
  });

  final List<Booking> requests;
  final List<Booking> allRequests;
  final ValueChanged<Booking> onApprove;
  final ValueChanged<Booking> onReject;
  final ValueChanged<Booking> onViewDetails;

  @override
  Widget build(BuildContext context) {
    final first = requests.first;
    final queue =
        requests
            .where((item) => item.status == BookingStatus.requested)
            .toList()
          ..sort(
            (a, b) =>
                (a.createdAt ?? a.moveIn).compareTo(b.createdAt ?? b.moveIn),
          );
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: AppDecorations.card,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${first.pgName} · Bed ${first.bedCode ?? '-'}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Text(
            '${requests.length} request${requests.length == 1 ? '' : 's'}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          for (var index = 0; index < requests.length; index++) ...[
            if (index > 0) const Divider(height: 24),
            _BookingRequestRow(
              request: requests[index],
              queuePosition: queue.indexWhere(
                (item) => item.id == requests[index].id,
              ),
              canApprove:
                  requests[index].status == BookingStatus.requested &&
                  _isFirstInQueue(requests[index], allRequests),
              onApprove: () => onApprove(requests[index]),
              onReject: () => onReject(requests[index]),
              onViewDetails: () => onViewDetails(requests[index]),
            ),
          ],
        ],
      ),
    );
  }
}

class _BookingRequestRow extends StatelessWidget {
  const _BookingRequestRow({
    required this.request,
    required this.queuePosition,
    required this.canApprove,
    required this.onApprove,
    required this.onReject,
    required this.onViewDetails,
  });

  final Booking request;
  final int queuePosition;
  final bool canApprove;
  final VoidCallback onApprove;
  final VoidCallback onReject;
  final VoidCallback onViewDetails;

  @override
  Widget build(BuildContext context) {
    final statusLabel = request.status == BookingStatus.approved
        ? 'Awaiting payment'
        : request.status == BookingStatus.confirmed
        ? 'Confirmed'
        : queuePosition == 0
        ? 'Pending'
        : queuePosition == 1
        ? 'First in queue'
        : 'In queue - ${queuePosition + 1}';
    return Column(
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
            StatusChip(
              label: statusLabel,
              color: request.status == BookingStatus.approved
                  ? AppColors.primary
                  : AppColors.due,
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text('${request.phone} · Move-in ${formatDate(request.moveIn)}'),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: onViewDetails,
          child: const Text('View details'),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            if (request.status == BookingStatus.requested ||
                request.status == BookingStatus.approved)
              Expanded(
                child: OutlinedButton(
                  onPressed: onReject,
                  child: const Text('Reject'),
                ),
              ),
            if (canApprove) ...[
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: onApprove,
                  child: const Text('Approve'),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}
