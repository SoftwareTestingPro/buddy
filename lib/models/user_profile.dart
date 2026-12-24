class UserProfile {
  final String id;
  final String fullName;
  final String email;
  final String phoneNumber;
  final String state;
  final String city;
  final String bio;
  final String avatarUrl;
  final List<String> galleryPhotos;
  final String gender; // 'Male', 'Female'
  final DateTime? dateOfBirth; // Official Date of Birth
  final bool isBuddy;
  final double hourlyRate;
  final double rating;
  final int totalReviews;
  final bool isVerified;
  final List<String> categories;
  final List<String> languages;
  final int completedMeetups;
  final String? activePlanId; // e.g. 'plus', 'vip' or null
  final String upiId; // UPI VPA for receiving payouts (e.g. user@okhdfcbank)
  final double walletBalance; // Available funds for requesting meetups or withdrawing
  final double escrowBalance; // Funds currently held in safety escrow during active meetups
  final double penaltyDebt; // Unpaid cancellation penalty debt owed to the platform
  final int availabilityStartHour; // Starting hour companion is free (0..23, e.g. 16 for 4 PM)
  final int availabilityEndHour; // Ending hour companion is free (0..23, e.g. 22 for 10 PM)
  final List<int> availableDays; // Days available (1=Mon..7=Sun, default all 7 days)
  final DateTime? lastSeen;

  UserProfile({
    required this.id,
    required this.fullName,
    required this.email,
    required this.phoneNumber,
    this.state = '',
    this.city = '',
    this.bio = '',
    this.avatarUrl = '',
    this.galleryPhotos = const [],
    this.gender = '',
    this.dateOfBirth,
    this.isBuddy = false,
    this.hourlyRate = 0,
    this.rating = 0.0,
    this.totalReviews = 0,
    this.isVerified = false,
    this.categories = const [],
    this.languages = const ['English'],
    this.completedMeetups = 0,
    this.activePlanId = 'starter',
    this.upiId = '',
    this.walletBalance = 1500.0, // Default welcome balance for testing/simulation
    this.escrowBalance = 0.0,
    this.penaltyDebt = 0.0,
    this.availabilityStartHour = 10,
    this.availabilityEndHour = 22,
    this.availableDays = const [1, 2, 3, 4, 5, 6, 7],
    this.lastSeen,
  });

  bool get hasActivePlan => activePlanId != null && activePlanId!.isNotEmpty;

  /// Calculates the user's age in Years and Months
  Map<String, int>? get ageInYearsAndMonths {
    if (dateOfBirth == null) return null;
    final now = DateTime.now();
    int years = now.year - dateOfBirth!.year;
    int months = now.month - dateOfBirth!.month;
    if (now.day < dateOfBirth!.day) {
      months--;
    }
    if (months < 0) {
      years--;
      months += 12;
    }
    return {'years': years.clamp(0, 150), 'months': months.clamp(0, 11)};
  }

  /// String formatted age (e.g. "24 yrs 5 mos")
  String get ageFormatted {
    final age = ageInYearsAndMonths;
    if (age == null) return '';
    return '${age['years']} yrs ${age['months']} mos';
  }

  List<String> get allPhotos {
    final list = <String>[];
    if (avatarUrl.trim().isNotEmpty) list.add(avatarUrl.trim());
    for (final p in galleryPhotos) {
      final trimmed = p.trim();
      if (trimmed.isNotEmpty && !list.contains(trimmed)) {
        list.add(trimmed);
      }
      if (list.length >= 6) break;
    }
    return list;
  }

  /// User profile is complete only if mandatory phone number, state, city, and avatar are present
  bool get isProfileComplete =>
      phoneNumber.trim().isNotEmpty &&
      state.trim().isNotEmpty &&
      city.trim().isNotEmpty &&
      avatarUrl.trim().isNotEmpty;

  UserProfile copyWith({
    String? id,
    String? fullName,
    String? email,
    String? phoneNumber,
    String? state,
    String? city,
    String? bio,
    String? avatarUrl,
    String? gender,
    DateTime? dateOfBirth,
    bool? isBuddy,
    double? hourlyRate,
    double? rating,
    int? totalReviews,
    bool? isVerified,
    List<String>? categories,
    List<String>? languages,
    int? completedMeetups,
    String? activePlanId,
    String? upiId,
    double? walletBalance,
    double? escrowBalance,
    double? penaltyDebt,
    int? availabilityStartHour,
    int? availabilityEndHour,
    List<int>? availableDays,
    List<String>? galleryPhotos,
    DateTime? lastSeen,
  }) {
    return UserProfile(
      id: id ?? this.id,
      fullName: fullName ?? this.fullName,
      email: email ?? this.email,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      state: state ?? this.state,
      city: city ?? this.city,
      bio: bio ?? this.bio,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      gender: gender ?? this.gender,
      dateOfBirth: dateOfBirth ?? this.dateOfBirth,
      isBuddy: isBuddy ?? this.isBuddy,
      hourlyRate: hourlyRate ?? this.hourlyRate,
      rating: rating ?? this.rating,
      totalReviews: totalReviews ?? this.totalReviews,
      isVerified: isVerified ?? this.isVerified,
      categories: categories ?? this.categories,
      languages: languages ?? this.languages,
      completedMeetups: completedMeetups ?? this.completedMeetups,
      activePlanId: activePlanId ?? this.activePlanId,
      upiId: upiId ?? this.upiId,
      walletBalance: walletBalance ?? this.walletBalance,
      escrowBalance: escrowBalance ?? this.escrowBalance,
      penaltyDebt: penaltyDebt ?? this.penaltyDebt,
      availabilityStartHour: availabilityStartHour ?? this.availabilityStartHour,
      availabilityEndHour: availabilityEndHour ?? this.availabilityEndHour,
      availableDays: availableDays ?? this.availableDays,
      galleryPhotos: galleryPhotos ?? this.galleryPhotos,
      lastSeen: lastSeen ?? this.lastSeen,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'fullName': fullName,
      'email': email,
      'phoneNumber': phoneNumber,
      'state': state,
      'city': city,
      'bio': bio,
      'avatarUrl': avatarUrl,
      'gender': gender,
      'dateOfBirth': dateOfBirth?.toIso8601String(),
      'isBuddy': isBuddy,
      'hourlyRate': hourlyRate,
      'rating': rating,
      'totalReviews': totalReviews,
      'isVerified': isVerified,
      'categories': categories,
      'languages': languages,
      'completedMeetups': completedMeetups,
      'activePlanId': activePlanId,
      'upiId': upiId,
      'walletBalance': walletBalance,
      'escrowBalance': escrowBalance,
      'penaltyDebt': penaltyDebt,
      'availabilityStartHour': availabilityStartHour,
      'availabilityEndHour': availabilityEndHour,
      'availableDays': availableDays,
      'galleryPhotos': galleryPhotos,
      'lastSeen': lastSeen?.toUtc().toIso8601String(),
    };
  }

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      id: json['id'] as String,
      fullName: json['fullName'] as String? ?? 'User',
      email: json['email'] as String? ?? '',
      phoneNumber: json['phoneNumber'] as String? ?? '',
      state: json['state'] as String? ?? '',
      city: json['city'] as String? ?? '',
      bio: json['bio'] as String? ?? '',
      avatarUrl: json['avatarUrl'] as String? ?? '',
      gender: json['gender'] as String? ?? '',
      dateOfBirth: (json['dateOfBirth'] ?? json['date_of_birth']) != null
          ? DateTime.tryParse((json['dateOfBirth'] ?? json['date_of_birth']) as String)
          : null,
      isBuddy: json['isBuddy'] as bool? ?? false,
      hourlyRate: (json['hourlyRate'] as num?)?.toDouble() ?? 0.0,
      rating: (json['rating'] as num?)?.toDouble() ?? 0.0,
      totalReviews: json['totalReviews'] as int? ?? 0,
      isVerified: json['isVerified'] as bool? ?? false,
      categories: ((json['categories'] as List<dynamic>?)?.map((e) {
            final cat = e.toString().trim();
            if (cat.toLowerCase() == 'shopping assistant') return 'Shopping Buddy';
            return cat;
          }).toList() ?? []),
      languages: (json['languages'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? ['English'],
      completedMeetups: (json['completedMeetups'] ?? json['completed_meetups']) as int? ?? 0,
      activePlanId: json['activePlanId'] as String? ?? 'starter',
      upiId: json['upiId'] as String? ?? json['upi_id'] as String? ?? '',
      walletBalance: (json['walletBalance'] as num?)?.toDouble() ?? (json['wallet_balance'] as num?)?.toDouble() ?? 1500.0,
      escrowBalance: (json['escrowBalance'] as num?)?.toDouble() ?? (json['escrow_balance'] as num?)?.toDouble() ?? 0.0,
      penaltyDebt: (json['penaltyDebt'] as num?)?.toDouble() ?? (json['penalty_debt'] as num?)?.toDouble() ?? 0.0,
      availabilityStartHour: (json['availabilityStartHour'] as num?)?.toInt() ?? (json['availability_start_hour'] as num?)?.toInt() ?? 10,
      availabilityEndHour: (json['availabilityEndHour'] as num?)?.toInt() ?? (json['availability_end_hour'] as num?)?.toInt() ?? 22,
      availableDays: (json['availableDays'] as List<dynamic>?)?.map((e) => (e as num).toInt()).toList() ??
          (json['available_days'] as List<dynamic>?)?.map((e) => (e as num).toInt()).toList() ??
          const [1, 2, 3, 4, 5, 6, 7],
      galleryPhotos: (json['galleryPhotos'] as List<dynamic>?)?.map((e) => e.toString()).toList() ??
          (json['gallery_photos'] as List<dynamic>?)?.map((e) => e.toString()).toList() ??
          const [],
      lastSeen: (json['lastSeen'] ?? json['last_seen']) != null
          ? DateTime.tryParse((json['lastSeen'] ?? json['last_seen']).toString())?.toLocal()
          : null,
    );
  }
}
