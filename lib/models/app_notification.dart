class AppNotification {
  final String id;
  final String recipientId; // user1 or user2 id
  final String senderId;
  final String senderName;
  final String meetupId;
  final String title;
  final String message;
  final String type; // 'meetup_request', 'meetup_accepted', 'meetup_declined', 'meetup_cancelled', 'meetup_started', 'meetup_ended', 'dispute'
  final DateTime createdAt;
  final bool isRead;

  AppNotification({
    required this.id,
    required this.recipientId,
    required this.senderId,
    required this.senderName,
    required this.meetupId,
    required this.title,
    required this.message,
    required this.type,
    required this.createdAt,
    this.isRead = false,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'recipient_id': recipientId,
        'sender_id': senderId,
        'sender_name': senderName,
        'meetup_id': meetupId,
        'title': title,
        'message': message,
        'type': type,
        'created_at': createdAt.toUtc().toIso8601String(),
        'is_read': isRead,
      };

  factory AppNotification.fromJson(Map<String, dynamic> json) {
    DateTime parsedDate;
    try {
      final dateStr = json['created_at']?.toString() ?? '';
      parsedDate = DateTime.parse(dateStr).toLocal();
    } catch (_) {
      parsedDate = DateTime.now();
    }

    return AppNotification(
      id: json['id']?.toString() ?? '',
      recipientId: json['recipient_id']?.toString() ?? '',
      senderId: json['sender_id']?.toString() ?? '',
      senderName: json['sender_name']?.toString() ?? '',
      meetupId: json['meetup_id']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      message: json['message']?.toString() ?? '',
      type: json['type']?.toString() ?? 'general',
      createdAt: parsedDate,
      isRead: json['is_read'] == true,
    );
  }

  AppNotification copyWith({
    String? id,
    String? recipientId,
    String? senderId,
    String? senderName,
    String? meetupId,
    String? title,
    String? message,
    String? type,
    DateTime? createdAt,
    bool? isRead,
  }) {
    return AppNotification(
      id: id ?? this.id,
      recipientId: recipientId ?? this.recipientId,
      senderId: senderId ?? this.senderId,
      senderName: senderName ?? this.senderName,
      meetupId: meetupId ?? this.meetupId,
      title: title ?? this.title,
      message: message ?? this.message,
      type: type ?? this.type,
      createdAt: createdAt ?? this.createdAt,
      isRead: isRead ?? this.isRead,
    );
  }
}
