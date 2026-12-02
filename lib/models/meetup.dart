enum MeetupStatus { pending, confirmed, inProgress, completed, cancelled, disputed, expired, noShow }

class Meetup {
  final String id;
  final String clientId;
  final String clientName;
  final String buddyId;
  final String buddyName;
  final String activity;
  final String city;
  final DateTime dateTime;
  final int durationHours;
  final double hourlyRate;
  final double totalAmount;
  final String meetingLocation;
  final String notes;
  final MeetupStatus status;
  final String startPin;
  final String endPin;
  final DateTime? startedAt;
  final DateTime? completedAt;
  final DateTime? cancelledAt;
  final DateTime? suggestedDateTime;
  final String paymentStatus; // 'escrow_held', 'released_to_buddy', 'refunded_to_client', 'dispute_held'
  final String cancelledByUserId;
  final String cancellationReason;
  final double penaltyAmount; // Penalty charged to whoever flaked (User1 or User2)
  final double penaltyRecovered; // Penalty deducted during subsequent meetup payout
  final DateTime createdAt;

  Meetup({
    required this.id,
    required this.clientId,
    required this.clientName,
    required this.buddyId,
    required this.buddyName,
    required this.activity,
    required this.city,
    required this.dateTime,
    required this.durationHours,
    required this.hourlyRate,
    required this.totalAmount,
    required this.meetingLocation,
    this.notes = '',
    this.status = MeetupStatus.pending,
    this.startPin = '',
    this.endPin = '',
    this.startedAt,
    this.completedAt,
    this.cancelledAt,
    this.suggestedDateTime,
    this.paymentStatus = 'escrow_held',
    this.cancelledByUserId = '',
    this.cancellationReason = '',
    this.penaltyAmount = 0.0,
    this.penaltyRecovered = 0.0,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  /// Calculates the dynamic auto-expiry deadline for pending requests:
  /// Ensures companion (User 2) is ALWAYS guaranteed at least a 20-minute response window
  /// from the moment the meetup is requested, while never expiring later than the meetup time.
  DateTime get autoExpiryDeadline {
    final standardDeadline = dateTime.subtract(const Duration(hours: 2));
    final guaranteedMinimumDeadline = createdAt.add(const Duration(minutes: 20));

    // Pick the later deadline so User 2 is guaranteed at least 20 mins to see and respond
    final effectiveDeadline = standardDeadline.isAfter(guaranteedMinimumDeadline)
        ? standardDeadline
        : guaranteedMinimumDeadline;

    // Never allow expiry after the meetup has actually started
    return effectiveDeadline.isBefore(dateTime) ? effectiveDeadline : dateTime;
  }

  /// Whether this meetup had to use the guaranteed minimum window (< 140 min lead time)
  bool get isShortNoticeOrBoundaryMeetup {
    return dateTime.difference(createdAt).inMinutes < 140;
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'clientId': clientId,
      'clientName': clientName,
      'buddyId': buddyId,
      'buddyName': buddyName,
      'activity': activity,
      'city': city,
      'dateTime': dateTime.toIso8601String(),
      'durationHours': durationHours,
      'hourlyRate': hourlyRate,
      'totalAmount': totalAmount,
      'meetingLocation': meetingLocation,
      'notes': notes,
      'status': status.name,
      'startPin': startPin,
      'endPin': endPin,
      'startedAt': startedAt?.toIso8601String(),
      'completedAt': completedAt?.toIso8601String(),
      'cancelledAt': cancelledAt?.toIso8601String(),
      'suggestedDateTime': suggestedDateTime?.toIso8601String(),
      'paymentStatus': paymentStatus,
      'cancelledByUserId': cancelledByUserId,
      'cancellationReason': cancellationReason,
      'penaltyAmount': penaltyAmount,
      'penaltyRecovered': penaltyRecovered,
      'createdAt': createdAt.toIso8601String(),
    };
  }

  factory Meetup.fromJson(Map<String, dynamic> json) {
    final rawStartPin = json['startPin'] as String? ?? json['start_pin'] as String? ?? '';

    return Meetup(
      id: json['id'] as String,
      clientId: json['clientId'] as String? ?? json['client_id'] as String? ?? '',
      clientName: json['clientName'] as String? ?? json['client_name'] as String? ?? 'Client',
      buddyId: json['buddyId'] as String? ?? json['buddy_id'] as String? ?? '',
      buddyName: json['buddyName'] as String? ?? json['buddy_name'] as String? ?? 'Buddy',
      activity: () {
        final rawActivity = json['activity'] as String? ?? 'Hangout';
        if (rawActivity.trim().toLowerCase() == 'shopping assistant') {
          return 'Shopping Buddy';
        }
        return rawActivity;
      }(),
      city: json['city'] as String? ?? '',
      dateTime: DateTime.parse((json['dateTime'] ?? json['date_time']) as String),
      durationHours: (json['durationHours'] ?? json['duration_hours']) as int? ?? 2,
      hourlyRate: ((json['hourlyRate'] ?? json['hourly_rate']) as num).toDouble(),
      totalAmount: ((json['totalAmount'] ?? json['total_amount']) as num).toDouble(),
      meetingLocation: (json['meetingLocation'] ?? json['meeting_location']) as String? ?? '',
      notes: json['notes'] as String? ?? '',
      status: MeetupStatus.values.firstWhere(
        (e) => e.name == json['status'],
        orElse: () => MeetupStatus.pending,
      ),
      startPin: rawStartPin,
      endPin: (json['endPin'] ?? json['end_pin']) as String? ?? '',
      startedAt: (json['startedAt'] ?? json['started_at']) != null ? DateTime.tryParse((json['startedAt'] ?? json['started_at']) as String) : null,
      completedAt: (json['completedAt'] ?? json['completed_at']) != null ? DateTime.tryParse((json['completedAt'] ?? json['completed_at']) as String) : null,
      cancelledAt: (json['cancelledAt'] ?? json['cancelled_at']) != null ? DateTime.tryParse((json['cancelledAt'] ?? json['cancelled_at']) as String) : null,
      suggestedDateTime: (json['suggestedDateTime'] ?? json['suggested_date_time']) != null ? DateTime.tryParse((json['suggestedDateTime'] ?? json['suggested_date_time']) as String) : null,
      paymentStatus: (json['paymentStatus'] ?? json['payment_status']) as String? ?? 'escrow_held',
      cancelledByUserId: json['cancelledByUserId'] as String? ?? json['cancelled_by_user_id'] as String? ?? '',
      cancellationReason: json['cancellationReason'] as String? ?? json['cancellation_reason'] as String? ?? '',
      penaltyAmount: (json['penaltyAmount'] as num?)?.toDouble() ?? (json['penalty_amount'] as num?)?.toDouble() ?? 0.0,
      penaltyRecovered: (json['penaltyRecovered'] as num?)?.toDouble() ?? (json['penalty_recovered'] as num?)?.toDouble() ?? 0.0,
      createdAt: (json['createdAt'] ?? json['created_at']) != null ? DateTime.tryParse((json['createdAt'] ?? json['created_at']) as String) : null,
    );
  }
}
