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
import 'package:pgpulse/features/tenant/tenant_experience.dart';
import 'package:pgpulse/screens/my_stay/active_stay_card.dart';
import 'package:share_plus/share_plus.dart';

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
    final profile = ref.watch(tenantExperienceProvider).profile;
    final activeStay = _findRentableStay(
      bookings,
      user?.phone,
      idChecked: profile?.idStatus == 'Checked',
    );

    if (activeStay == null) {
      return _NewTenantHome(
        name: user?.name ?? 'Tenant',
        recentlyViewedPgs: recentlyViewedPgs,
      );
    }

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
        if (recentlyViewedPgs.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text(
            'Recently Viewed PGs',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          for (final pg in recentlyViewedPgs.take(3)) ...[
            _RecentlyViewedPgTile(pg: pg, onTap: () => _openPg(context, pg.id)),
            const SizedBox(height: 8),
          ],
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

  Booking? _findRentableStay(
    List<Booking> bookings,
    String? phone, {
    bool idChecked = true,
  }) {
    if (phone == null) return null;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    for (final booking in bookings) {
      final checkOut = booking.checkOut;
      if (booking.phone == phone &&
          booking.status == BookingStatus.confirmed &&
          idChecked &&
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

class _NewTenantHome extends ConsumerStatefulWidget {
  const _NewTenantHome({required this.name, required this.recentlyViewedPgs});

  final String name;
  final List<Pg> recentlyViewedPgs;

  @override
  ConsumerState<_NewTenantHome> createState() => _NewTenantHomeState();
}

class _NewTenantHomeState extends ConsumerState<_NewTenantHome> {
  PgGender? _gender;
  _BudgetBand? _budget;
  _MustHave? _mustHave;

  @override
  Widget build(BuildContext context) {
    const shortcuts = [
      _ExploreShortcut(
        title: 'Home Food',
        icon: Icons.restaurant_outlined,
        color: Color(0xFFFFF0DF),
        query: ExploreQuery(food: true),
      ),
      _ExploreShortcut(
        title: 'AC Rooms',
        icon: Icons.ac_unit,
        color: Color(0xFFE5F3FF),
        query: ExploreQuery(ac: true),
      ),
      _ExploreShortcut(
        title: 'Wi-Fi',
        icon: Icons.wifi,
        color: Color(0xFFE8F5E9),
        query: ExploreQuery(wifiAvailable: true),
      ),
      _ExploreShortcut(
        title: 'Single Room',
        icon: Icons.bed_outlined,
        color: Color(0xFFF2EAFE),
        query: ExploreQuery(sharing: {SharingType.one}),
      ),
      _ExploreShortcut(
        title: 'Fully Furnished',
        icon: Icons.chair_outlined,
        color: Color(0xFFFFEAF0),
        query: ExploreQuery(furnishing: FurnishingPreference.fullyFurnished),
      ),
      _ExploreShortcut(
        title: 'Beds Available',
        icon: Icons.event_available_outlined,
        color: Color(0xFFE5F4F1),
        query: ExploreQuery(availableOnly: true),
      ),
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        Text(
          'Hi, ${widget.name}',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 4),
        Text(
          'Find your next stay in Chennai',
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(color: AppColors.textMuted),
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: TextField(
                readOnly: true,
                onTap: () => _openDiscover(_selectedQuery()),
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
              onPressed: () => _openDiscover(_selectedQuery()),
              icon: const Icon(Icons.tune),
            ),
          ],
        ),
        const SizedBox(height: 18),
        _FindYourFitCard(
          gender: _gender,
          budget: _budget,
          mustHave: _mustHave,
          onGenderChanged: (value) => setState(() {
            _gender = _gender == value ? null : value;
          }),
          onBudgetChanged: (value) => setState(() {
            _budget = _budget == value ? null : value;
          }),
          onMustHaveChanged: (value) => setState(() {
            _mustHave = _mustHave == value ? null : value;
          }),
          onSeeMatches: () => _openDiscover(_selectedQuery()),
        ),
        const SizedBox(height: 24),
        Text('Life in a PG', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: shortcuts.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: 1,
          ),
          itemBuilder: (context, index) => _ShortcutTile(
            shortcut: shortcuts[index],
            onTap: () => _openDiscover(shortcuts[index].query),
          ),
        ),
        const SizedBox(height: 24),
        Text('Why ColivPulse?', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        SizedBox(
          height: 42,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _trustBadges.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, index) =>
                _TrustBadge(badge: _trustBadges[index]),
          ),
        ),
        const SizedBox(height: 24),
        _OwnerShareCard(onShare: () => _share(context)),
        if (widget.recentlyViewedPgs.isNotEmpty) ...[
          const SizedBox(height: 24),
          Text(
            'Recently Viewed PGs',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          for (final pg in widget.recentlyViewedPgs.take(3)) ...[
            _RecentlyViewedPgTile(
              pg: pg,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => PgDetailPage(pgId: pg.id),
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
        ],
      ],
    );
  }

  ExploreQuery _selectedQuery() {
    return ExploreQuery(
      minBudget: _budget?.minBudget ?? ExploreQuery.minLimit,
      maxBudget: _budget?.maxBudget ?? ExploreQuery.maxLimit,
      gender: _gender,
      ac: _mustHave == _MustHave.ac ? true : null,
      food: _mustHave == _MustHave.food ? true : null,
      sharing: _mustHave == _MustHave.singleRoom
          ? const {SharingType.one}
          : const {},
    );
  }

  void _openDiscover(ExploreQuery query) {
    ref.read(exploreQueryLaunchProvider.notifier).launch(query);
    ref.read(tenantTabProvider.notifier).select(TenantTabIndex.discover);
  }

  Future<void> _share(BuildContext context) async {
    try {
      await SharePlus.instance.share(
        ShareParams(
          text:
              'Know a PG owner in Chennai? Help them go digital with ColivPulse.',
          subject: 'ColivPulse',
        ),
      );
    } on Exception {
      if (context.mounted) _showShareError(context);
    } on FlutterError {
      if (context.mounted) _showShareError(context);
    }
  }

  void _showShareError(BuildContext context) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Could not share ColivPulse. Please try again.'),
      ),
    );
  }
}

class _FindYourFitCard extends StatelessWidget {
  const _FindYourFitCard({
    required this.gender,
    required this.budget,
    required this.mustHave,
    required this.onGenderChanged,
    required this.onBudgetChanged,
    required this.onMustHaveChanged,
    required this.onSeeMatches,
  });

  final PgGender? gender;
  final _BudgetBand? budget;
  final _MustHave? mustHave;
  final ValueChanged<PgGender> onGenderChanged;
  final ValueChanged<_BudgetBand> onBudgetChanged;
  final ValueChanged<_MustHave> onMustHaveChanged;
  final VoidCallback onSeeMatches;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Find Your Fit', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),
          _FitChoiceGroup<PgGender>(
            title: 'Who?',
            choices: const [(PgGender.men, 'Men'), (PgGender.women, 'Women')],
            selected: gender,
            onSelected: onGenderChanged,
          ),
          const SizedBox(height: 14),
          _FitChoiceGroup<_BudgetBand>(
            title: 'Budget?',
            choices: const [
              (_BudgetBand.underSix, 'Under ₹6k'),
              (_BudgetBand.sixToNine, '₹6k–9k'),
              (_BudgetBand.ninePlus, '₹9k+'),
            ],
            selected: budget,
            onSelected: onBudgetChanged,
          ),
          const SizedBox(height: 14),
          _FitChoiceGroup<_MustHave>(
            title: 'Must-have?',
            choices: const [
              (_MustHave.ac, 'AC'),
              (_MustHave.food, 'Food'),
              (_MustHave.singleRoom, 'Single Room'),
            ],
            selected: mustHave,
            onSelected: onMustHaveChanged,
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: onSeeMatches,
              child: const Text('See matching PGs'),
            ),
          ),
        ],
      ),
    );
  }
}

class _FitChoiceGroup<T> extends StatelessWidget {
  const _FitChoiceGroup({
    required this.title,
    required this.choices,
    required this.selected,
    required this.onSelected,
  });

  final String title;
  final List<(T, String)> choices;
  final T? selected;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
            color: AppColors.textMuted,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final choice in choices)
              ChoiceChip(
                label: Text(choice.$2),
                selected: selected == choice.$1,
                showCheckmark: false,
                selectedColor: AppColors.primary,
                backgroundColor: Colors.white,
                side: BorderSide(
                  color: selected == choice.$1
                      ? AppColors.primary
                      : AppColors.border,
                ),
                labelStyle: TextStyle(
                  color: selected == choice.$1 ? Colors.white : AppColors.text,
                  fontWeight: FontWeight.w600,
                ),
                onSelected: (_) => onSelected(choice.$1),
              ),
          ],
        ),
      ],
    );
  }
}

enum _BudgetBand {
  underSix(ExploreQuery.minLimit, 5999),
  sixToNine(6000, 8999),
  ninePlus(9000, ExploreQuery.maxLimit);

  const _BudgetBand(this.minBudget, this.maxBudget);

  final int minBudget;
  final int maxBudget;
}

enum _MustHave { ac, food, singleRoom }

class _ExploreShortcut {
  const _ExploreShortcut({
    required this.title,
    required this.icon,
    required this.color,
    required this.query,
  });

  final String title;
  final IconData icon;
  final Color color;
  final ExploreQuery query;
}

class _ShortcutTile extends StatelessWidget {
  const _ShortcutTile({required this.shortcut, required this.onTap});

  final _ExploreShortcut shortcut;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: shortcut.color,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(shortcut.icon, size: 25, color: AppColors.primaryDark),
              const SizedBox(height: 8),
              Text(
                shortcut.title,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: AppColors.text,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

const _trustBadges = [
  (title: 'Zero Brokerage', icon: Icons.money_off_csred_outlined),
  (title: 'Live Beds', icon: Icons.bed_outlined),
  (title: 'Clear Rent & EB', icon: Icons.receipt_long_outlined),
  (title: 'Verified Wardens', icon: Icons.verified_user_outlined),
];

class _TrustBadge extends StatelessWidget {
  const _TrustBadge({required this.badge});

  final ({String title, IconData icon}) badge;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(badge.icon, size: 17, color: AppColors.primary),
          const SizedBox(width: 6),
          Text(
            badge.title,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: AppColors.text,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _OwnerShareCard extends StatelessWidget {
  const _OwnerShareCard({required this.onShare});

  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    final textStyle = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFEAF5F3),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFD5E9E5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Know a PG owner in Chennai?',
            style: textStyle.titleSmall?.copyWith(
              color: AppColors.text,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Help them go digital with ColivPulse.',
            style: textStyle.bodyMedium?.copyWith(color: AppColors.textMuted),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: onShare,
            icon: const Icon(Icons.share_outlined, size: 18),
            label: const Text('Share'),
          ),
        ],
      ),
    );
  }
}

class _RecentlyViewedPgTile extends StatelessWidget {
  const _RecentlyViewedPgTile({required this.pg, required this.onTap});

  final Pg pg;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final sharing = pg.sharing.isEmpty
        ? 'Sharing not specified'
        : pg.sharing.first.cardLabel;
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
                      '${pg.area} · $sharing',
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
