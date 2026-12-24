import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../config/app_config.dart';
import '../models/user_profile.dart';
import '../models/meetup.dart';
import '../models/review.dart';
import 'notification_service.dart';
import 'supabase_service.dart';

class BuddyRepository extends ChangeNotifier {
  UserProfile? _currentUser;
  final List<UserProfile> _buddies = [];
  final List<Meetup> _meetups = [];
  final Set<String> _wishlistBuddyIds = {};
  final List<Review> _reviews = [];
  final Map<String, int> _startPinAttempts = {};
  final Map<String, DateTime> _startPinLockoutUntil = {};
  final Map<String, int> _endPinAttempts = {};
  final Map<String, DateTime> _endPinLockoutUntil = {};
  bool _isLoading = false;

  bool isStartPinLocked(String meetupId) {
    final until = _startPinLockoutUntil[meetupId];
    if (until == null) return false;
    if (DateTime.now().isAfter(until)) {
      _startPinLockoutUntil.remove(meetupId);
      _startPinAttempts.remove(meetupId);
      return false;
    }
    return true;
  }

  int startPinRemainingAttempts(String meetupId) =>
      (5 - (_startPinAttempts[meetupId] ?? 0)).clamp(0, 5);

  bool isEndPinLocked(String meetupId) {
    final until = _endPinLockoutUntil[meetupId];
    if (until == null) return false;
    if (DateTime.now().isAfter(until)) {
      _endPinLockoutUntil.remove(meetupId);
      _endPinAttempts.remove(meetupId);
      return false;
    }
    return true;
  }

  int endPinRemainingAttempts(String meetupId) =>
      (5 - (_endPinAttempts[meetupId] ?? 0)).clamp(0, 5);
  int _activeHomeTabIndex = 0;

  late final GoogleSignIn _googleSignIn;

  UserProfile? get currentUser => _currentUser;
  bool get isAuthenticated => _currentUser != null;
  bool get isLoading => _isLoading;
  int get activeHomeTabIndex => _activeHomeTabIndex;

  void setActiveHomeTab(int index) {
    _activeHomeTabIndex = index;
    notifyListeners();
  }
  List<UserProfile> get buddies => List.unmodifiable(_buddies);
  List<Meetup> get meetups => List.unmodifiable(_meetups);
  bool get canRequestMeetups => _currentUser != null && _currentUser!.hasActivePlan;
  Set<String> get wishlistBuddyIds => Set.unmodifiable(_wishlistBuddyIds);
  List<Review> get reviews => List.unmodifiable(_reviews);
  List<UserProfile> get wishlistedBuddies =>
      _buddies.where((b) => _wishlistBuddyIds.contains(b.id)).toList();

  bool isWishlisted(String buddyId) => _wishlistBuddyIds.contains(buddyId);

  static final BuddyRepository instance = BuddyRepository._internal();
  BuddyRepository._internal() {
    _initGoogleSignIn();
  }

  void _initGoogleSignIn([String? overrideClientId]) {
    final clientId = overrideClientId ??
        (kIsWeb && AppConfig.googleClientId.isNotEmpty && !AppConfig.googleClientId.startsWith('your-')
            ? AppConfig.googleClientId
            : null);

    _googleSignIn = GoogleSignIn(
      clientId: clientId,
      scopes: const [
        'email',
        'profile',
      ],
    );

    // Listen to Google Sign-In account changes
    _googleSignIn.onCurrentUserChanged.listen((GoogleSignInAccount? account) async {
      if (account != null) {
        final displayName = account.displayName ?? 'Google User';
        final email = account.email;
        final photoUrl = account.photoUrl ?? '';

        final existingAvatar = _currentUser?.avatarUrl ?? '';
        final avatarToUse = existingAvatar.isNotEmpty ? existingAvatar : photoUrl;

        _currentUser = UserProfile(
          id: account.id,
          fullName: displayName,
          email: email,
          phoneNumber: _currentUser?.phoneNumber ?? '',
          state: _currentUser?.state ?? '',
          city: _currentUser?.city ?? '',
          bio: _currentUser?.bio ?? '',
          avatarUrl: avatarToUse,
          isBuddy: _currentUser?.isBuddy ?? false,
          hourlyRate: _currentUser?.hourlyRate ?? 0.0,
          rating: _currentUser?.rating ?? 0.0,
          totalReviews: _currentUser?.totalReviews ?? 0,
          isVerified: _currentUser?.isVerified ?? false,
          categories: _currentUser?.categories ?? const [],
          activePlanId: _currentUser?.activePlanId,
        );

        await _saveUserSession();
        notifyListeners();
      }
    });

    // One Tap is triggered from GoogleLoginScreen so it does not overlap OnboardingScreen
  }

  void triggerWebOneTapIfNeeded() {
    if (kIsWeb && _currentUser == null) {
      _googleSignIn.signInSilently();
    }
  }

  void updateGoogleClientId(String newClientId) {
    _initGoogleSignIn(newClientId);
  }

  Future<void> init() async {
    _setLoading(true);

    // Fetch live registered buddies from Supabase
    await loadRemoteBuddies();

    // Try loading cached user session
    final prefs = await SharedPreferences.getInstance();
    final userJson = prefs.getString('cached_user_profile');
    if (userJson != null) {
      try {
        _currentUser = UserProfile.fromJson(jsonDecode(userJson) as Map<String, dynamic>);
        // Background sync latest profile from Supabase if online
        if (_currentUser != null) {
          SupabaseService.instance
              .fetchProfile(_currentUser!.id, email: _currentUser!.email)
              .then((remote) {
            if (remote != null) {
              _currentUser = remote;
              _saveUserSession();
              notifyListeners();
            } else {
              // Profile was deleted from Supabase — sign out locally
              signOut();
            }
          });
        }
      } catch (e) {
        debugPrint('Error restoring user session: $e');
      }
    }

    // Clear any legacy local caches for meetups/wishlist; Supabase is the source of truth
    await prefs.remove('cached_meetups');
    await prefs.remove('cached_wishlist');

    // Refresh meetups & wishlist from Supabase if user exists
    if (_currentUser != null) {
      loadRemoteMeetups();
      loadRemoteWishlist();
      loadMySubmittedReviews();
      if (_currentUser != null) {
        SupabaseService.instance.updateLastSeen(_currentUser!.id);
      }
    }

    _setLoading(false);
  }

  /// Fetch and merge live verified buddies from Supabase database
  Future<void> loadRemoteBuddies() async {
    try {
      final remoteList = await SupabaseService.instance.fetchBuddies();
      if (remoteList.isNotEmpty) {
        // Keep sample buddies that aren't in remote, but prioritize/update remote buddies
        for (final remoteBuddy in remoteList) {
          final idx = _buddies.indexWhere((b) => b.id == remoteBuddy.id);
          if (idx >= 0) {
            _buddies[idx] = remoteBuddy;
          } else {
            _buddies.insert(0, remoteBuddy);
          }
        }
        notifyListeners();
      }
    } catch (e) {
      debugPrint('Error loading remote buddies: $e');
    }
  }

  /// Fetch user meetups from Supabase and synchronize with local state
  Future<void> loadRemoteMeetups() async {
    if (_currentUser == null) return;
    try {
      final remoteData = await SupabaseService.instance.fetchUserMeetups(_currentUser!.id);
      
      // Synchronize remote meetups with local cache (including empty list when deleted remotely)
      final remotemeetups = remoteData.map((row) {
          final rawDateTimeStr = row['date_time']?.toString() ?? '';
          DateTime parsedDateTime = DateTime.tryParse(rawDateTimeStr) ?? DateTime.now();
          // Ensure timestamp is converted from UTC to local IST
          if (parsedDateTime.isUtc) {
            parsedDateTime = parsedDateTime.toLocal();
          }

          final rawStartedAt = row['started_at']?.toString();
          DateTime? parsedStartedAt;
          if (rawStartedAt != null && rawStartedAt.isNotEmpty) {
            parsedStartedAt = DateTime.tryParse(rawStartedAt);
            if (parsedStartedAt != null && parsedStartedAt.isUtc) {
              parsedStartedAt = parsedStartedAt.toLocal();
            }
          }

          DateTime? parsedCompletedAt;
          if (row['completed_at'] != null) {
            try {
              parsedCompletedAt = DateTime.parse(row['completed_at'].toString()).toLocal();
            } catch (_) {
              parsedCompletedAt = null;
            }
          }

          DateTime? parsedCancelledAt;
          if (row['cancelled_at'] != null) {
            try {
              parsedCancelledAt = DateTime.parse(row['cancelled_at'].toString()).toLocal();
            } catch (_) {
              parsedCancelledAt = null;
            }
          }

          final rawStartPin = row['start_pin']?.toString() ?? '';

          return Meetup(
            id: row['id']?.toString() ?? '',
            clientId: row['client_id']?.toString() ?? '',
            clientName: row['client_name']?.toString() ?? 'Client',
            buddyId: row['buddy_id']?.toString() ?? '',
            buddyName: row['buddy_name']?.toString() ?? 'Buddy',
            activity: row['activity'] ?? 'Hangout',
            city: row['city'] ?? '',
            dateTime: parsedDateTime,
            durationHours: (row['duration_hours'] as num?)?.toInt() ?? 2,
            hourlyRate: (row['hourly_rate'] as num?)?.toDouble() ?? 0.0,
            totalAmount: (row['total_amount'] as num?)?.toDouble() ?? 0.0,
            meetingLocation: row['meeting_location'] ?? '',
            notes: row['notes'] ?? '',
            status: MeetupStatus.values.firstWhere(
              (e) => e.name == row['status'],
              orElse: () => MeetupStatus.pending,
            ),
            startPin: rawStartPin,
            startedAt: parsedStartedAt,
            endPin: row['end_pin']?.toString() ?? '',
            completedAt: parsedCompletedAt,
            cancelledAt: parsedCancelledAt,
            createdAt: row['created_at'] != null
                ? DateTime.tryParse(row['created_at'].toString())?.toLocal()
                : null,
            suggestedDateTime: row['suggested_date_time'] != null
                ? DateTime.tryParse(row['suggested_date_time'].toString())?.toLocal()
                : null,
            paymentStatus: row['payment_status']?.toString() ?? 'heldInEscrow',
            cancelledByUserId: row['cancelled_by_user_id']?.toString() ?? '',
            cancellationReason: row['cancellation_reason']?.toString() ?? '',
            penaltyAmount: (row['penalty_amount'] as num?)?.toDouble() ?? 0.0,
            penaltyRecovered: (row['penalty_recovered'] as num?)?.toDouble() ?? 0.0,
          );
        }).toList();

        // Replace local meetups with remote source of truth
        _meetups
          ..clear()
          ..addAll(remotemeetups);

        // Check for any pending meetups that reached within 2 hours of meetup time and auto-expire them
        await _checkAndExpirePendingmeetups();

        await _saveMeetups();
        notifyListeners();
    } catch (e) {
      debugPrint('Error loading remote meetups: $e');
    }
  }

  void _setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }

  /// Fetch user wishlist from Supabase and synchronize with local state
  Future<void> loadRemoteWishlist() async {
    if (_currentUser == null) return;
    try {
      final remoteWishlist = await SupabaseService.instance.fetchUserWishlist(_currentUser!.id);
      _wishlistBuddyIds
        ..clear()
        ..addAll(remoteWishlist);
      notifyListeners();
    } catch (e) {
      debugPrint('Error loading remote wishlist: $e');
    }
  }

  /// Toggle wishlist state for a companion
  Future<bool> toggleWishlist(String buddyId) async {
    final willBeWishlisted = !_wishlistBuddyIds.contains(buddyId);
    if (willBeWishlisted) {
      _wishlistBuddyIds.add(buddyId);
    } else {
      _wishlistBuddyIds.remove(buddyId);
    }
    await _saveWishlist();
    notifyListeners();

    // Persist to Supabase if logged in
    if (_currentUser != null) {
      if (willBeWishlisted) {
        await SupabaseService.instance.addToWishlist(_currentUser!.id, buddyId);
      } else {
        await SupabaseService.instance.removeFromWishlist(_currentUser!.id, buddyId);
      }
    }

    return willBeWishlisted;
  }

  Future<void> _saveWishlist() async {
    notifyListeners();
  }

  /// Subscribe to a plan
  Future<void> subscribeToPlan(String planId) async {
    if (_currentUser == null) return;
    _currentUser = _currentUser!.copyWith(activePlanId: planId);
    await _saveUserSession();
    // Persist active plan to Supabase database if profile exists
    await SupabaseService.instance.saveProfile(_currentUser!);
    notifyListeners();
  }

  /// Check whether current user can book a buddy
  bool get canBookBuddies => _currentUser != null && _currentUser!.hasActivePlan;

  /// Perform Google Sign-In identically to ABKM
  Future<UserProfile?> signInWithGoogleReal() async {
    _setLoading(true);
    try {
      final googleSignIn = GoogleSignIn(
        clientId: kIsWeb ? AppConfig.googleClientId : null,
        serverClientId: AppConfig.googleClientId,
        scopes: const ['email'],
      );
      final GoogleSignInAccount? googleUser = await googleSignIn.signIn();
      if (googleUser == null) {
        _setLoading(false);
        return null;
      }

      String displayName = googleUser.displayName ?? '';
      String email = googleUser.email;
      String photoUrl = googleUser.photoUrl ?? '';

      // If displayName is empty or People API is restricted, derive a clean default name from email
      if (displayName.isEmpty && email.isNotEmpty) {
        final prefix = email.split('@').first;
        final parts = prefix.split(RegExp(r'[._-]'));
        displayName = parts.map((p) => p.isNotEmpty ? '${p[0].toUpperCase()}${p.substring(1)}' : '').join(' ').trim();
        if (displayName.isEmpty) displayName = 'Google User';
      }

      // 1. Check if user already exists in Supabase
      final remoteProfile = await SupabaseService.instance.fetchProfile(googleUser.id, email: email);

      if (remoteProfile != null) {
        _currentUser = remoteProfile;
      } else {
        // New user: Keep their profile strictly in local memory and cache.
        // DO NOT write to Supabase yet.
        // Data is only written to Supabase when the user explicitly completes
        // and saves their profile (prevents orphaned/abandoned records in DB).
        _currentUser = UserProfile(
          id: googleUser.id,
          fullName: displayName,
          email: email,
          phoneNumber: '',
          state: '',
          city: '',
          bio: '',
          avatarUrl: photoUrl,
          isBuddy: false,
          hourlyRate: 0,
          rating: 0.0,
          totalReviews: 0,
          isVerified: false,
          categories: const [],
          activePlanId: 'starter',
        );
      }

      await _saveUserSession();
      // Ensure the latest buddies, meetups, and wishlist from Supabase are refreshed upon login
      await loadRemoteBuddies();
      await loadRemoteMeetups();
      await loadRemoteWishlist();
      loadMySubmittedReviews();
      _setLoading(false);
      notifyListeners();
      return _currentUser;
    } catch (e) {
      debugPrint('Error in signInWithGoogleReal: $e');

      // If People API is disabled on project, parse the error or provide immediate graceful fallback
      final errStr = e.toString();
      if (errStr.contains('People API') || errStr.contains('people.googleapis.com')) {
        debugPrint('People API disabled on Google Cloud Console. Enable it at: https://console.developers.google.com/apis/api/people.googleapis.com/overview?project=606517458068');
      }

      _setLoading(false);
      rethrow;
    }
  }

  /// Sign in with demo Google Account
  Future<UserProfile> signInWithDemoGoogle({
    String name = 'Aman Sharma',
    String email = 'aman.sharma@gmail.com',
    String photoUrl = 'https://images.unsplash.com/photo-1535713875002-d1d0cf377fde?w=400',
  }) async {
    _setLoading(true);
    await Future.delayed(const Duration(milliseconds: 500));

    _currentUser = UserProfile(
      id: 'usr_g_${DateTime.now().millisecondsSinceEpoch}',
      fullName: name,
      email: email,
      phoneNumber: '+91 98765 00112',
      city: 'Delhi NCR',
      bio: '',
      avatarUrl: photoUrl,
      isBuddy: false,
      isVerified: true,
    );

    await _saveUserSession();
    await loadRemoteWishlist();
      loadMySubmittedReviews();
    _setLoading(false);
    return _currentUser!;
  }

  /// Legacy sign in method maintained for backward compatibility
  Future<bool> signInWithGoogle({
    String? mockName,
    String? mockEmail,
    String? mockPhotoUrl,
  }) async {
    final user = await signInWithDemoGoogle(
      name: mockName ?? 'Sushi Developer',
      email: mockEmail ?? 'sushi.futurelab@gmail.com',
      photoUrl: mockPhotoUrl ?? 'https://images.unsplash.com/photo-1535713875002-d1d0cf377fde?w=400',
    );
    return user.id.isNotEmpty;
  }

  /// Update user profile (personal details, phone number, city, buddy status)
  Future<bool> updateProfile(UserProfile updated) async {
    _setLoading(true);
    await Future.delayed(const Duration(milliseconds: 400));
    _currentUser = updated;

    // If registered as buddy, update or insert in buddies list
    if (updated.isBuddy) {
      final index = _buddies.indexWhere((b) => b.id == updated.id);
      if (index >= 0) {
        _buddies[index] = updated;
      } else {
        _buddies.insert(0, updated);
      }
    } else {
      // If user toggled off buddy status, remove from public buddies list
      _buddies.removeWhere((b) => b.id == updated.id);
    }

    // Persist to Supabase
    await SupabaseService.instance.saveProfile(updated);
    await _saveUserSession();
    _setLoading(false);
    notifyListeners();
    return true;
  }

  /// Create a new meetup request
  Future<Meetup> createMeetup({
    required UserProfile buddy,
    required String activity,
    required String city,
    required DateTime dateTime,
    required int durationHours,
    required String meetingLocation,
    String notes = '',
  }) async {
    _setLoading(true);
    await Future.delayed(const Duration(milliseconds: 500));

    final total = buddy.hourlyRate * durationHours;
    // Generate a cryptographically secure 4-digit random start PIN (1000 - 9999)
    final randomPin = (1000 + Random.secure().nextInt(9000)).toString();

    final meetup = Meetup(
      id: 'bk_${DateTime.now().millisecondsSinceEpoch}',
      clientId: _currentUser?.id ?? 'guest_client',
      clientName: _currentUser?.fullName ?? 'Valued Client',
      buddyId: buddy.id,
      buddyName: buddy.fullName,
      activity: activity,
      city: city,
      dateTime: dateTime,
      durationHours: durationHours,
      hourlyRate: buddy.hourlyRate,
      totalAmount: total,
      meetingLocation: meetingLocation,
      notes: notes,
      status: MeetupStatus.pending,
      startPin: randomPin,
      paymentStatus: 'escrow_held',
    );

    // Escrow Deduction: Debit from client's wallet balance into escrow
    if (_currentUser != null) {
      final updatedWallet = (_currentUser!.walletBalance - total).clamp(0.0, double.infinity);
      final updatedEscrow = _currentUser!.escrowBalance + total;
      _currentUser = _currentUser!.copyWith(
        walletBalance: updatedWallet,
        escrowBalance: updatedEscrow,
      );
      await _saveUserSession();
      await SupabaseService.instance.updateProfileStats(
        _currentUser!.id,
        walletBalance: updatedWallet,
        escrowBalance: updatedEscrow,
      );
    }

    _meetups.insert(0, meetup);
    await _saveMeetups();

    // Persist to Supabase database if configured
    if (_currentUser != null) {
      await SupabaseService.instance.saveMeetup({
        'id': meetup.id,
        'client_id': meetup.clientId,
        'client_name': meetup.clientName,
        'buddy_id': meetup.buddyId,
        'buddy_name': meetup.buddyName,
        'activity': meetup.activity,
        'city': meetup.city,
        'date_time': meetup.dateTime.toUtc().toIso8601String(),
        'duration_hours': meetup.durationHours,
        'hourly_rate': meetup.hourlyRate,
        'total_amount': meetup.totalAmount,
        'meeting_location': meetup.meetingLocation,
        'notes': meetup.notes,
        'status': meetup.status.name,
        'start_pin': meetup.startPin,
        'payment_status': 'escrow_held',
      });
    }

    // Scenario 1: Notification sent to User2 (buddy) when User1 requests a meetup
    await NotificationService.instance.send(
      recipientId: buddy.id,
      senderId: meetup.clientId,
      senderName: meetup.clientName,
      meetupId: meetup.id,
      title: 'New Meetup Request Received! 📅',
      message: '${meetup.clientName} requested a meetup for ${meetup.activity} in ${meetup.city} (${meetup.durationHours} hrs).',
      type: 'meetup_request',
      currentUserId: _currentUser?.id,
    );

    _setLoading(false);
    return meetup;
  }



  /// Check all meetups in memory and auto-expire any pending request:
  /// - Normal meetup (> 2 hrs notice): Expires 2 hours prior to scheduled meetup.
  /// - Short-notice / last-minute meetup (<= 2 hrs notice): Companion gets 20 mins from meetup placement to confirm.
  Future<void> checkAndExpirePendingMeetups() => _checkAndExpirePendingmeetups();

  Future<void> _checkAndExpirePendingmeetups() async {
    final now = DateTime.now();
    final toExpire = _meetups.where((b) {
      if (b.status != MeetupStatus.pending) return false;
      // Auto-expires once the current time has passed its autoExpiryDeadline
      return now.isAfter(b.autoExpiryDeadline);
    }).toList();

    for (final b in toExpire) {
      final reason = b.isShortNoticeOrBoundaryMeetup
          ? 'Auto-expired: Companion did not confirm within the guaranteed 20-minute response window.'
          : 'Auto-expired: Companion did not confirm 2 hours prior to scheduled meetup.';

      await updateMeetupStatus(
        b.id,
        MeetupStatus.expired,
        cancellationReason: reason,
      );
    }
  }

  /// Companion proposes a new time for a pending meetup
  Future<void> rescheduleMeetup(String meetupId, DateTime newDateTime, {required String suggestedByUserId}) async {
    final idx = _meetups.indexWhere((b) => b.id == meetupId);
    if (idx >= 0) {
      final old = _meetups[idx];
      final updated = Meetup(
        id: old.id,
        clientId: old.clientId,
        clientName: old.clientName,
        buddyId: old.buddyId,
        buddyName: old.buddyName,
        activity: old.activity,
        city: old.city,
        dateTime: old.dateTime,
        suggestedDateTime: newDateTime,
        durationHours: old.durationHours,
        hourlyRate: old.hourlyRate,
        totalAmount: old.totalAmount,
        meetingLocation: old.meetingLocation,
        notes: old.notes,
        status: MeetupStatus.pending,
        startPin: old.startPin,
        endPin: old.endPin,
        startedAt: old.startedAt,
        completedAt: old.completedAt,
        paymentStatus: old.paymentStatus,
        createdAt: old.createdAt,
      );

      _meetups[idx] = updated;
      await _saveMeetups();
      notifyListeners();

      await SupabaseService.instance.updateMeetupSuggestedTime(meetupId, newDateTime);

      // Notify Client about proposed alternate time
      final formattedTime = '${newDateTime.day}/${newDateTime.month} at ${newDateTime.hour.toString().padLeft(2, '0')}:${newDateTime.minute.toString().padLeft(2, '0')}';
      await NotificationService.instance.send(
        recipientId: old.clientId,
        senderId: old.buddyId,
        senderName: old.buddyName,
        meetupId: old.id,
        title: 'Alternate Time Proposed 🕒',
        message: '${old.buddyName} suggested a new time for your meetup: $formattedTime. Please check your meetups.',
        type: 'meetup_rescheduled',
        currentUserId: suggestedByUserId,
      );
    }
  }

  /// Update meetup status (e.g. pending -> confirmed, inProgress, completed, cancelled, disputed)
  Future<void> updateMeetupStatus(
    String meetupId,
    MeetupStatus newStatus, {
    DateTime? startedAt,
    DateTime? completedAt,
    String? endPin,
    String? cancelledByUserId,
    String? cancellationReason,
  }) async {
    final idx = _meetups.indexWhere((b) => b.id == meetupId);
    if (idx >= 0) {
      final old = _meetups[idx];
      if (old.status == MeetupStatus.pending &&
          newStatus == MeetupStatus.confirmed &&
          old.autoExpiryDeadline.isBefore(DateTime.now())) {
        await _checkAndExpirePendingmeetups();
        return;
      }
      final isStatusTransition = old.status != newStatus;

      String newPaymentStatus = old.paymentStatus;
      double penaltyAmount = 0.0;
      double penaltyRecovered = 0.0;
      final cancellerId = cancelledByUserId ?? _currentUser?.id ?? '';
      final isCancelledByBuddy = cancellerId == old.buddyId;
      final hoursUntilMeetup = old.dateTime.difference(DateTime.now()).inHours;

      if (newStatus == MeetupStatus.completed) {
        newPaymentStatus = 'released_to_buddy';
      } else if (newStatus == MeetupStatus.expired) {
        newPaymentStatus = 'refunded_to_client';
      } else if (newStatus == MeetupStatus.cancelled) {
        newPaymentStatus = 'refunded_to_client';

        if (isCancelledByBuddy) {
          // Buddy cancelled a session
          if (old.status == MeetupStatus.confirmed) {
            if (hoursUntilMeetup < 2) {
              // Last-minute cancel by companion (< 2 hours)
              penaltyAmount = 150.0;
            } else {
              // Early cancel after confirmation (> 2 hours)
              penaltyAmount = 50.0;
            }
          }
        } else {
          // Client cancelled
          if (old.status == MeetupStatus.pending) {
            // Client cancels pending request before buddy responds: 100% full refund, 0 penalty
            penaltyAmount = 0.0;
          } else if (hoursUntilMeetup < 2) {
            // Client late cancellation (< 2 hours): 30% penalty
            penaltyAmount = ((old.totalAmount * 0.30) * 100).roundToDouble() / 100;
          } else {
            // Client early cancellation (> 2 hours): 5% admin/gateway fee
            penaltyAmount = ((old.totalAmount * 0.05) * 100).roundToDouble() / 100;
          }
        }
      } else if (newStatus == MeetupStatus.disputed) {
        newPaymentStatus = 'dispute_held';
      }

      // Handle Escrow Accounting Transitions:
      if (isStatusTransition) {
        // 0. If meetup Auto-Expired (Buddy took no action 2 hours prior to schedule): 100% full refund to Client
        if (newStatus == MeetupStatus.expired) {
          if (_currentUser != null && _currentUser!.id == old.clientId) {
            final newWallet = _currentUser!.walletBalance + old.totalAmount;
            final newEscrow = (_currentUser!.escrowBalance - old.totalAmount).clamp(0.0, double.infinity);
            _currentUser = _currentUser!.copyWith(
              walletBalance: newWallet,
              escrowBalance: newEscrow,
            );
            await _saveUserSession();
            await SupabaseService.instance.updateProfileStats(
              _currentUser!.id,
              walletBalance: newWallet,
              escrowBalance: newEscrow,
            );
          }
        }

        // 1. If meetup Cancelled
        if (newStatus == MeetupStatus.cancelled) {
          if (isCancelledByBuddy) {
            // Client gets 100% full refund + bonus compensation credit if cancelled last-minute (< 2 hours)
            final double clientCompensation = (old.status == MeetupStatus.confirmed && hoursUntilMeetup < 2) ? 50.0 : 0.0;
            final double totalRefundAndCredit = old.totalAmount + clientCompensation;

            if (_currentUser != null && _currentUser!.id == old.clientId) {
              final newWallet = _currentUser!.walletBalance + totalRefundAndCredit;
              final newEscrow = (_currentUser!.escrowBalance - old.totalAmount).clamp(0.0, double.infinity);
              _currentUser = _currentUser!.copyWith(
                walletBalance: newWallet,
                escrowBalance: newEscrow,
              );
              await _saveUserSession();
              await SupabaseService.instance.updateProfileStats(
                _currentUser!.id,
                walletBalance: newWallet,
                escrowBalance: newEscrow,
              );
            } else {
              // Client is remote: credit client's profile in Supabase
              final clientProfile = _buddies.firstWhere(
                (b) => b.id == old.clientId,
                orElse: () => UserProfile(id: old.clientId, fullName: old.clientName, email: '', phoneNumber: ''),
              );
              final newClientWallet = clientProfile.walletBalance + totalRefundAndCredit;
              final newClientEscrow = (clientProfile.escrowBalance - old.totalAmount).clamp(0.0, double.infinity);
              await SupabaseService.instance.updateProfileStats(
                old.clientId,
                walletBalance: newClientWallet,
                escrowBalance: newClientEscrow,
              );
            }

            // Deduct penalty directly from buddy's wallet if sufficient balance; otherwise add to penaltyDebt for next payout
            if (penaltyAmount > 0) {
              if (_currentUser != null && _currentUser!.id == old.buddyId) {
                if (_currentUser!.walletBalance >= penaltyAmount) {
                  final newWallet = _currentUser!.walletBalance - penaltyAmount;
                  _currentUser = _currentUser!.copyWith(walletBalance: newWallet);
                  await _saveUserSession();
                  await SupabaseService.instance.updateProfileStats(
                    _currentUser!.id,
                    walletBalance: newWallet,
                  );
                } else {
                  final newDebt = _currentUser!.penaltyDebt + penaltyAmount;
                  _currentUser = _currentUser!.copyWith(penaltyDebt: newDebt);
                  await _saveUserSession();
                  await SupabaseService.instance.updateProfileStats(
                    _currentUser!.id,
                    penaltyDebt: newDebt,
                  );
                }
              } else {
                // Update remote companion's wallet or penalty debt in Supabase
                final buddyProfile = _buddies.firstWhere(
                  (b) => b.id == old.buddyId,
                  orElse: () => UserProfile(id: old.buddyId, fullName: old.buddyName, email: '', phoneNumber: ''),
                );
                if (buddyProfile.walletBalance >= penaltyAmount) {
                  final newWallet = buddyProfile.walletBalance - penaltyAmount;
                  await SupabaseService.instance.updateProfileStats(
                    old.buddyId,
                    walletBalance: newWallet,
                  );
                } else {
                  final newDebt = buddyProfile.penaltyDebt + penaltyAmount;
                  await SupabaseService.instance.updateProfileStats(
                    old.buddyId,
                    penaltyDebt: newDebt,
                  );
                }
              }
            }
          } else {
            // Client cancelled: refund totalAmount minus client penalty
            final refundToClient = (old.totalAmount - penaltyAmount).clamp(0.0, double.infinity);
            if (_currentUser != null && _currentUser!.id == old.clientId) {
              final newWallet = _currentUser!.walletBalance + refundToClient;
              final newEscrow = (_currentUser!.escrowBalance - old.totalAmount).clamp(0.0, double.infinity);
              _currentUser = _currentUser!.copyWith(
                walletBalance: newWallet,
                escrowBalance: newEscrow,
              );
              await _saveUserSession();
              await SupabaseService.instance.updateProfileStats(
                _currentUser!.id,
                walletBalance: newWallet,
                escrowBalance: newEscrow,
              );
            }

            // Credit ₹50 Convenience Compensation to buddy's wallet on last-minute (< 2h) client cancellation
            if (old.status == MeetupStatus.confirmed && hoursUntilMeetup < 2) {
              if (_currentUser != null && _currentUser!.id == old.buddyId) {
                final newBuddyWallet = _currentUser!.walletBalance + 50.0;
                _currentUser = _currentUser!.copyWith(walletBalance: newBuddyWallet);
                await _saveUserSession();
                await SupabaseService.instance.updateProfileStats(
                  _currentUser!.id,
                  walletBalance: newBuddyWallet,
                );
              } else {
                final buddyProfile = _buddies.firstWhere(
                  (b) => b.id == old.buddyId,
                  orElse: () => UserProfile(id: old.buddyId, fullName: old.buddyName, email: '', phoneNumber: ''),
                );
                await SupabaseService.instance.updateProfileStats(
                  old.buddyId,
                  walletBalance: buddyProfile.walletBalance + 50.0,
                );
              }
            }
          }
        }

        // 2. If meetup Completed: Release Escrow to Buddy (minus 10% platform, 2% gateway, ₹2 UPI, AND any pending penalty debt)
        if (newStatus == MeetupStatus.completed) {
          final platformFee = ((old.totalAmount * 0.10) * 100).roundToDouble() / 100;
          final gatewayFee = ((old.totalAmount * 0.02) * 100).roundToDouble() / 100;
          const upiFee = 2.0;

          // Check if buddy has outstanding penalty debt from past cancellations
          double outstandingDebt = 0.0;
          if (_currentUser != null && _currentUser!.id == old.buddyId) {
            outstandingDebt = _currentUser!.penaltyDebt;
          } else {
            final buddyProfile = _buddies.firstWhere(
              (b) => b.id == old.buddyId,
              orElse: () => UserProfile(id: old.buddyId, fullName: old.buddyName, email: '', phoneNumber: ''),
            );
            outstandingDebt = buddyProfile.penaltyDebt;
          }

          final preliminaryNet = (old.totalAmount - platformFee - gatewayFee - upiFee).clamp(0.0, double.infinity);
          penaltyRecovered = outstandingDebt > preliminaryNet ? preliminaryNet : outstandingDebt;
          final netPayout = (preliminaryNet - penaltyRecovered).clamp(0.0, double.infinity);
          final remainingDebt = (outstandingDebt - penaltyRecovered).clamp(0.0, double.infinity);

          // Clear client escrow
          if (_currentUser != null && _currentUser!.id == old.clientId) {
            final newEscrow = (_currentUser!.escrowBalance - old.totalAmount).clamp(0.0, double.infinity);
            _currentUser = _currentUser!.copyWith(escrowBalance: newEscrow);
            await _saveUserSession();
            await SupabaseService.instance.updateProfileStats(
              _currentUser!.id,
              escrowBalance: newEscrow,
            );
          }

          // Credit Buddy wallet and clear recovered penalty debt
          if (_currentUser != null && _currentUser!.id == old.buddyId) {
            final newWallet = _currentUser!.walletBalance + netPayout;
            _currentUser = _currentUser!.copyWith(
              walletBalance: newWallet,
              penaltyDebt: remainingDebt,
            );
            await _saveUserSession();
            await SupabaseService.instance.updateProfileStats(
              _currentUser!.id,
              walletBalance: newWallet,
              penaltyDebt: remainingDebt,
            );
          } else {
            final buddyProfile = _buddies.firstWhere(
              (b) => b.id == old.buddyId,
              orElse: () => UserProfile(id: old.buddyId, fullName: old.buddyName, email: '', phoneNumber: ''),
            );
            final newBuddyWallet = buddyProfile.walletBalance + netPayout;
            await SupabaseService.instance.updateProfileStats(
              old.buddyId,
              walletBalance: newBuddyWallet,
              penaltyDebt: remainingDebt,
            );
          }
        }
      }

      final updated = Meetup(
        id: old.id,
        clientId: old.clientId,
        clientName: old.clientName,
        buddyId: old.buddyId,
        buddyName: old.buddyName,
        activity: old.activity,
        city: old.city,
        dateTime: old.dateTime,
        durationHours: old.durationHours,
        hourlyRate: old.hourlyRate,
        totalAmount: old.totalAmount,
        meetingLocation: old.meetingLocation,
        notes: old.notes,
        status: newStatus,
        startPin: old.startPin,
        startedAt: startedAt ?? old.startedAt,
        endPin: endPin ?? old.endPin,
        completedAt: completedAt ?? old.completedAt,
        cancelledAt: newStatus == MeetupStatus.cancelled ? (old.cancelledAt ?? DateTime.now()) : old.cancelledAt,
        paymentStatus: newPaymentStatus,
        cancelledByUserId: cancellerId,
        cancellationReason: cancellationReason ?? old.cancellationReason,
        penaltyAmount: penaltyAmount > 0 ? penaltyAmount : old.penaltyAmount,
        penaltyRecovered: penaltyRecovered > 0 ? penaltyRecovered : old.penaltyRecovered,
      );
      _meetups[idx] = updated;
      await _saveMeetups();

      await SupabaseService.instance.updateMeetupStatus(
        meetupId,
        newStatus.name,
        startedAt: startedAt ?? old.startedAt,
        completedAt: completedAt ?? old.completedAt,
        cancelledAt: updated.cancelledAt,
        endPin: endPin ?? old.endPin,
        paymentStatus: newPaymentStatus,
        cancelledByUserId: cancellerId,
        cancellationReason: cancellationReason ?? old.cancellationReason,
        penaltyAmount: penaltyAmount > 0 ? penaltyAmount : old.penaltyAmount,
        penaltyRecovered: penaltyRecovered > 0 ? penaltyRecovered : old.penaltyRecovered,
      );
      notifyListeners();

      // Dispatch Scenario Notifications ONLY when a genuine status transition occurs
      if (!isStatusTransition) {
        return;
      }

      final currentUid = _currentUser?.id;

      // Scenario: Auto-Expired notification
      if (newStatus == MeetupStatus.expired) {
        await NotificationService.instance.send(
          recipientId: old.clientId,
          senderId: old.buddyId,
          senderName: old.buddyName,
          meetupId: old.id,
          title: 'Meetup Request Expired ⌛',
          message: 'Your meetup request with ${old.buddyName} expired as it reached 2 hours prior to schedule without confirmation. 100% of your escrow (₹${old.totalAmount.toInt()}) has been refunded to your wallet.',
          type: 'meetup_expired',
          currentUserId: currentUid,
        );
        await NotificationService.instance.send(
          recipientId: old.buddyId,
          senderId: old.clientId,
          senderName: old.clientName,
          meetupId: old.id,
          title: 'Meetup Request Expired ⌛',
          message: 'The meetup request from ${old.clientName} expired automatically because it was not confirmed 2 hours prior to meetup time.',
          type: 'meetup_expired',
          currentUserId: currentUid,
        );
      }

      // Scenario 2: User1 receives notification when User2 accepts or declines
      if (newStatus == MeetupStatus.confirmed) {
        await NotificationService.instance.send(
          recipientId: old.clientId,
          senderId: old.buddyId,
          senderName: old.buddyName,
          meetupId: old.id,
          title: 'Meetup Confirmed! 🎉',
          message: '${old.buddyName} accepted your meetup request for ${old.activity} in ${old.city}.',
          type: 'meetup_accepted',
          currentUserId: currentUid,
        );
      }

      // Scenario 3: User1 & User2 notification when meetup is cancelled
      if (newStatus == MeetupStatus.cancelled) {
        final isCancelledByBuddy = (cancelledByUserId ?? currentUid) == old.buddyId;

        if (isCancelledByBuddy) {
          final hoursUntilMeetup = old.dateTime.difference(DateTime.now()).inHours;
          final isLastMinute = old.status == MeetupStatus.confirmed && hoursUntilMeetup < 2;

          // Buddy declined or cancelled
          // Notification to User1 (client): clearly mentions User2 cancelled and any compensation bonus
          await NotificationService.instance.send(
            recipientId: old.clientId,
            senderId: old.buddyId,
            senderName: old.buddyName,
            meetupId: old.id,
            title: isLastMinute ? 'Meetup Cancelled (₹50 Inconvenience Credit Added) 🎁' : 'Meetup Cancelled ❌',
            message: isLastMinute
                ? '${old.buddyName} cancelled your confirmed meetup with less than 2 hours remaining. 100% of your escrow has been refunded plus ₹50 inconvenience credit added to your wallet!'
                : '${old.buddyName} has cancelled the meetup with you. 100% of your escrow has been refunded to your wallet.',
            type: 'meetup_cancelled',
            currentUserId: currentUid,
          );
          // Notification to User2 (buddy): clearly confirms their own action
          await NotificationService.instance.send(
            recipientId: old.buddyId,
            senderId: old.clientId,
            senderName: old.clientName,
            meetupId: old.id,
            title: 'Meetup Cancelled ❌',
            message: 'You have cancelled the meetup with ${old.clientName}.',
            type: 'meetup_cancelled',
            currentUserId: currentUid,
          );
        } else {
          // Client cancelled
          // Notification to User2 (buddy): clearly mentions User1 cancelled
          await NotificationService.instance.send(
            recipientId: old.buddyId,
            senderId: old.clientId,
            senderName: old.clientName,
            meetupId: old.id,
            title: 'Meetup Cancelled ❌',
            message: '${old.clientName} has cancelled the meetup with you.',
            type: 'meetup_cancelled',
            currentUserId: currentUid,
          );
          // Notification to User1 (client): clearly confirms their own action
          await NotificationService.instance.send(
            recipientId: old.clientId,
            senderId: old.buddyId,
            senderName: old.buddyName,
            meetupId: old.id,
            title: 'Meetup Cancelled ❌',
            message: 'You have cancelled the meetup with ${old.buddyName}.',
            type: 'meetup_cancelled',
            currentUserId: currentUid,
          );
        }
      }

      // Scenario 4: Meeting Starts (In Progress)
      if (newStatus == MeetupStatus.inProgress) {
        // Notification to User1 (client)
        await NotificationService.instance.send(
          recipientId: old.clientId,
          senderId: old.buddyId,
          senderName: old.buddyName,
          meetupId: old.id,
          title: 'Meetup Started! ⏱️',
          message: 'Your meetup with ${old.buddyName} has officially begun.',
          type: 'meetup_started',
          currentUserId: currentUid,
        );
        // Notification to User2 (buddy)
        await NotificationService.instance.send(
          recipientId: old.buddyId,
          senderId: old.clientId,
          senderName: old.clientName,
          meetupId: old.id,
          title: 'Meetup Started! ⏱️',
          message: 'Your meetup with ${old.clientName} has officially begun. Enjoy!',
          type: 'meetup_started',
          currentUserId: currentUid,
        );
      }

      // Scenario 4: Meeting Ends (Completed)
      if (newStatus == MeetupStatus.completed) {
        // Notification to User1 (client)
        await NotificationService.instance.send(
          recipientId: old.clientId,
          senderId: old.buddyId,
          senderName: old.buddyName,
          meetupId: old.id,
          title: 'Meetup Concluded! ✨',
          message: 'Your meetup with ${old.buddyName} has ended. Don\'t forget to leave a review!',
          type: 'meetup_ended',
          currentUserId: currentUid,
        );
        // Notification to User2 (buddy)
        await NotificationService.instance.send(
          recipientId: old.buddyId,
          senderId: old.clientId,
          senderName: old.clientName,
          meetupId: old.id,
          title: 'Meetup Concluded! 💰',
          message: 'Meetup with ${old.clientName} successfully concluded. Your payout is scheduled for transfer.',
          type: 'meetup_ended',
          currentUserId: currentUid,
        );
      }

      // Scenario 5: Dispute happens
      if (newStatus == MeetupStatus.disputed) {
        // Notification to User1 (client)
        await NotificationService.instance.send(
          recipientId: old.clientId,
          senderId: old.buddyId,
          senderName: old.buddyName,
          meetupId: old.id,
          title: 'Meetup Flagged for Dispute ⚠️',
          message: 'You reported an early departure or dispute for the meetup with ${old.buddyName}. Payout has been paused.',
          type: 'dispute',
          currentUserId: currentUid,
        );
        // Notification to User2 (buddy)
        await NotificationService.instance.send(
          recipientId: old.buddyId,
          senderId: old.clientId,
          senderName: old.clientName,
          meetupId: old.id,
          title: 'Meetup Disputed ⚠️',
          message: '${old.clientName} flagged an issue/early departure regarding the meetup. Support will review.',
          type: 'dispute',
          currentUserId: currentUid,
        );
      }
    }
  }

  /// Verify 4-digit start PIN and begin in-progress meetup session.
  /// Dynamically generates the 4-digit End PIN only upon successful start.
  Future<bool> verifyAndStartMeetup(String meetupId, String enteredPin) async {
    if (isStartPinLocked(meetupId)) return false;
    // 1. First attempt to check local meetup
    var idx = _meetups.indexWhere((b) => b.id == meetupId);
    
    // 2. If startPin is empty or meetup not found, fetch latest directly from Supabase
    if (idx < 0 || _meetups[idx].startPin.isEmpty) {
      await loadRemoteMeetups();
      idx = _meetups.indexWhere((b) => b.id == meetupId);
    }

    if (idx < 0) return false;

    var meetup = _meetups[idx];
    final cleanEntered = enteredPin.trim();
    final cleanStartPin = meetup.startPin.trim();

    // Verify PIN match
    if (cleanStartPin.isNotEmpty && cleanStartPin != cleanEntered) {
      // Re-fetch once more in case client just generated/updated the meetup on another device
      await loadRemoteMeetups();
      final freshIdx = _meetups.indexWhere((b) => b.id == meetupId);
      if (freshIdx >= 0) {
        meetup = _meetups[freshIdx];
        final freshPin = meetup.startPin.trim();
        if (freshPin != cleanEntered) {
          final attempts = (_startPinAttempts[meetupId] ?? 0) + 1;
          _startPinAttempts[meetupId] = attempts;
          if (attempts >= 5) {
            _startPinLockoutUntil[meetupId] = DateTime.now().add(const Duration(minutes: 15));
          }
          return false;
        }
      } else {
        return false;
      }
    }

    _startPinAttempts.remove(meetupId);
    _startPinLockoutUntil.remove(meetupId);
    final now = DateTime.now();
    // Generate End PIN dynamically using secure random (1000 - 9999) now that session starts
    final dynamicEndPin = (1000 + Random.secure().nextInt(9000)).toString();

    await updateMeetupStatus(
      meetupId,
      MeetupStatus.inProgress,
      startedAt: now,
      endPin: dynamicEndPin,
    );
    return true;
  }

  /// Verify 4-digit End PIN provided by client to buddy when meetup finishes
  Future<bool> verifyAndEndMeetup(String meetupId, String enteredEndPin) async {
    if (isEndPinLocked(meetupId)) return false;
    final idx = _meetups.indexWhere((b) => b.id == meetupId);
    if (idx < 0) return false;

    final meetup = _meetups[idx];
    if (meetup.endPin.trim() != enteredEndPin.trim()) {
      final attempts = (_endPinAttempts[meetupId] ?? 0) + 1;
      _endPinAttempts[meetupId] = attempts;
      if (attempts >= 5) {
        _endPinLockoutUntil[meetupId] = DateTime.now().add(const Duration(minutes: 15));
      }
      return false;
    }

    _endPinAttempts.remove(meetupId);
    _endPinLockoutUntil.remove(meetupId);
    final now = DateTime.now();
    await updateMeetupStatus(
      meetupId,
      MeetupStatus.completed,
      completedAt: now,
    );
    return true;
  }

  /// Client reports companion left early or abandoned the session.
  /// Freezes payment, halts timer, and marks status as disputed.
  Future<void> disputeSession(String meetupId, {String? reason}) async {
    await updateMeetupStatus(
      meetupId,
      MeetupStatus.disputed,
      completedAt: DateTime.now(),
      cancelledByUserId: _currentUser?.id,
      cancellationReason: reason,
    );
  }

  /// Buddy requests auto-completion when scheduled duration has elapsed
  /// and client left early or didn't share the End PIN.
  Future<bool> autoCompleteSession(String meetupId) async {
    final idx = _meetups.indexWhere((b) => b.id == meetupId);
    if (idx < 0) return false;

    final meetup = _meetups[idx];
    final start = meetup.startedAt ?? meetup.dateTime;
    final totalDuration = Duration(hours: meetup.durationHours);
    final elapsed = DateTime.now().difference(start);

    // Verify duration has elapsed (or is within 1 minute of finishing)
    if (elapsed < totalDuration - const Duration(minutes: 1)) {
      return false;
    }

    final now = DateTime.now();
    await updateMeetupStatus(
      meetupId,
      MeetupStatus.completed,
      completedAt: now,
    );
    return true;
  }

  /// Wallet balance minus funds already committed to pending outgoing meetup requests
  double get availableWalletBalance {
    if (_currentUser == null) return 0.0;
    final pendingTotal = _meetups
        .where((m) =>
            m.clientId == _currentUser!.id &&
            m.status == MeetupStatus.pending)
        .fold<double>(0.0, (sum, m) => sum + m.totalAmount);
    return (_currentUser!.walletBalance - pendingTotal).clamp(0.0, double.infinity);
  }

  /// Check whether the current user has already submitted a review for this meetup
  bool hasReviewedMeetup(String meetupId) {
    if (_currentUser == null) return false;
    return _reviews.any((r) => r.meetupId == meetupId && r.reviewerId == _currentUser!.id);
  }

  /// Get all reviews for a specific user
  List<Review> getReviewsForUser(String userId) {
    return _reviews.where((r) => r.targetUserId == userId).toList();
  }

  /// Fetch reviews submitted by the current user from Supabase so hasReviewedMeetup is accurate
  Future<void> loadMySubmittedReviews() async {
    if (_currentUser == null) return;
    try {
      final remoteList = await SupabaseService.instance.fetchReviewsByReviewer(_currentUser!.id);
      for (final row in remoteList) {
        final r = Review.fromJson(row);
        final existingIdx = _reviews.indexWhere((item) => item.id == r.id);
        if (existingIdx >= 0) {
          _reviews[existingIdx] = r;
        } else {
          _reviews.insert(0, r);
        }
      }
      notifyListeners();
    } catch (e) {
      debugPrint('Error loading submitted reviews: $e');
    }
  }

  /// Fetch reviews from Supabase for a specific profile
  Future<List<Review>> loadReviewsForUser(String userId) async {
    try {
      final remoteList = await SupabaseService.instance.fetchReviewsForUser(userId);
      for (final row in remoteList) {
        final r = Review.fromJson(row);
        final existingIdx = _reviews.indexWhere((item) => item.id == r.id);
        if (existingIdx >= 0) {
          _reviews[existingIdx] = r;
        } else {
          _reviews.insert(0, r);
        }
      }
      notifyListeners();
      return getReviewsForUser(userId);
    } catch (e) {
      debugPrint('[BuddyRepository] Error loading reviews: $e');
      return getReviewsForUser(userId);
    }
  }

  /// Submit a star rating & written review for a completed hangout session
  Future<bool> submitReview({
    required String meetupId,
    required String targetUserId,
    required int rating,
    required String comment,
  }) async {
    if (_currentUser == null) return false;

    final review = Review(
      id: 'rev_${DateTime.now().millisecondsSinceEpoch}',
      meetupId: meetupId,
      reviewerId: _currentUser!.id,
      reviewerName: _currentUser!.fullName,
      reviewerAvatarUrl: _currentUser!.avatarUrl,
      targetUserId: targetUserId,
      rating: rating,
      comment: comment.trim(),
      createdAt: DateTime.now(),
    );

    _reviews.insert(0, review);

    // Compute updated average rating and total reviews for target user
    final targetReviews = getReviewsForUser(targetUserId);
    final totalCount = targetReviews.length;
    final avgRating = targetReviews.map((r) => r.rating).reduce((a, b) => a + b) / totalCount;

    // Update in-memory buddy list if present
    final bIdx = _buddies.indexWhere((b) => b.id == targetUserId);
    if (bIdx >= 0) {
      _buddies[bIdx] = _buddies[bIdx].copyWith(
        rating: avgRating,
        totalReviews: totalCount,
      );
    }

    notifyListeners();

    // Persist to Supabase
    await SupabaseService.instance.submitReview(review.toJson());
    await SupabaseService.instance.updateProfileStats(
      targetUserId,
      rating: avgRating,
      totalReviews: totalCount,
    );

    // Send in-app notification to the target user informing them of the new review
    await NotificationService.instance.send(
      recipientId: targetUserId,
      senderId: _currentUser!.id,
      senderName: _currentUser!.fullName,
      meetupId: meetupId,
      title: 'New Review Received! ⭐',
      message: '${_currentUser!.fullName} left you a $rating-star review: "${comment.trim()}"',
      type: 'review',
      currentUserId: _currentUser!.id,
    );

    return true;
  }

  /// Get actual completed meetup sessions count for a user (either as buddy or client)
  int getCompletedSessionsCount(String userId) {
    // 1. Calculate from local live meetups list
    final liveCount = _meetups.where((b) =>
        (b.buddyId == userId || b.clientId == userId) &&
        b.status == MeetupStatus.completed).length;

    // 2. Combine with buddy base completedmeetups if available
    final buddy = _buddies.where((b) => b.id == userId).firstOrNull;
    final baseCount = buddy?.completedMeetups ?? 0;

    return liveCount > baseCount ? liveCount : baseCount;
  }

  /// Get live average rating for a user based on all submitted reviews
  double getRatingForUser(String userId) {
    final userReviews = getReviewsForUser(userId);
    if (userReviews.isNotEmpty) {
      return userReviews.map((r) => r.rating).reduce((a, b) => a + b) / userReviews.length;
    }
    final buddy = _buddies.where((b) => b.id == userId).firstOrNull;
    return buddy?.rating ?? 0.0;
  }

  /// Get live review count for a user
  int getReviewCountForUser(String userId) {
    final userReviews = getReviewsForUser(userId);
    if (userReviews.isNotEmpty) {
      return userReviews.length;
    }
    final buddy = _buddies.where((b) => b.id == userId).firstOrNull;
    return buddy?.totalReviews ?? 0;
  }

  /// Filter buddies based on search query, city, category, max price
  /// Automatically filters out the current logged-in user so they don't see themselves as a buddy to hire
  List<UserProfile> searchBuddies({
    String query = '',
    String? state,
    String city = 'All India',
    String? category,
    Set<String>? categories,
    double? maxPrice,
    String? gender,
    int? minAge,
    int? maxAge,
  }) {
    final currentUserId = _currentUser?.id;
    return _buddies.where((b) {
      // Exclude self from the browse/featured buddies list
      if (currentUserId != null && b.id == currentUserId) return false;

      if (state != null && state.isNotEmpty && state != 'All States' && b.state != state) {
        return false;
      }
      if (city != 'All India' && city.isNotEmpty && b.city != city) return false;
      if (category != null && category.isNotEmpty && !b.categories.contains(category)) {
        return false;
      }
      if (categories != null && categories.isNotEmpty && !b.categories.any((c) => categories.contains(c))) {
        return false;
      }
      if (gender != null && gender.isNotEmpty && gender != 'All Genders') {
        if (b.gender.isNotEmpty && b.gender.toLowerCase() != gender.toLowerCase()) {
          return false;
        }
      }
      if (minAge != null || maxAge != null) {
        final age = b.ageInYearsAndMonths?['years'];
        if (age != null) {
          if (minAge != null && age < minAge) return false;
          if (maxAge != null && age > maxAge) return false;
        }
      }
      if (maxPrice != null && b.hourlyRate > maxPrice) return false;
      if (query.isNotEmpty) {
        final q = query.toLowerCase();
        final matchesName = b.fullName.toLowerCase().contains(q);
        final matchesBio = b.bio.toLowerCase().contains(q);
        final matchesCity = b.city.toLowerCase().contains(q);
        final matchesState = b.state.toLowerCase().contains(q);
        final matchesCat = b.categories.any((c) => c.toLowerCase().contains(q));
        if (!matchesName && !matchesBio && !matchesCat && !matchesCity && !matchesState) return false;
      }
      return true;
    }).toList();
  }

  /// Find buddy by ID from memory or remote
  Future<UserProfile?> getBuddyById(String buddyId) async {
    final memoryBuddy = _buddies.cast<UserProfile?>().firstWhere(
      (b) => b?.id == buddyId,
      orElse: () => null,
    );
    if (memoryBuddy != null) return memoryBuddy;

    // Fallback: check remote Supabase
    return await SupabaseService.instance.fetchProfile(buddyId);
  }

  Future<void> signOut() async {
    try {
      await _googleSignIn.signOut();
    } catch (e) {
      debugPrint('Error signing out of Google: $e');
    }
    _currentUser = null;
    _meetups.clear();
    _wishlistBuddyIds.clear();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('cached_user_profile');
    await prefs.remove('cached_wishlist');
    notifyListeners();
  }

  /// Permanently delete user account and wipe session & meetups
  Future<void> deleteAccount() async {
    try {
      await _googleSignIn.disconnect();
    } catch (e) {
      debugPrint('Error disconnecting Google account: $e');
    }

    if (_currentUser != null) {
      final deleteId = _currentUser!.id;
      _buddies.removeWhere((b) => b.id == deleteId);
      _meetups.removeWhere((b) => b.clientId == deleteId || b.buddyId == deleteId);
      // Delete from Supabase
      await SupabaseService.instance.deleteProfile(deleteId);
    }

    _currentUser = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('cached_user_profile');
    await prefs.remove('cached_meetups');
    _wishlistBuddyIds.clear();
    await prefs.remove('cached_wishlist');
    notifyListeners();
  }

  Future<void> _saveUserSession() async {
    if (_currentUser == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('cached_user_profile', jsonEncode(_currentUser!.toJson()));
    notifyListeners();
  }

  Future<void> _saveMeetups() async {
    notifyListeners();
  }
}
