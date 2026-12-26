import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pgpulse/core/theme/app_colors.dart';
import 'package:pgpulse/core/utils/formatters.dart';
import 'package:pgpulse/data/models/booking.dart';
import 'package:pgpulse/data/models/enums.dart';
import 'package:pgpulse/data/models/pg.dart';
import 'package:pgpulse/data/providers.dart';
import 'package:pgpulse/features/auth/auth_provider.dart';
import 'package:pgpulse/features/tenant/explore_query.dart';
import 'package:pgpulse/features/tenant/pg_detail_page.dart';
import 'package:pgpulse/features/tenant/rent_payment_details_page.dart';
import 'package:pgpulse/features/tenant/tenant_tab.dart';
import 'package:pgpulse/screens/my_stay/active_stay_card.dart';

const _homeAreas = ['Ambattur', 'OMR', 'Thoraipakkam', 'Tambaram', 'Guindy'];

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider);
    final allListings = ref.watch(listingsProvider);
    final bookings = ref.watch(bookingsProvider);
    final inventory = [
      for (final pg in allListings)
        pg.copyWith(bedsAvailable: listedBeds(pg, bookings)),
    ];
    final recentlyViewedIds = ref.watch(recentlyViewedPgsProvider);
    final recentlyViewedPgs = [
      for (final id in recentlyViewedIds)
        for (final pg in inventory)
          if (pg.id == id) pg,
    ];
    final activeStay = _findRentableStay(bookings, user?.phone);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        Text(
          'Hi, ${user?.name ?? 'Tenant'}',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 4),
        Text(
          'Find a PG in Chennai',
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(color: AppColors.textMuted),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: TextField(
                readOnly: true,
                onTap: () => _openExplore(ref),
                decoration: const InputDecoration(
                  hintText: 'Search PG or area',
                  prefixIcon: Icon(Icons.search),
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              tooltip: 'Filters',
              style: IconButton.styleFrom(
                backgroundColor: AppColors.accent,
                foregroundColor: const Color(0xFF1C1403),
              ),
              onPressed: () => _openExplore(ref),
              icon: const Icon(Icons.tune),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 40,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _homeAreas.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, index) {
              final area = _homeAreas[index];
              return ChoiceChip(
                label: Text(area),
                selected: false,
                showCheckmark: false,
                onSelected: (_) {
                  ref.read(exploreAreaProvider.notifier).select(area);
                  _openExplore(ref);
                },
              );
            },
          ),
        ),
        if (activeStay != null) ...[
          const SizedBox(height: 16),
          ActiveStayCard(
            stay: activeStay,
            area: _areaFor(allListings, activeStay.pgId),
            onPayRent: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => RentPaymentDetailsPage(
                  stay: activeStay,
                  tenantName: user?.name ?? activeStay.guestName,
                ),
              ),
            ),
          ),
        ],
        const SizedBox(height: 20),
        Text(
          'Recently Viewed PGs',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        if (recentlyViewedPgs.isEmpty)
          Text(
            'PGs you open while browsing will appear here.',
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: AppColors.textMuted),
          )
        else
          for (final pg in recentlyViewedPgs.take(3)) ...[
            _RecentlyViewedPgTile(pg: pg, onTap: () => _openPg(context, pg.id)),
            const SizedBox(height: 8),
          ],
      ],
    );
  }

  void _openExplore(WidgetRef ref) {
    ref.read(tenantTabProvider.notifier).select(TenantTabIndex.discover);
  }

  void _openPg(BuildContext context, String pgId) {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => PgDetailPage(pgId: pgId)));
  }

  Booking? _findRentableStay(List<Booking> bookings, String? phone) {
    if (phone == null) return null;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    for (final booking in bookings) {
      final checkOut = booking.checkOut;
      if (booking.phone == phone &&
          booking.status == BookingStatus.confirmed &&
          booking.actualMoveOutAt == null &&
          (checkOut == null ||
              !DateTime(
                checkOut.year,
                checkOut.month,
                checkOut.day,
              ).isBefore(today))) {
        return booking;
      }
    }
    return null;
  }

  String _areaFor(List<Pg> listings, String pgId) {
    for (final pg in listings) {
      if (pg.id == pgId) return pg.area;
    }
    return 'Chennai';
  }
}

class _RecentlyViewedPgTile extends StatelessWidget {
  const _RecentlyViewedPgTile({required this.pg, required this.onTap});

  final Pg pg;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      pg.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(
                      '${pg.area} · ${pg.sharing.first.cardLabel}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                formatInr(pg.priceFrom),
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(color: AppColors.primary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
