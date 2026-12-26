import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pgpulse/core/theme/app_colors.dart';
import 'package:pgpulse/core/utils/formatters.dart';
import 'package:pgpulse/data/models/bed.dart';
import 'package:pgpulse/data/models/enums.dart';
import 'package:pgpulse/data/models/room.dart';
import 'package:pgpulse/data/providers.dart';
import 'package:pgpulse/features/auth/auth_provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

Future<void> showBedSheet(BuildContext context, String bedId) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => BedSheet(bedId: bedId),
  );
}

class BedSheet extends ConsumerWidget {
  const BedSheet({super.key, required this.bedId});

  final String bedId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bed = ref
        .watch(ownerBedsProvider)
        .where((item) => item.id == bedId)
        .firstOrNull;
    final room = bed == null
        ? null
        : ref
              .watch(roomsProvider)
              .where((item) => item.id == bed.roomId)
              .firstOrNull;
    final tenant = bed == null || bed.tenantId == null
        ? null
        : ref
              .watch(tenantsProvider)
              .where((item) => item.id == bed.tenantId)
              .firstOrNull;

    if (bed == null || room == null) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Text('Bed details are no longer available.'),
      );
    }
    if (bed.status == BedStatus.vacant) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Text('This bed is vacant. Add a walk-in from the bed tile.'),
      );
    }

    final rentRow = tenant == null
        ? null
        : ref
              .watch(rentRowsProvider)
              .where((row) => row.tenant.id == tenant.id)
              .firstOrNull;
    final ledger = ref.watch(rentLedgerProvider);

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: 560,
        maxHeight: MediaQuery.sizeOf(context).height * 0.88,
      ),
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Bed ${bed.code} · Room ${room.number}',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Bed actions',
                onSelected: (action) {
                  if (action == 'vacant') {
                    _confirmVacate(context, ref, bed);
                  } else {
                    _showQr(context, ref, bed, room);
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'qr', child: Text('Generate QR')),
                  PopupMenuItem(value: 'vacant', child: Text('Mark as vacant')),
                ],
              ),
            ],
          ),
          const Divider(height: 24),
          Text('Occupied by', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          if (tenant == null)
            const Text('Tenant details are unavailable for this occupied bed.')
          else ...[
            Row(
              children: [
                CircleAvatar(
                  radius: 27,
                  backgroundColor: AppColors.primary.withValues(alpha: 0.12),
                  child: Text(
                    _initial(tenant.name),
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tenant.name,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '+91 ${formatPhone(tenant.phone)}',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _ContactButton(
                    label: 'WhatsApp Chat',
                    icon: Icons.chat,
                    foreground: const Color(0xFF16864A),
                    background: const Color(0xFFE7F6ED),
                    onPressed: () => _openContact(
                      context,
                      Uri.https('wa.me', '/91${tenant.phone}'),
                      'Could not open WhatsApp.',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _ContactButton(
                    label: 'Call',
                    icon: Icons.call_outlined,
                    foreground: AppColors.primary,
                    background: const Color(0xFFEAF0FF),
                    onPressed: () => _openContact(
                      context,
                      Uri(scheme: 'tel', path: '+91${tenant.phone}'),
                      'Could not start the call.',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            _InfoLine(
              icon: Icons.payments_outlined,
              label: 'Rental Amount',
              value: formatInr(tenant.rent),
            ),
            _InfoLine(
              icon: Icons.calendar_month_outlined,
              label: 'Check-in Date',
              value: formatDate(tenant.checkIn),
            ),
            _InfoLine(
              icon: Icons.receipt_long_outlined,
              label: 'Last Invoice',
              value: rentRow == null
                  ? 'No rent record available'
                  : '${formatMonth(ledger.month)} · '
                        '${formatInr(rentRow.amount)} · ${rentRow.status.label}'
                        '${rentRow.method == null ? '' : ' · ${rentRow.method}'}',
            ),
          ],
          const SizedBox(height: 16),
          Container(
            height: 52,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.paid.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              'Occupied',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: AppColors.paid,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmVacate(
    BuildContext context,
    WidgetRef ref,
    Bed bed,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Mark bed as vacant?'),
        content: Text(
          'The tenant assigned to bed ${bed.id} will be marked as '
          'moved out.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Mark vacant'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) {
      return;
    }
    ref.read(ownerBedsProvider.notifier).markVacant(bed.id);
    Navigator.of(context).pop();
  }

  void _showQr(BuildContext context, WidgetRef ref, Bed bed, Room room) {
    final pgName = ref
        .read(currentOwnerPgsProvider)
        .where((pg) => pg.id == room.pgId)
        .firstOrNull
        ?.name;
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Bed ${bed.id}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            QrImageView(
              data: 'PGPULSE|${room.pgId}|${bed.id}',
              size: 200,
              backgroundColor: Colors.white,
            ),
            const SizedBox(height: 12),
            Text(
              '${pgName ?? 'PG'} · Room ${room.number} · Bed ${bed.code}',
              textAlign: TextAlign.center,
            ),
          ],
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

Future<void> _openContact(
  BuildContext context,
  Uri uri,
  String errorMessage,
) async {
  try {
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(errorMessage)));
    }
  } on PlatformException {
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(errorMessage)));
    }
  }
}

String _initial(String name) =>
    name.trim().isEmpty ? '?' : name.trim().characters.first.toUpperCase();

class _ContactButton extends StatelessWidget {
  const _ContactButton({
    required this.label,
    required this.icon,
    required this.foreground,
    required this.background,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final Color foreground;
  final Color background;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => FilledButton.icon(
    onPressed: onPressed,
    icon: Icon(icon, size: 18),
    label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
    style: FilledButton.styleFrom(
      foregroundColor: foreground,
      backgroundColor: background,
      minimumSize: const Size.fromHeight(48),
      padding: const EdgeInsets.symmetric(horizontal: 8),
    ),
  );
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: AppColors.primary),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: AppColors.textMuted),
              ),
              const SizedBox(height: 2),
              Text(value, style: Theme.of(context).textTheme.titleMedium),
            ],
          ),
        ),
      ],
    ),
  );
}
