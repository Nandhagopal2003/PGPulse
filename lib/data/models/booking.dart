import 'package:pgpulse/data/models/enums.dart';

class Booking {
  const Booking({
    required this.id,
    required this.pgId,
    required this.pgName,
    required this.guestName,
    required this.phone,
    required this.sharing,
    required this.ac,
    required this.status,
    required this.moveIn,
    required this.rent,
    this.checkOut,
    this.bedCode,
    this.deposit = 0,
    this.platformFee = 0,
    this.upiApp,
    this.createdAt,
    this.bookingAmount,
    this.actualMoveOutAt,
    this.approvedAt,
    this.rejectionReason,
  });

  final String id;
  final String pgId;
  final String pgName;
  final String guestName;
  final String phone;
  final SharingType sharing;
  final bool ac;
  final BookingStatus status;
  final DateTime moveIn;
  final DateTime? checkOut;
  final String? bedCode;
  final int rent;
  final int deposit;
  final int platformFee;
  final String? upiApp;
  final DateTime? createdAt;
  final int? bookingAmount;
  final DateTime? actualMoveOutAt;
  final DateTime? approvedAt;
  final String? rejectionReason;

  Map<String, Object?> toJson() => {
    'id': id,
    'pgId': pgId,
    'pgName': pgName,
    'guestName': guestName,
    'phone': phone,
    'sharing': sharing.name,
    'ac': ac,
    'status': status.name,
    'moveIn': moveIn.toIso8601String(),
    'checkOut': checkOut?.toIso8601String(),
    'bedCode': bedCode,
    'rent': rent,
    'deposit': deposit,
    'platformFee': platformFee,
    'upiApp': upiApp,
    'createdAt': createdAt?.toIso8601String(),
    'bookingAmount': bookingAmount,
    'actualMoveOutAt': actualMoveOutAt?.toIso8601String(),
    'approvedAt': approvedAt?.toIso8601String(),
    'rejectionReason': rejectionReason,
  };

  factory Booking.fromJson(Object? value) {
    final json = Map<String, dynamic>.from(value! as Map);
    return Booking(
      id: json['id'] as String,
      pgId: json['pgId'] as String,
      pgName: json['pgName'] as String,
      guestName: json['guestName'] as String,
      phone: json['phone'] as String,
      sharing: SharingType.values.byName(json['sharing'] as String),
      ac: json['ac'] as bool,
      status: BookingStatus.values.byName(json['status'] as String),
      moveIn: DateTime.parse(json['moveIn'] as String),
      checkOut: json['checkOut'] == null
          ? null
          : DateTime.parse(json['checkOut'] as String),
      bedCode: json['bedCode'] as String?,
      rent: json['rent'] as int,
      deposit: json['deposit'] as int,
      platformFee: json['platformFee'] as int,
      upiApp: json['upiApp'] as String?,
      createdAt: json['createdAt'] == null
          ? null
          : DateTime.parse(json['createdAt'] as String),
      bookingAmount: json['bookingAmount'] as int?,
      actualMoveOutAt: json['actualMoveOutAt'] == null
          ? null
          : DateTime.parse(json['actualMoveOutAt'] as String),
      approvedAt: json['approvedAt'] == null
          ? null
          : DateTime.parse(json['approvedAt'] as String),
      rejectionReason: json['rejectionReason'] as String?,
    );
  }

  int get total => rent + deposit + platformFee;

  Booking copyWith({
    BookingStatus? status,
    String? upiApp,
    int? bookingAmount,
    DateTime? actualMoveOutAt,
    DateTime? approvedAt,
    String? rejectionReason,
  }) {
    return Booking(
      id: id,
      pgId: pgId,
      pgName: pgName,
      guestName: guestName,
      phone: phone,
      sharing: sharing,
      ac: ac,
      status: status ?? this.status,
      moveIn: moveIn,
      checkOut: checkOut,
      bedCode: bedCode,
      rent: rent,
      deposit: deposit,
      platformFee: platformFee,
      upiApp: upiApp ?? this.upiApp,
      createdAt: createdAt,
      bookingAmount: bookingAmount ?? this.bookingAmount,
      actualMoveOutAt: actualMoveOutAt ?? this.actualMoveOutAt,
      approvedAt: approvedAt ?? this.approvedAt,
      rejectionReason: rejectionReason ?? this.rejectionReason,
    );
  }
}
