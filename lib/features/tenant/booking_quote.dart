import 'package:pgpulse/core/constants/app_constants.dart';
import 'package:pgpulse/data/models/bed.dart';
import 'package:pgpulse/data/models/enums.dart';
import 'package:pgpulse/data/models/pg.dart';
import 'package:pgpulse/data/models/room.dart';
import 'package:pgpulse/data/models/tenant.dart';

DateTime dateOnly(DateTime date) => DateTime(date.year, date.month, date.day);

DateTime upcomingDecemberFirst(DateTime today) {
  final day = dateOnly(today);
  final candidate = DateTime(day.year, 12, 1);
  if (candidate.isAfter(day)) {
    return candidate;
  }
  return DateTime(day.year + 1, 12, 1);
}

class StayQuote {
  const StayQuote({
    required this.moveInDate,
    required this.monthEnd,
    required this.nextBillingDate,
    required this.monthlyRent,
    required this.rent,
    required this.occupiedDays,
    required this.daysInMonth,
    required this.total,
  });

  final DateTime moveInDate;
  final DateTime monthEnd;
  final DateTime nextBillingDate;
  final int monthlyRent;
  final int rent;
  final int occupiedDays;
  final int daysInMonth;
  final int total;
}

StayQuote stayQuote({required int monthlyRent, required DateTime moveInDate}) {
  final moveIn = dateOnly(moveInDate);
  final daysInMonth = DateTime(moveIn.year, moveIn.month + 1, 0).day;
  final monthEnd = DateTime(moveIn.year, moveIn.month, daysInMonth);
  final occupiedDays = daysInMonth - moveIn.day + 1;
  final proratedRent = (monthlyRent * occupiedDays / daysInMonth).round();
  return StayQuote(
    moveInDate: moveIn,
    monthEnd: monthEnd,
    nextBillingDate: DateTime(moveIn.year, moveIn.month + 1, 1),
    monthlyRent: monthlyRent,
    rent: proratedRent,
    occupiedDays: occupiedDays,
    daysInMonth: daysInMonth,
    total: proratedRent,
  );
}

var _bookingIdSequence = 0;

String newBookingId(DateTime now, {Iterable<String> existingIds = const []}) {
  final usedIds = existingIds.toSet();
  final prefix = 'PGP-${now.microsecondsSinceEpoch}';
  String id;
  do {
    final sequence = _bookingIdSequence++;
    id = sequence == 0 ? prefix : '$prefix-$sequence';
  } while (usedIds.contains(id));
  return id;
}

class BedOpening {
  const BedOpening({
    required this.code,
    required this.sharing,
    this.availableFrom,
  });

  final String code;
  final SharingType sharing;
  final DateTime? availableFrom;

  bool availableNowOn(DateTime today) {
    final from = availableFrom;
    if (from == null) {
      return true;
    }
    return !dateOnly(from).isAfter(dateOnly(today));
  }
}

DateTime earliestCheckIn(BedOpening opening, DateTime today) {
  final day = dateOnly(today);
  final from = opening.availableFrom;
  if (from == null) {
    return day;
  }
  final start = dateOnly(from);
  return start.isAfter(day) ? start : day;
}

/// Vacant beds are available now. Notice beds open on the checkout date.
/// Live reservations take an available-now bed first.
List<BedOpening> bedOpenings({
  required Pg pg,
  required List<Bed> ownerBeds,
  required List<Tenant> tenants,
  required List<Room> rooms,
  required int reservedNow,
  DateTime? today,
}) {
  if (pg.id == AppConstants.ownerPgId ||
      rooms.any((room) => room.pgId == pg.id)) {
    return _ownerOpenings(
      pg: pg,
      ownerBeds: ownerBeds,
      tenants: tenants,
      rooms: rooms,
      reservedNow: reservedNow,
    );
  }
  return _listedOpenings(pg, reservedNow, today ?? DateTime.now());
}

List<BedOpening> _ownerOpenings({
  required Pg pg,
  required List<Bed> ownerBeds,
  required List<Tenant> tenants,
  required List<Room> rooms,
  required int reservedNow,
}) {
  final now = <BedOpening>[];
  final later = <BedOpening>[];
  final roomIds = rooms
      .where((room) => room.pgId == pg.id)
      .map((room) => room.id)
      .toSet();
  for (final bed in ownerBeds) {
    if (!roomIds.contains(bed.roomId)) {
      continue;
    }
    final room = rooms.where((item) => item.id == bed.roomId).firstOrNull;
    final sharing = room?.sharing ?? pg.sharing.first;
    if (bed.status == BedStatus.vacant) {
      now.add(BedOpening(code: bed.id, sharing: sharing));
    } else if (bed.status == BedStatus.notice) {
      final tenant = tenants
          .where((item) => item.bedId == bed.id && !item.left)
          .firstOrNull;
      later.add(
        BedOpening(
          code: bed.id,
          sharing: sharing,
          availableFrom: tenant?.checkOut,
        ),
      );
    }
  }
  now.sort((a, b) => a.code.compareTo(b.code));
  later.sort((a, b) {
    final left = a.availableFrom ?? DateTime(2100);
    final right = b.availableFrom ?? DateTime(2100);
    final byDate = left.compareTo(right);
    return byDate != 0 ? byDate : a.code.compareTo(b.code);
  });
  final drop = reservedNow < 0
      ? 0
      : (reservedNow > now.length ? now.length : reservedNow);
  return [...now.skip(drop), ...later];
}

List<BedOpening> _listedOpenings(Pg pg, int reservedNow, DateTime today) {
  final total = pg.bedsAvailable - (reservedNow < 0 ? 0 : reservedNow);
  if (total <= 0) {
    return const [];
  }
  final hasFuture = pg.bedsAvailable > 1;
  final futureSurvives = hasFuture && reservedNow <= pg.bedsAvailable - 1;
  final futureDate = upcomingDecemberFirst(today);
  final sharing = pg.sharing.first;
  return [
    for (var i = 0; i < total; i++)
      BedOpening(
        code: 'B${i + 1}',
        sharing: sharing,
        availableFrom: futureSurvives && i == total - 1 ? futureDate : null,
      ),
  ];
}
