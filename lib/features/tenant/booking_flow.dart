import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pgpulse/core/theme/app_colors.dart';
import 'package:pgpulse/core/theme/app_theme.dart';
import 'package:pgpulse/core/utils/formatters.dart';
import 'package:pgpulse/core/widgets/primary_button.dart';
import 'package:pgpulse/data/models/booking.dart';
import 'package:pgpulse/data/models/enums.dart';
import 'package:pgpulse/data/models/pg.dart';
import 'package:pgpulse/data/providers.dart';
import 'package:pgpulse/features/auth/auth_provider.dart';
import 'package:pgpulse/features/tenant/booking_quote.dart';
import 'package:pgpulse/features/tenant/tenant_tab.dart';
import 'package:pgpulse/features/tenant/tenant_experience.dart';

class BookingFlowPage extends ConsumerStatefulWidget {
  const BookingFlowPage({super.key, required this.pg, required this.opening});

  final Pg pg;
  final BedOpening opening;

  @override
  ConsumerState<BookingFlowPage> createState() => _BookingFlowPageState();
}

enum _BookingStep { dates, success }

class _BookingFlowPageState extends ConsumerState<BookingFlowPage> {
  late DateTime _moveInDate;
  _BookingStep _step = _BookingStep.dates;
  bool _sending = false;
  String? _bookingId;

  @override
  void initState() {
    super.initState();
    final today = dateOnly(DateTime.now());
    _moveInDate = earliestCheckIn(widget.opening, today);
  }

  StayQuote get _quote {
    return stayQuote(monthlyRent: widget.pg.priceFrom, moveInDate: _moveInDate);
  }

  @override
  Widget build(BuildContext context) {
    final quote = _quote;
    return PopScope(
      canPop: _step != _BookingStep.success && !_sending,
      child: Scaffold(
        appBar: AppBar(
          title: Text(_title),
          automaticallyImplyLeading: _step != _BookingStep.success,
        ),
        body: switch (_step) {
          _BookingStep.dates => _DatesStep(
            pg: widget.pg,
            opening: widget.opening,
            quote: quote,
            onPickDate: _pickMoveInDate,
          ),
          _BookingStep.success => _SuccessStep(
            pgName: widget.pg.name,
            bookingId: _bookingId ?? '',
            quote: quote,
            bedCode: widget.opening.code,
          ),
        },
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: switch (_step) {
              _BookingStep.dates => PrimaryButton(
                label: 'Send booking request',
                busy: _sending,
                onPressed: _sendRequest,
              ),
              _BookingStep.success => PrimaryButton(
                label: 'Go to My Stay',
                onPressed: _goToStay,
              ),
            },
          ),
        ),
      ),
    );
  }

  String get _title => switch (_step) {
    _BookingStep.dates => 'Book bed',
    _BookingStep.success => 'Booking request sent',
  };

  Future<void> _pickMoveInDate() async {
    final first = earliestCheckIn(widget.opening, DateTime.now());
    final picked = await showDatePicker(
      context: context,
      firstDate: first,
      lastDate: first.add(const Duration(days: 180)),
      initialDate: _moveInDate,
      helpText: 'Select move-in date',
    );
    if (picked == null || !mounted) {
      return;
    }
    setState(() => _moveInDate = dateOnly(picked));
  }

  Future<void> _sendRequest() async {
    final user = ref.read(authProvider);
    if (user == null || _sending) {
      return;
    }
    final profile = ref.read(tenantExperienceProvider).profile;
    if (profile == null || !profile.bookingProfileComplete) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Complete your tenant profile before sending a request.',
          ),
        ),
      );
      return;
    }
    setState(() => _sending = true);
    final quote = _quote;
    final createdAt = DateTime.now();
    final id = newBookingId(
      createdAt,
      existingIds: ref.read(bookingsProvider).map((booking) => booking.id),
    );
    final sent = ref
        .read(bookingsProvider.notifier)
        .request(
          Booking(
            id: id,
            pgId: widget.pg.id,
            pgName: widget.pg.name,
            guestName: user.name,
            phone: user.phone,
            sharing: widget.opening.sharing,
            ac: widget.pg.ac,
            status: BookingStatus.requested,
            moveIn: quote.moveInDate,
            bedCode: widget.opening.code,
            rent: quote.monthlyRent,
            createdAt: createdAt,
          ),
        );
    if (!mounted) {
      return;
    }
    if (!sent) {
      setState(() => _sending = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This bed is no longer available.')),
      );
      return;
    }
    setState(() {
      _sending = false;
      _bookingId = id;
      _step = _BookingStep.success;
    });
  }

  void _goToStay() {
    ref.read(tenantTabProvider.notifier).select(TenantTabIndex.myStay);
    Navigator.of(context).popUntil((route) => route.isFirst);
  }
}

class _DatesStep extends StatelessWidget {
  const _DatesStep({
    required this.pg,
    required this.opening,
    required this.quote,
    required this.onPickDate,
  });

  final Pg pg;
  final BedOpening opening;
  final StayQuote quote;
  final VoidCallback onPickDate;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        Text(pg.name, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 4),
        Text(
          'Bed ${opening.code} · ${opening.sharing.cardLabel}',
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(color: AppColors.textMuted),
        ),
        const SizedBox(height: 16),
        InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onPickDate,
          child: InputDecorator(
            decoration: const InputDecoration(labelText: 'Move-in date'),
            child: Text(formatDate(quote.moveInDate)),
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'First-month rent',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        _PriceCard(quote: quote),
      ],
    );
  }
}

class _PriceCard extends StatelessWidget {
  const _PriceCard({required this.quote});

  final StayQuote quote;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: AppDecorations.card,
      child: Column(
        children: [
          _PriceRow(label: 'Monthly rent', value: formatInr(quote.monthlyRent)),
          const SizedBox(height: 8),
          _PriceRow(
            label: 'Billing period',
            value:
                '${formatDate(quote.moveInDate)} – ${formatDate(quote.monthEnd)} '
                '(${quote.occupiedDays} of ${quote.daysInMonth} days)',
          ),
          const SizedBox(height: 8),
          _PriceRow(label: 'First-month rent', value: formatInr(quote.rent)),
          const SizedBox(height: 2),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              '${formatInr(quote.monthlyRent)} ÷ ${quote.daysInMonth} × '
              '${quote.occupiedDays} days (move-in date included)',
              style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
          ),
          const SizedBox(height: 8),
          _PriceRow(
            label: 'Next month onward',
            value:
                '${formatInr(quote.monthlyRent)} from '
                '${formatDate(quote.nextBillingDate)}',
          ),
          const Divider(height: 24),
          _PriceRow(
            label: 'Total payable now',
            value: formatInr(quote.total),
            strong: true,
          ),
        ],
      ),
    );
  }
}

class _PriceRow extends StatelessWidget {
  const _PriceRow({
    required this.label,
    required this.value,
    this.strong = false,
  });

  final String label;
  final String value;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final style = strong
        ? Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(color: AppColors.primary)
        : Theme.of(context).textTheme.bodyMedium;
    return Row(
      children: [
        Expanded(child: Text(label, style: style)),
        Flexible(
          child: Text(value, style: style, textAlign: TextAlign.end),
        ),
      ],
    );
  }
}

class _SuccessStep extends StatelessWidget {
  const _SuccessStep({
    required this.pgName,
    required this.bookingId,
    required this.quote,
    required this.bedCode,
  });

  final String pgName;
  final String bookingId;
  final StayQuote quote;
  final String bedCode;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
      children: [
        Center(
          child:
              Container(
                    width: 112,
                    height: 112,
                    decoration: const BoxDecoration(
                      color: AppColors.paid,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.check_rounded,
                      color: Colors.white,
                      size: 72,
                    ),
                  )
                  .animate()
                  .fadeIn(duration: 280.ms)
                  .scale(
                    begin: const Offset(0.6, 0.6),
                    end: const Offset(1, 1),
                    duration: 420.ms,
                    curve: Curves.easeOutBack,
                  ),
        ),
        const SizedBox(height: 24),
        Text(
          'Booking request sent',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 6),
        Text(
          'Waiting for owner approval. No payment was requested.',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        Text(
          pgName,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 4),
        Text(
          'Bed $bedCode · Move-in ${formatDate(quote.moveInDate)}',
          textAlign: TextAlign.center,
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(color: AppColors.textMuted),
        ),
        const SizedBox(height: 8),
        const SizedBox(height: 4),
        Text(
          'First-month prepaid rent: ${formatInr(quote.rent)}',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 16),
        Text(
          bookingId,
          textAlign: TextAlign.center,
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(color: AppColors.primary),
        ),
      ],
    );
  }
}
