import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../config/app_config.dart';
import '../models/user_profile.dart';

/// Supabase Service for Buddy:
/// Directly synchronizes user profiles and meetups with Supabase PostgreSQL
/// using Supabase REST API (PostgREST) with anon key headers.
class SupabaseService {
  static final SupabaseService instance = SupabaseService._internal();
  SupabaseService._internal();

  bool get isConfigured =>
      AppConfig.supabaseUrl.isNotEmpty &&
      !AppConfig.supabaseUrl.contains('your-project-id') &&
      AppConfig.supabaseAnonKey.isNotEmpty &&
      !AppConfig.supabaseAnonKey.contains('placeholder');

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        'apikey': AppConfig.supabaseAnonKey,
        'Authorization': 'Bearer ${AppConfig.supabaseAnonKey}',
        'Prefer': 'return=representation',
      };

  /// Fetch user profile from Supabase profiles table
  Future<UserProfile?> fetchProfile(String userId, {String? email}) async {
    if (!isConfigured) {
      debugPrint('[SupabaseService] Supabase credentials not set in .env; skipping fetch.');
      return null;
    }

    try {
      final query = (email != null && email.isNotEmpty)
          ? 'email=eq.${Uri.encodeComponent(email)}'
          : 'id=eq.$userId';
      final url = Uri.parse(
        '${AppConfig.supabaseUrl}/rest/v1/profiles?$query&select=*',
      );
      final response = await http.get(url, headers: _headers);

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        if (data.isNotEmpty) {
          final row = data.first as Map<String, dynamic>;
          debugPrint('[SupabaseService] Profile found in Supabase for: $userId');
          return UserProfile.fromJson({
            'id': row['id']?.toString() ?? userId,
            'fullName': row['full_name'] ?? 'User',
            'email': row['email'] ?? email ?? '',
            'phoneNumber': row['phone_number'] ?? '',
            'state': row['state'] ?? '',
            'city': row['city'] ?? '',
            'bio': row['bio'] ?? '',
            'avatarUrl': row['avatar_url'] ?? '',
            'galleryPhotos': row['gallery_photos'] ?? [],
            'lastSeen': row['last_seen'],
            'gender': row['gender'] ?? '',
            'dateOfBirth': row['date_of_birth'],
            'isBuddy': row['is_buddy'] ?? false,
            'hourlyRate': row['hourly_rate'] ?? 0.0,
            'rating': row['rating'] ?? 0.0,
            'totalReviews': row['total_reviews'] ?? 0,
            'isVerified': row['verified'] ?? false,
            'categories': row['categories'] ?? [],
            'activePlanId': row['active_plan_id'] ?? 'starter',
            'upiId': row['upi_id'] ?? '',
            'walletBalance': (row['wallet_balance'] as num?)?.toDouble() ?? 1500.0,
            'escrowBalance': (row['escrow_balance'] as num?)?.toDouble() ?? 0.0,
            'availabilityStartHour': (row['availability_start_hour'] as num?)?.toInt() ?? 10,
            'availabilityEndHour': (row['availability_end_hour'] as num?)?.toInt() ?? 22,
            'availableDays': (row['available_days'] as List<dynamic>?)?.map((e) => (e as num).toInt()).toList() ?? const [1, 2, 3, 4, 5, 6, 7],
          });
        }
      } else {
        debugPrint('[SupabaseService] Fetch failed (${response.statusCode}): ${response.body}');
      }
    } catch (e) {
      debugPrint('[SupabaseService] Error fetching profile: $e');
    }
    return null;
  }

  /// Fetch all active buddies registered on the platform from Supabase
  Future<List<UserProfile>> fetchBuddies() async {
    if (!isConfigured) return [];

    try {
      final url = Uri.parse(
        '${AppConfig.supabaseUrl}/rest/v1/profiles?is_buddy=eq.true&select=*&order=created_at.desc',
      );
      final response = await http.get(url, headers: _headers);

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((row) {
          return UserProfile.fromJson({
            'id': row['id']?.toString() ?? '',
            'fullName': row['full_name'] ?? 'Buddy',
            'email': row['email'] ?? '',
            'phoneNumber': row['phone_number'] ?? '',
            'state': row['state'] ?? '',
            'city': row['city'] ?? '',
            'bio': row['bio'] ?? '',
            'avatarUrl': row['avatar_url'] ?? '',
            'galleryPhotos': row['gallery_photos'] ?? [],
            'lastSeen': row['last_seen'],
            'gender': row['gender'] ?? '',
            'dateOfBirth': row['date_of_birth'],
            'isBuddy': row['is_buddy'] ?? true,
            'hourlyRate': row['hourly_rate'] ?? 299.0,
            'rating': (row['rating'] as num?)?.toDouble() ?? 0.0,
            'totalReviews': row['total_reviews'] ?? 0,
            'isVerified': row['verified'] ?? false,
            'categories': row['categories'] ?? [],
            'activePlanId': row['active_plan_id'] ?? 'starter',
            'upiId': row['upi_id'] ?? '',
            'walletBalance': (row['wallet_balance'] as num?)?.toDouble() ?? 1500.0,
            'escrowBalance': (row['escrow_balance'] as num?)?.toDouble() ?? 0.0,
            'availabilityStartHour': (row['availability_start_hour'] as num?)?.toInt() ?? 10,
            'availabilityEndHour': (row['availability_end_hour'] as num?)?.toInt() ?? 22,
            'availableDays': (row['available_days'] as List<dynamic>?)?.map((e) => (e as num).toInt()).toList() ?? const [1, 2, 3, 4, 5, 6, 7],
          });
        }).toList();
      } else {
        debugPrint('[SupabaseService] fetchBuddies failed (${response.statusCode}): ${response.body}');
      }
    } catch (e) {
      debugPrint('[SupabaseService] Error in fetchBuddies: $e');
    }
    return [];
  }

  /// Upsert (insert or update) user profile into Supabase
  Future<bool> saveProfile(UserProfile profile) async {
    if (!isConfigured) {
      debugPrint('[SupabaseService] Supabase credentials not set in .env; saved to local cache.');
      return false;
    }

    try {
      final url = Uri.parse('${AppConfig.supabaseUrl}/rest/v1/profiles');
      final payload = jsonEncode({
        'id': profile.id,
        'full_name': profile.fullName,
        'email': profile.email,
        'phone_number': profile.phoneNumber,
        'avatar_url': profile.avatarUrl,
        'gallery_photos': profile.galleryPhotos,
        'state': profile.state,
        'city': profile.city,
        'bio': profile.bio,
        'gender': profile.gender,
        'date_of_birth': profile.dateOfBirth?.toIso8601String(),
        'is_buddy': profile.isBuddy,
        'hourly_rate': profile.hourlyRate,
        'rating': profile.rating,
        'total_reviews': profile.totalReviews,
        'verified': profile.isVerified,
        'categories': profile.categories,
        'active_plan_id': profile.activePlanId ?? 'starter',
        'upi_id': profile.upiId,
        'wallet_balance': profile.walletBalance,
        'escrow_balance': profile.escrowBalance,
        'availability_start_hour': profile.isBuddy ? profile.availabilityStartHour : null,
        'availability_end_hour': profile.isBuddy ? profile.availabilityEndHour : null,
        'available_days': profile.isBuddy ? profile.availableDays : null,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });

      final headers = Map<String, String>.from(_headers);
      headers['Prefer'] = 'resolution=merge-duplicates,return=representation';

      final response = await http.post(url, headers: headers, body: payload);

      if (response.statusCode >= 200 && response.statusCode < 300) {
        debugPrint('[SupabaseService] Profile successfully saved to Supabase: ${profile.fullName} (${profile.id})');
        return true;
      } else {
        debugPrint('[SupabaseService] Save profile failed (${response.statusCode}): ${response.body}');
      }
    } catch (e) {
      debugPrint('[SupabaseService] Error saving profile to Supabase: $e');
    }
    return false;
  }

  /// Update profile stats (e.g. rating, total_reviews, completed_meetups, wallet_balance, escrow_balance, upi_id, penalty_debt) in Supabase
  Future<bool> updateProfileStats(
    String userId, {
    double? rating,
    int? totalReviews,
    int? completedMeetups,
    double? walletBalance,
    double? escrowBalance,
    String? upiId,
    double? penaltyDebt,
  }) async {
    if (!isConfigured) return false;

    try {
      // Delete reviews received by this user (keep reviews given by them to buddies)
      final reviewsUrl = Uri.parse('${AppConfig.supabaseUrl}/rest/v1/reviews?target_user_id=eq.$userId');
      await http.delete(reviewsUrl, headers: _headers);

      // Delete notifications for this user
      final notifsUrl = Uri.parse('${AppConfig.supabaseUrl}/rest/v1/notifications?recipient_id=eq.$userId');
      await http.delete(notifsUrl, headers: _headers);

      final url = Uri.parse('${AppConfig.supabaseUrl}/rest/v1/profiles?id=eq.$userId');
      final Map<String, dynamic> payloadMap = {};
      if (rating != null) payloadMap['rating'] = rating;
      if (totalReviews != null) payloadMap['total_reviews'] = totalReviews;
      if (completedMeetups != null) {
        payloadMap['completed_meetups'] = completedMeetups;
      }
      if (walletBalance != null) payloadMap['wallet_balance'] = walletBalance;
      if (escrowBalance != null) payloadMap['escrow_balance'] = escrowBalance;
      if (upiId != null) payloadMap['upi_id'] = upiId;
      if (penaltyDebt != null) payloadMap['penalty_debt'] = penaltyDebt;
      payloadMap['updated_at'] = DateTime.now().toUtc().toIso8601String();

      final response = await http.patch(url, headers: _headers, body: jsonEncode(payloadMap));
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (e) {
      debugPrint('[SupabaseService] Error updating profile stats: $e');
      return false;
    }
  }

  /// Delete user profile from Supabase
  Future<bool> deleteProfile(String userId) async {
    if (!isConfigured) return false;

    try {
      // Delete reviews received by this user (keep reviews given by them to buddies)
      final reviewsUrl = Uri.parse('${AppConfig.supabaseUrl}/rest/v1/reviews?target_user_id=eq.$userId');
      await http.delete(reviewsUrl, headers: _headers);

      // Delete notifications for this user
      final notifsUrl = Uri.parse('${AppConfig.supabaseUrl}/rest/v1/notifications?recipient_id=eq.$userId');
      await http.delete(notifsUrl, headers: _headers);

      final url = Uri.parse('${AppConfig.supabaseUrl}/rest/v1/profiles?id=eq.$userId');
      final response = await http.delete(url, headers: _headers);

      if (response.statusCode >= 200 && response.statusCode < 300) {
        debugPrint('[SupabaseService] Profile deleted from Supabase: $userId');
        return true;
      } else {
        debugPrint('[SupabaseService] Delete failed (${response.statusCode}): ${response.body}');
      }
    } catch (e) {
      debugPrint('[SupabaseService] Error deleting profile from Supabase: $e');
    }
    return false;
  }

  /// Save a new meetup to Supabase meetups table
  Future<bool> saveMeetup(Map<String, dynamic> meetupData) async {
    if (!isConfigured) return false;

    try {
      final url = Uri.parse('${AppConfig.supabaseUrl}/rest/v1/meetups');
      final payload = jsonEncode(meetupData);

      final headers = Map<String, String>.from(_headers);
      headers['Prefer'] = 'resolution=merge-duplicates,return=representation';

      final response = await http.post(url, headers: headers, body: payload);

      if (response.statusCode >= 200 && response.statusCode < 300) {
        debugPrint('[SupabaseService] Meetup saved to Supabase: ${meetupData['id']}');
        return true;
      } else {
        debugPrint('[SupabaseService] Save meetup failed (${response.statusCode}): ${response.body}');
      }
    } catch (e) {
      debugPrint('[SupabaseService] Error saving meetup to Supabase: $e');
    }
    return false;
  }

  /// Fetch meetups for a user (either as client or as buddy)
  Future<List<Map<String, dynamic>>> fetchUserMeetups(String userId) async {
    if (!isConfigured) return [];

    try {
      final url = Uri.parse(
        '${AppConfig.supabaseUrl}/rest/v1/meetups?or=(client_id.eq.$userId,buddy_id.eq.$userId)&order=date_time.desc',
      );
      final response = await http.get(url, headers: _headers);

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.cast<Map<String, dynamic>>();
      } else {
        debugPrint('[SupabaseService] fetchUserMeetups failed (${response.statusCode}): ${response.body}');
      }
    } catch (e) {
      debugPrint('[SupabaseService] Error in fetchUserMeetups: $e');
    }
    return [];
  }

  /// Update meetup status and optional metadata (e.g. started_at, end_pin, completed_at) in Supabase
  Future<bool> updateMeetupStatus(
    String meetupId,
    String status, {
    DateTime? startedAt,
    DateTime? completedAt,
    DateTime? cancelledAt,
    String? endPin,
    String? paymentStatus,
    String? cancelledByUserId,
    String? cancellationReason,
    double? penaltyAmount,
    double? penaltyRecovered,
  }) async {
    if (!isConfigured) return false;

    try {
      final Map<String, dynamic> payloadMap = {'status': status};
      if (startedAt != null) {
        payloadMap['started_at'] = startedAt.toUtc().toIso8601String();
      }
      if (completedAt != null) {
        payloadMap['completed_at'] = completedAt.toUtc().toIso8601String();
      }
      if (cancelledAt != null) {
        payloadMap['cancelled_at'] = cancelledAt.toUtc().toIso8601String();
      }
      if (endPin != null) {
        payloadMap['end_pin'] = endPin;
      }
      if (paymentStatus != null) {
        payloadMap['payment_status'] = paymentStatus;
      }
      if (cancelledByUserId != null) {
        payloadMap['cancelled_by_user_id'] = cancelledByUserId;
      }
      if (cancellationReason != null) {
        payloadMap['cancellation_reason'] = cancellationReason;
      }
      if (penaltyAmount != null) {
        payloadMap['penalty_amount'] = penaltyAmount;
      }
      if (penaltyRecovered != null) {
        payloadMap['penalty_recovered'] = penaltyRecovered;
      }

      final url = Uri.parse('${AppConfig.supabaseUrl}/rest/v1/meetups?id=eq.$meetupId');
      final response = await http.patch(url, headers: _headers, body: jsonEncode(payloadMap));

      if (response.statusCode >= 200 && response.statusCode < 300) {
        debugPrint('[SupabaseService] Meetup status updated to $status for $meetupId');
        return true;
      } else {
        debugPrint('[SupabaseService] Update meetup status failed (${response.statusCode}): ${response.body}');
      }
    } catch (e) {
      debugPrint('[SupabaseService] Error updating meetup status in Supabase: $e');
    }
    return false;
  }

  Future<bool> updateMeetupSuggestedTime(String meetupId, DateTime suggestedDateTime) async {
    if (!isConfigured) return false;
    try {
      final url = Uri.parse('${AppConfig.supabaseUrl}/rest/v1/meetups?id=eq.$meetupId');
      final response = await http.patch(
        url,
        headers: _headers,
        body: jsonEncode({'suggested_date_time': suggestedDateTime.toUtc().toIso8601String()}),
      );
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (e) {
      debugPrint('[SupabaseService] Error updating suggested_date_time: $e');
      return false;
    }
  }

  Future<bool> acceptSuggestedMeetupTime(String meetupId, DateTime newDateTime) async {
    if (!isConfigured) return false;
    try {
      final url = Uri.parse('${AppConfig.supabaseUrl}/rest/v1/meetups?id=eq.$meetupId');
      final response = await http.patch(
        url,
        headers: _headers,
        body: jsonEncode({
          'date_time': newDateTime.toUtc().toIso8601String(),
          'suggested_date_time': null,
          'status': 'confirmed',
        }),
      );
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (e) {
      debugPrint('[SupabaseService] Error accepting suggested time: $e');
      return false;
    }
  }

  Future<bool> updateMeetupDateTime(String meetupId, DateTime newDateTime) async {
    if (!isConfigured) return false;
    try {
      final url = Uri.parse('${AppConfig.supabaseUrl}/rest/v1/meetups?id=eq.$meetupId');
      final response = await http.patch(
        url,
        headers: _headers,
        body: jsonEncode({'date_time': newDateTime.toUtc().toIso8601String()}),
      );
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (e) {
      debugPrint('[SupabaseService] Error updating meetup date_time: $e');
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> fetchMeetupMessages(String meetupId) async {
    if (!isConfigured) return [];
    try {
      final url = Uri.parse(
        '${AppConfig.supabaseUrl}/rest/v1/meetup_messages?meetup_id=eq.$meetupId&order=created_at.asc',
      );
      final response = await http.get(url, headers: _headers);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.cast<Map<String, dynamic>>();
      }
    } catch (e) {
      debugPrint('[SupabaseService] Error fetching meetup messages: $e');
    }
    return [];
  }

  Future<bool> sendMeetupMessage({
    required String meetupId,
    required String senderId,
    required String senderName,
    required String message,
  }) async {
    if (!isConfigured) return false;
    try {
      final url = Uri.parse('${AppConfig.supabaseUrl}/rest/v1/meetup_messages');
      final response = await http.post(
        url,
        headers: _headers,
        body: jsonEncode({
          'meetup_id': meetupId,
          'sender_id': senderId,
          'sender_name': senderName,
          'message': message,
        }),
      );
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (e) {
      debugPrint('[SupabaseService] Error sending meetup message: $e');
      return false;
    }
  }

  Future<void> markMeetupMessagesAsRead(String meetupId, String currentUserId) async {
    if (!isConfigured) return;
    try {
      final url = Uri.parse(
        '${AppConfig.supabaseUrl}/rest/v1/meetup_messages?meetup_id=eq.$meetupId&sender_id=neq.$currentUserId&is_read=eq.false',
      );
      await http.patch(url, headers: _headers, body: jsonEncode({'is_read': true}));
    } catch (e) {
      debugPrint('[SupabaseService] Error marking messages read: $e');
    }
  }

  Future<Map<String, int>> fetchUnreadChatCounts(String currentUserId) async {
    if (!isConfigured) return {};
    try {
      final url = Uri.parse(
        '${AppConfig.supabaseUrl}/rest/v1/meetup_messages?sender_id=neq.$currentUserId&is_read=eq.false&select=meetup_id',
      );
      final response = await http.get(url, headers: _headers);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        final List<dynamic> data = jsonDecode(response.body);
        final Map<String, int> counts = {};
        for (final row in data) {
          final mid = row['meetup_id']?.toString();
          if (mid != null && mid.isNotEmpty) {
            counts[mid] = (counts[mid] ?? 0) + 1;
          }
        }
        return counts;
      }
    } catch (e) {
      debugPrint('[SupabaseService] Error fetching unread chat counts: $e');
    }
    return {};
  }

  /// Create and store a notification in Supabase for user1 or user2
  Future<bool> sendNotification(Map<String, dynamic> notificationData) async {
    if (!isConfigured) {
      debugPrint('[SupabaseService] Supabase not configured. Notification saved to local state only.');
      return false;
    }

    try {
      final url = Uri.parse('${AppConfig.supabaseUrl}/rest/v1/notifications');
      final payload = jsonEncode(notificationData);
      final headers = Map<String, String>.from(_headers);
      headers['Prefer'] = 'resolution=ignore-duplicates,return=representation';

      final response = await http.post(url, headers: headers, body: payload);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        debugPrint('[SupabaseService] Notification saved to Supabase: ${notificationData['title']}');
        return true;
      } else {
        debugPrint('[SupabaseService] Failed to insert notification (${response.statusCode}): ${response.body}');
      }
    } catch (e) {
      debugPrint('[SupabaseService] Error sending notification: $e');
    }
    return false;
  }

  /// Fetch notifications addressed to a user
  Future<List<Map<String, dynamic>>> fetchNotifications(String userId) async {
    if (!isConfigured) return [];

    try {
      final url = Uri.parse(
        '${AppConfig.supabaseUrl}/rest/v1/notifications?recipient_id=eq.$userId&select=*&order=created_at.desc&limit=50',
      );
      final response = await http.get(url, headers: _headers);

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.cast<Map<String, dynamic>>();
      } else {
        debugPrint('[SupabaseService] fetchNotifications failed (${response.statusCode}): ${response.body}');
      }
    } catch (e) {
      debugPrint('[SupabaseService] Error fetching notifications: $e');
    }
    return [];
  }

  /// Mark notification as read
  Future<bool> markNotificationAsRead(String notificationId) async {
    if (!isConfigured) return false;

    try {
      final url = Uri.parse(
        '${AppConfig.supabaseUrl}/rest/v1/notifications?id=eq.$notificationId',
      );
      final payload = jsonEncode({'is_read': true});
      final response = await http.patch(url, headers: _headers, body: payload);
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (e) {
      debugPrint('[SupabaseService] Error marking notification read: $e');
      return false;
    }
  }

  /// Submit a review for a user (Buddy or Client)
  Future<bool> submitReview(Map<String, dynamic> reviewData) async {
    if (!isConfigured) {
      debugPrint('[SupabaseService] Supabase not configured. Review saved locally.');
      return false;
    }

    try {
      final url = Uri.parse('${AppConfig.supabaseUrl}/rest/v1/reviews');
      final payload = jsonEncode(reviewData);
      final headers = Map<String, String>.from(_headers);
      headers['Prefer'] = 'return=representation';

      final response = await http.post(url, headers: headers, body: payload);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        debugPrint('[SupabaseService] Review submitted successfully for: ${reviewData['target_user_id']}');
        return true;
      } else {
        debugPrint('[SupabaseService] Review submission failed (${response.statusCode}): ${response.body}');
      }
    } catch (e) {
      debugPrint('[SupabaseService] Error submitting review: $e');
    }
    return false;
  }

  /// Update user's last_seen timestamp in Supabase
  Future<void> updateLastSeen(String userId) async {
    if (!isConfigured) return;
    try {
      final url = Uri.parse('${AppConfig.supabaseUrl}/rest/v1/profiles?id=eq.$userId');
      await http.patch(
        url,
        headers: _headers,
        body: jsonEncode({'last_seen': DateTime.now().toUtc().toIso8601String()}),
      );
    } catch (_) {}
  }

  /// Fetch all reviews for a specific user (displayed in their profile)
  Future<List<Map<String, dynamic>>> fetchReviewsForUser(String targetUserId) async {
    if (!isConfigured) return [];

    try {
      final url = Uri.parse(
        '${AppConfig.supabaseUrl}/rest/v1/reviews?target_user_id=eq.$targetUserId&select=*&order=created_at.desc',
      );
      final response = await http.get(url, headers: _headers);

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.cast<Map<String, dynamic>>();
      } else {
        debugPrint('[SupabaseService] fetchReviews failed (${response.statusCode}): ${response.body}');
      }
    } catch (e) {
      debugPrint('[SupabaseService] Error fetching reviews: $e');
    }
    return [];
  }

  /// Fetch all reviews submitted by a specific reviewer
  Future<List<Map<String, dynamic>>> fetchReviewsByReviewer(String reviewerId) async {
    if (!isConfigured) return [];

    try {
      final url = Uri.parse(
        '${AppConfig.supabaseUrl}/rest/v1/reviews?reviewer_id=eq.$reviewerId&select=*&order=created_at.desc',
      );
      final response = await http.get(url, headers: _headers);

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.cast<Map<String, dynamic>>();
      } else {
        debugPrint('[SupabaseService] fetchReviewsByReviewer failed (${response.statusCode}): ${response.body}');
      }
    } catch (e) {
      debugPrint('[SupabaseService] Error fetching reviews by reviewer: $e');
    }
    return [];
  }

  /// Fetch user wishlist buddy IDs from Supabase
  Future<List<String>> fetchUserWishlist(String userId) async {
    if (!isConfigured) return [];

    try {
      final url = Uri.parse(
        '${AppConfig.supabaseUrl}/rest/v1/wishlists?user_id=eq.$userId&select=buddy_id',
      );
      final response = await http.get(url, headers: _headers);

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data
            .map((item) => item['buddy_id']?.toString() ?? '')
            .where((id) => id.isNotEmpty)
            .toList();
      } else {
        debugPrint('[SupabaseService] fetchUserWishlist failed (${response.statusCode}): ${response.body}');
      }
    } catch (e) {
      debugPrint('[SupabaseService] Error in fetchUserWishlist: $e');
    }
    return [];
  }

  /// Add buddy to user wishlist in Supabase
  Future<bool> addToWishlist(String userId, String buddyId) async {
    if (!isConfigured) {
      debugPrint('[SupabaseService] Supabase not configured. Cannot add to wishlist.');
      return false;
    }

    try {
      final url = Uri.parse('${AppConfig.supabaseUrl}/rest/v1/wishlists');
      final payload = jsonEncode({
        'user_id': userId,
        'buddy_id': buddyId,
      });

      final headers = Map<String, String>.from(_headers);
      headers['Prefer'] = 'resolution=merge-duplicates,return=representation';

      final response = await http.post(url, headers: headers, body: payload);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        debugPrint('[SupabaseService] Wishlist entry saved in Supabase for user: $userId, buddy: $buddyId');
        return true;
      } else {
        debugPrint('[SupabaseService] Save wishlist failed (${response.statusCode}): ${response.body}');
        return false;
      }
    } catch (e) {
      debugPrint('[SupabaseService] Error adding to wishlist in Supabase: $e');
      return false;
    }
  }

  /// Remove buddy from user wishlist in Supabase
  Future<bool> removeFromWishlist(String userId, String buddyId) async {
    if (!isConfigured) {
      debugPrint('[SupabaseService] Supabase not configured. Cannot remove from wishlist.');
      return false;
    }

    try {
      final url = Uri.parse(
        '${AppConfig.supabaseUrl}/rest/v1/wishlists?user_id=eq.$userId&buddy_id=eq.$buddyId',
      );
      final response = await http.delete(url, headers: _headers);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        debugPrint('[SupabaseService] Wishlist entry removed from Supabase for user: $userId, buddy: $buddyId');
        return true;
      } else {
        debugPrint('[SupabaseService] Remove wishlist failed (${response.statusCode}): ${response.body}');
        return false;
      }
    } catch (e) {
      debugPrint('[SupabaseService] Error removing from wishlist in Supabase: $e');
      return false;
    }
  }
}
