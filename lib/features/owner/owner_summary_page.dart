import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pgpulse/core/theme/app_colors.dart';
import 'package:pgpulse/core/theme/app_theme.dart';
import 'package:pgpulse/core/utils/formatters.dart';
import 'package:pgpulse/core/widgets/empty_state.dart';
import 'package:pgpulse/core/widgets/status_chip.dart';
import 'package:pgpulse/data/models/bed.dart';
import 'package:pgpulse/data/models/enums.dart';
import 'package:pgpulse/data/models/rent_row.dart';
import 'package:pgpulse/data/models/room.dart';
import 'package:pgpulse/data/models/tenant.dart';
import 'package:pgpulse/data/providers.dart';
import 'package:pgpulse/features/auth/auth_provider.dart';

enum OwnerSummaryType { allBeds, occupiedBeds, vacantBeds, paid, notPaid }

extension on OwnerSummaryType {
  String get title => switch (this) {
    OwnerSummaryType.allBeds => 'Total Beds',
    OwnerSummaryType.occupiedBeds => 'Occupied Beds',
    OwnerSummaryType.vacantBeds => 'Vacant Beds',
    OwnerSummaryType.paid => 'Paid Tenants',
    OwnerSummaryType.notPaid => 'Not Paid Tenants',
  };
}

class OwnerSummaryPage extends ConsumerWidget {
  const OwnerSummaryPage({super.key, required this.type});

  final OwnerSummaryType type;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pg = ref.watch(currentOwnerPgProvider);
    final ledger = ref.watch(rentLedgerProvider);
    final allRooms = ref.watch(roomsProvider);
    final allBeds = ref.watch(ownerBedsProvider);
    final allTenants = ref.watch(tenantsProvider);
    final rooms = {
      for (final room in allRooms)
        if (room.pgId == pg.id) room.id: room,
    };
    final bedsById = <String, Bed>{};
    for (final bed in allBeds) {
      if (rooms.containsKey(bed.roomId)) {
        bedsById.putIfAbsent(bed.id, () => bed);
      }
    }
    final tenants = {
      for (final tenant in allTenants)
        if (tenant.pgId == pg.id) tenant.id: tenant,
    };
    final rentRowsByTenant = <String, RentRow>{};
    for (final row in rentRowsForPg(
      pgId: pg.id,
      ledger: ledger,
      rooms: allRooms,
      beds: allBeds,
      tenants: allTenants,
    )) {
      if (row.tenant.pgId == pg.id && rooms.containsKey(row.room.id)) {
        rentRowsByTenant.putIfAbsent(row.tenant.id, () => row);
      }
    }
    final rentRows = rentRowsByTenant.values.toList();
    final rows = switch (type) {
      OwnerSummaryType.allBeds => bedsById.values.toList(),
      OwnerSummaryType.occupiedBeds =>
        bedsById.values.where((bed) => bed.status != BedStatus.vacant).toList(),
      OwnerSummaryType.vacantBeds =>
        bedsById.values.where((bed) => bed.status == BedStatus.vacant).toList(),
      OwnerSummaryType.paid =>
        rentRows
            .where((row) => row.status == RentCollectionStatus.paid)
            .toList(),
      OwnerSummaryType.notPaid =>
        rentRows
            .where((row) => row.status != RentCollectionStatus.paid)
            .toList(),
    };

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Back to Owner Dashboard',
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.arrow_back),
        ),
        title: Text(type.title),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 860),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                Text(
                  type == OwnerSummaryType.paid ||
                          type == OwnerSummaryType.notPaid
                      ? '${pg.name} · ${formatMonth(ledger.month)}'
                      : pg.name,
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(color: AppColors.textMuted),
                ),
                const SizedBox(height: 12),
                if (rows.isEmpty)
                  _emptyState(ledger.month)
                else if (type == OwnerSummaryType.paid ||
                    type == OwnerSummaryType.notPaid)
                  for (final row in rows.cast<RentRow>()) ...[
                    _RentTenantCard(row: row, status: row.status),
                    const SizedBox(height: 12),
                  ]
                else
                  for (final bed in rows.cast<Bed>()) ...[
                    _BedCard(
                      bed: bed,
                      room: rooms[bed.roomId]!,
                      tenant: bed.status == BedStatus.vacant
                          ? null
                          : tenants[bed.tenantId],
                    ),
                    const SizedBox(height: 12),
                  ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _emptyState(DateTime month) {
    return switch (type) {
      OwnerSummaryType.allBeds => const EmptyState(
        icon: Icons.bed_outlined,
        title: 'No beds yet',
        message: 'Beds added to this PG will appear here.',
      ),
      OwnerSummaryType.occupiedBeds => const EmptyState(
        icon: Icons.person_outline,
        title: 'No occupied beds',
        message: 'Occupied beds and their assigned tenants will appear here.',
      ),
      OwnerSummaryType.vacantBeds => const EmptyState(
        icon: Icons.door_front_door_outlined,
        title: 'No vacant beds',
        message: 'All beds in this PG are currently occupied.',
      ),
      OwnerSummaryType.paid => EmptyState(
        icon: Icons.check_circle_outline,
        title: 'No paid tenants',
        message: 'No rent records are marked paid for ${formatMonth(month)}.',
      ),
      OwnerSummaryType.notPaid => EmptyState(
        icon: Icons.pending_actions_outlined,
        title: 'No pending rent',
        message: 'All rent records for ${formatMonth(month)} are marked paid.',
      ),
    };
  }
}

class _BedCard extends StatelessWidget {
  const _BedCard({required this.bed, required this.room, this.tenant});

  final Bed bed;
  final Room room;
  final Tenant? tenant;

  @override
  Widget build(BuildContext context) {
    final occupied = bed.status != BedStatus.vacant;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: AppDecorations.card,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                occupied ? Icons.person_outline : Icons.bed_outlined,
                color: occupied ? AppColors.primary : AppColors.vacant,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  tenant?.name ??
                      (occupied ? 'Tenant details unavailable' : 'Vacant bed'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              StatusChip.bed(bed.status),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Room ${room.number} · Bed ${bed.code}',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          if (tenant != null) ...[
            const SizedBox(height: 4),
            Text(
              'Mobile: ${tenant!.phone}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 4),
            Text(
              'Monthly rent: ${formatInr(tenant!.rent)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}

class _RentTenantCard extends StatelessWidget {
  const _RentTenantCard({required this.row, required this.status});

  final RentRow row;
  final RentCollectionStatus status;

  @override
  Widget build(BuildContext context) {
    final paid = status == RentCollectionStatus.paid;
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
                  row.tenant.name,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              StatusChip(
                label: status.label,
                color: paid ? AppColors.paid : AppColors.due,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Mobile: ${row.tenant.phone}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 4),
          Text(
            'Room ${row.room.number} · Bed ${row.bed.code}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 4),
          Text(
            'Monthly rent: ${formatInr(row.tenant.rent)}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
