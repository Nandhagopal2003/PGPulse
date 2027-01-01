enum OwnerApplicationStatus { pending, approved, rejected }

class OwnerApplication {
  const OwnerApplication({
    required this.id,
    required this.ownerId,
    required this.ownerName,
    required this.mobile,
    required this.email,
    required this.businessName,
    required this.address,
    required this.buildingCount,
    required this.verificationDetails,
    required this.photoPaths,
    required this.documentPaths,
    this.passwordSalt,
    this.passwordHash,
    this.whatsapp,
    this.homeAddress,
    this.emergencyContactName,
    this.emergencyContactPhone,
    this.ownerPhotoPath,
    this.pgType,
    this.fullAddress,
    this.area,
    this.city,
    this.pincode,
    this.nearbyLandmark,
    this.floors,
    this.yearStarted,
    this.managerName,
    this.managerPhone,
    this.totalRooms,
    this.totalBeds,
    this.vacantBeds,
    this.sharingRents = const {},
    this.acType,
    this.advanceAmount,
    this.noticePeriodDays,
    this.electricity,
    this.facilities = const [],
    this.houseRules,
    this.gateClosingTime,
    this.licenceStatus,
    this.ownerIdType,
    this.agreedToContact = false,
    required this.status,
    required this.submittedAt,
    this.reviewedAt,
    this.reviewNote,
    this.history = const [],
  });

  final String id;
  final String ownerId;
  final String ownerName;
  final String mobile;
  final String email;
  final String businessName;
  final String address;
  final int buildingCount;
  final String verificationDetails;
  final List<String> photoPaths;
  final List<String> documentPaths;
  final String? passwordSalt;
  final String? passwordHash;
  final String? whatsapp;
  final String? homeAddress;
  final String? emergencyContactName;
  final String? emergencyContactPhone;
  final String? ownerPhotoPath;
  final String? pgType;
  final String? fullAddress;
  final String? area;
  final String? city;
  final String? pincode;
  final String? nearbyLandmark;
  final int? floors;
  final int? yearStarted;
  final String? managerName;
  final String? managerPhone;
  final int? totalRooms;
  final int? totalBeds;
  final int? vacantBeds;
  final Map<String, int> sharingRents;
  final String? acType;
  final int? advanceAmount;
  final int? noticePeriodDays;
  final String? electricity;
  final List<String> facilities;
  final String? houseRules;
  final String? gateClosingTime;
  final String? licenceStatus;
  final String? ownerIdType;
  final bool agreedToContact;
  final OwnerApplicationStatus status;
  final DateTime submittedAt;
  final DateTime? reviewedAt;
  final String? reviewNote;
  final List<OwnerApplicationHistory> history;

  Map<String, Object?> toJson() => {
    'id': id,
    'ownerId': ownerId,
    'ownerName': ownerName,
    'mobile': mobile,
    'email': email,
    'businessName': businessName,
    'address': address,
    'buildingCount': buildingCount,
    'verificationDetails': verificationDetails,
    'photoPaths': photoPaths,
    'documentPaths': documentPaths,
    'passwordSalt': passwordSalt,
    'passwordHash': passwordHash,
    'whatsapp': whatsapp,
    'homeAddress': homeAddress,
    'emergencyContactName': emergencyContactName,
    'emergencyContactPhone': emergencyContactPhone,
    'ownerPhotoPath': ownerPhotoPath,
    'pgType': pgType,
    'fullAddress': fullAddress,
    'area': area,
    'city': city,
    'pincode': pincode,
    'nearbyLandmark': nearbyLandmark,
    'floors': floors,
    'yearStarted': yearStarted,
    'managerName': managerName,
    'managerPhone': managerPhone,
    'totalRooms': totalRooms,
    'totalBeds': totalBeds,
    'vacantBeds': vacantBeds,
    'sharingRents': sharingRents,
    'acType': acType,
    'advanceAmount': advanceAmount,
    'noticePeriodDays': noticePeriodDays,
    'electricity': electricity,
    'facilities': facilities,
    'houseRules': houseRules,
    'gateClosingTime': gateClosingTime,
    'licenceStatus': licenceStatus,
    'ownerIdType': ownerIdType,
    'agreedToContact': agreedToContact,
    'status': status.name,
    'submittedAt': submittedAt.toIso8601String(),
    'reviewedAt': reviewedAt?.toIso8601String(),
    'reviewNote': reviewNote,
    'history': history.map((item) => item.toJson()).toList(),
  };

  factory OwnerApplication.fromJson(Object? value) {
    final json = Map<String, dynamic>.from(value! as Map);
    return OwnerApplication(
      id: json['id'] as String,
      ownerId: json['ownerId'] as String,
      ownerName: json['ownerName'] as String,
      mobile: json['mobile'] as String,
      email: json['email'] as String,
      businessName: json['businessName'] as String,
      address: json['address'] as String,
      buildingCount: json['buildingCount'] as int,
      verificationDetails: json['verificationDetails'] as String,
      photoPaths: (json['photoPaths'] as List).cast<String>(),
      documentPaths: (json['documentPaths'] as List).cast<String>(),
      passwordSalt: json['passwordSalt'] as String?,
      passwordHash: json['passwordHash'] as String?,
      whatsapp: json['whatsapp'] as String?,
      homeAddress: json['homeAddress'] as String?,
      emergencyContactName: json['emergencyContactName'] as String?,
      emergencyContactPhone: json['emergencyContactPhone'] as String?,
      ownerPhotoPath: json['ownerPhotoPath'] as String?,
      pgType: json['pgType'] as String?,
      fullAddress: json['fullAddress'] as String?,
      area: json['area'] as String?,
      city: json['city'] as String?,
      pincode: json['pincode'] as String?,
      nearbyLandmark: json['nearbyLandmark'] as String?,
      floors: json['floors'] as int?,
      yearStarted: json['yearStarted'] as int?,
      managerName: json['managerName'] as String?,
      managerPhone: json['managerPhone'] as String?,
      totalRooms: json['totalRooms'] as int?,
      totalBeds: json['totalBeds'] as int?,
      vacantBeds: json['vacantBeds'] as int?,
      sharingRents: Map<String, int>.from(
        json['sharingRents'] as Map? ?? const {},
      ),
      acType: json['acType'] as String?,
      advanceAmount: json['advanceAmount'] as int?,
      noticePeriodDays: json['noticePeriodDays'] as int?,
      electricity: json['electricity'] as String?,
      facilities: (json['facilities'] as List? ?? const []).cast<String>(),
      houseRules: json['houseRules'] as String?,
      gateClosingTime: json['gateClosingTime'] as String?,
      licenceStatus: json['licenceStatus'] as String?,
      ownerIdType: json['ownerIdType'] as String?,
      agreedToContact: json['agreedToContact'] as bool? ?? false,
      status: OwnerApplicationStatus.values.byName(json['status'] as String),
      submittedAt: DateTime.parse(json['submittedAt'] as String),
      reviewedAt: json['reviewedAt'] == null
          ? null
          : DateTime.parse(json['reviewedAt'] as String),
      reviewNote: json['reviewNote'] as String?,
      history: (json['history'] as List? ?? const [])
          .map((item) => OwnerApplicationHistory.fromJson(item))
          .toList(),
    );
  }

  OwnerApplication copyWith({
    OwnerApplicationStatus? status,
    DateTime? reviewedAt,
    String? reviewNote,
    bool clearReviewNote = false,
    List<OwnerApplicationHistory>? history,
  }) {
    return OwnerApplication(
      id: id,
      ownerId: ownerId,
      ownerName: ownerName,
      mobile: mobile,
      email: email,
      businessName: businessName,
      address: address,
      buildingCount: buildingCount,
      verificationDetails: verificationDetails,
      photoPaths: photoPaths,
      documentPaths: documentPaths,
      passwordSalt: passwordSalt,
      passwordHash: passwordHash,
      whatsapp: whatsapp,
      homeAddress: homeAddress,
      emergencyContactName: emergencyContactName,
      emergencyContactPhone: emergencyContactPhone,
      ownerPhotoPath: ownerPhotoPath,
      pgType: pgType,
      fullAddress: fullAddress,
      area: area,
      city: city,
      pincode: pincode,
      nearbyLandmark: nearbyLandmark,
      floors: floors,
      yearStarted: yearStarted,
      managerName: managerName,
      managerPhone: managerPhone,
      totalRooms: totalRooms,
      totalBeds: totalBeds,
      vacantBeds: vacantBeds,
      sharingRents: sharingRents,
      acType: acType,
      advanceAmount: advanceAmount,
      noticePeriodDays: noticePeriodDays,
      electricity: electricity,
      facilities: facilities,
      houseRules: houseRules,
      gateClosingTime: gateClosingTime,
      licenceStatus: licenceStatus,
      ownerIdType: ownerIdType,
      agreedToContact: agreedToContact,
      status: status ?? this.status,
      submittedAt: submittedAt,
      reviewedAt: reviewedAt ?? this.reviewedAt,
      reviewNote: clearReviewNote ? null : reviewNote ?? this.reviewNote,
      history: history ?? this.history,
    );
  }
}

class OwnerApplicationHistory {
  const OwnerApplicationHistory({
    required this.status,
    required this.at,
    this.note,
  });

  final OwnerApplicationStatus status;
  final DateTime at;
  final String? note;

  Map<String, Object?> toJson() => {
    'status': status.name,
    'at': at.toIso8601String(),
    'note': note,
  };

  factory OwnerApplicationHistory.fromJson(Object? value) {
    final json = Map<String, dynamic>.from(value! as Map);
    return OwnerApplicationHistory(
      status: OwnerApplicationStatus.values.byName(json['status'] as String),
      at: DateTime.parse(json['at'] as String),
      note: json['note'] as String?,
    );
  }
}
