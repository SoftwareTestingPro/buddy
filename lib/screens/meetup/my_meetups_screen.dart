import 'dart:async';
import 'package:flutter/material.dart';
import '../../models/meetup.dart';
import '../../models/user_profile.dart';
import '../../services/buddy_repository.dart';
import '../../services/notification_service.dart';
import '../../services/supabase_service.dart';
import '../../theme/app_theme.dart';
import '../auth/google_auth_dialog.dart';
import '../explore/buddy_detail_screen.dart';
import '../../widgets/meetup_chat_sheet.dart';
import '../../widgets/meetup_session_timer_card.dart';
import '../../widgets/review_submission_dialog.dart';

class MyMeetupsScreen extends StatefulWidget {
  final bool showAppBar;

  const MyMeetupsScreen({super.key, this.showAppBar = false});

  @override
  State<MyMeetupsScreen> createState() => _MyMeetupsScreenState();
}

class _MyMeetupsScreenState extends State<MyMeetupsScreen> {
  String? _expandedBucket;
  bool _initializedDefaultBucket = false;
  Timer? _syncTimer;
  bool _isSyncing = false;
  Map<String, int> _unreadChatCounts = {};

  bool get showAppBar => widget.showAppBar;

  @override
  void initState() {
    super.initState();
    _refreshSync();
    _syncTimer = Timer.periodic(const Duration(seconds: 1), (_) => _refreshSync());
  }

  Future<void> _refreshSync() async {
    if (!mounted || _isSyncing) return;
    _isSyncing = true;
    try {
      await BuddyRepository.instance.loadRemoteMeetups();
      final uid = BuddyRepository.instance.currentUser?.id;
      if (uid != null) {
        final counts = await SupabaseService.instance.fetchUnreadChatCounts(uid);
        if (mounted) {
          setState(() => _unreadChatCounts = counts);
        }
      }
    } finally {
      _isSyncing = false;
    }
  }

  @override
  void dispose() {
    _syncTimer?.cancel();
    super.dispose();
  }

  static String _formatMeetupDateTime(DateTime dt, int durationHours) {
    // Explicitly convert UTC or server timestamps to Indian Standard Time (IST, UTC+5:30)
    final istDt = dt.isUtc ? dt.add(const Duration(hours: 5, minutes: 30)) : dt.toLocal();
    final hour12 = istDt.hour == 0 ? 12 : (istDt.hour > 12 ? istDt.hour - 12 : istDt.hour);
    final period = istDt.hour >= 12 ? 'PM' : 'AM';
    final minuteStr = istDt.minute.toString().padLeft(2, '0');
    final dayStr = istDt.day.toString().padLeft(2, '0');
    final monthStr = istDt.month.toString().padLeft(2, '0');
    return '$dayStr/$monthStr/${istDt.year} at $hour12:$minuteStr $period IST ($durationHours hrs)';
  }

  static Future<void> _openBuddyProfile(BuildContext context, Meetup meetup) async {
    final repo = BuddyRepository.instance;
    final buddy = await repo.getBuddyById(meetup.buddyId);
    if (!context.mounted) return;

    if (buddy != null) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => BuddyDetailScreen(buddy: buddy),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('User no longer exists.'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  static Future<void> _openClientProfile(BuildContext context, Meetup meetup) async {
    final repo = BuddyRepository.instance;
    final client = await repo.getBuddyById(meetup.clientId);
    if (!context.mounted) return;

    if (client != null) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => BuddyDetailScreen(buddy: client),
        ),
      );
    } else {
      // If full record not in cache, construct profile from meetup info
      final fallbackClient = UserProfile(
        id: meetup.clientId,
        fullName: meetup.clientName,
        email: '',
        phoneNumber: '',
        city: meetup.city,
        bio: 'Companion seeker based in ${meetup.city}.',
      );
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => BuddyDetailScreen(buddy: fallbackClient),
        ),
      );
    }
  }

  static Future<void> _showStartPinVerificationDialog(BuildContext context, Meetup meetup) async {
    final pinController = TextEditingController();
    String? errorMessage;
    bool isSubmitting = false;

    await showDialog(
      context: context,
      barrierDismissible: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              title: const Row(
                children: [
                  Icon(Icons.pin_rounded, color: AppTheme.primary, size: 24),
                  SizedBox(width: 8),
                  Text('Start Meetup', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Ask ${meetup.clientName} for their 4-digit start PIN to confirm you both met in person at the venue.',
                    style: const TextStyle(fontSize: 13, color: AppTheme.textSecondary, height: 1.4),
                  ),
                  const SizedBox(height: 18),
                  TextField(
                    controller: pinController,
                    keyboardType: TextInputType.number,
                    maxLength: 4,
                    textAlign: TextAlign.center,
                    autofocus: true,
                    enabled: !isSubmitting,
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 10,
                      color: AppTheme.primary,
                    ),
                    decoration: InputDecoration(
                      hintText: '••••',
                      counterText: '',
                      errorText: errorMessage,
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      contentPadding: const EdgeInsets.symmetric(vertical: 14),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: AppTheme.primary, width: 2),
                      ),
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: isSubmitting ? null : () => Navigator.of(ctx).pop(),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: isSubmitting
                      ? null
                      : () async {
                          final entered = pinController.text.trim();
                          if (entered.length < 4) {
                            setState(() => errorMessage = 'Please enter all 4 digits');
                            return;
                          }

                          setState(() {
                            isSubmitting = true;
                            errorMessage = null;
                          });

                          final nav = Navigator.of(ctx);
                          final success = await BuddyRepository.instance.verifyAndStartMeetup(meetup.id, entered);

                          if (success) {
                            nav.pop();
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Meetup verified! Timer started for ${meetup.durationHours} hours.'),
                                  backgroundColor: AppTheme.success,
                                ),
                              );
                            }
                          } else if (ctx.mounted) {
                            final locked = BuddyRepository.instance.isStartPinLocked(meetup.id);
                            final rem = BuddyRepository.instance.startPinRemainingAttempts(meetup.id);
                            setState(() {
                              isSubmitting = false;
                              errorMessage = locked
                                  ? 'Too many failed attempts. Locked for 15 minutes.'
                                  : 'Incorrect PIN. $rem ${rem == 1 ? "attempt" : "attempts"} remaining.';
                            });
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: isSubmitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Text('Verify & Start'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  static Future<void> _showSuggestNewTimeDialog(BuildContext context, Meetup meetup) async {
    DateTime suggestedDate = meetup.dateTime;
    TimeOfDay suggestedTime = TimeOfDay.fromDateTime(meetup.dateTime.add(const Duration(hours: 2)));

    await showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              title: const Row(
                children: [
                  Icon(Icons.edit_calendar_rounded, color: Color(0xFFD97706), size: 22),
                  SizedBox(width: 8),
                  Text('Suggest New Time', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Busy or unavailable at the requested time? Propose an alternate slot to ${meetup.clientName}:',
                    style: const TextStyle(fontSize: 12.5, color: Color(0xFF475569)),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final now = DateTime.now();
                            final picked = await showDatePicker(
                              context: ctx,
                              initialDate: suggestedDate,
                              firstDate: now,
                              lastDate: now.add(const Duration(days: 30)),
                            );
                            if (picked != null) {
                              setState(() => suggestedDate = picked);
                            }
                          },
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                          ),
                          icon: const Icon(Icons.calendar_today_rounded, size: 14),
                          label: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              '${suggestedDate.day}/${suggestedDate.month}/${suggestedDate.year}',
                              maxLines: 1,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final picked = await showTimePicker(
                              context: ctx,
                              initialTime: suggestedTime,
                            );
                            if (picked != null) {
                              setState(() => suggestedTime = picked);
                            }
                          },
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                          ),
                          icon: const Icon(Icons.schedule_rounded, size: 15),
                          label: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(suggestedTime.format(ctx), maxLines: 1),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              actions: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: () async {
                        Navigator.of(ctx).pop();
                        final newDateTime = DateTime(
                          suggestedDate.year,
                          suggestedDate.month,
                          suggestedDate.day,
                          suggestedTime.hour,
                          suggestedTime.minute,
                        );

                        // Update meetup date & send notification to client
                        await BuddyRepository.instance.rescheduleMeetup(
                          meetup.id,
                          newDateTime,
                          suggestedByUserId: BuddyRepository.instance.currentUser?.id ?? '',
                        );

                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Alternate time proposed to ${meetup.clientName}!'),
                              backgroundColor: AppTheme.success,
                            ),
                          );
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFD97706),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: const Text('Send New Time'),
                    ),
                  ],
                ),
              ],
            );
          },
        );
      },
    );
  }

  static Future<void> _confirmCancelMeetup(BuildContext context, Meetup meetup) async {
    final currentUid = BuddyRepository.instance.currentUser?.id;
    final isBuddy = currentUid == meetup.buddyId;
    final hoursUntil = meetup.dateTime.difference(DateTime.now()).inHours;

    String currentChargesSummary = '';
    String policyRules = '';

    if (isBuddy) {
      // User 2 (Companion) Cancellation
      if (meetup.status == MeetupStatus.pending) {
        currentChargesSummary = 'Current Penalty: ₹0 (Request not confirmed yet)';
        policyRules =
            '• Pending Requests: Free to decline or cancel with 0 penalty.\n'
            '• Confirmed (> 2 hours prior): ₹50 penalty debt applied to next payout.\n'
            '• Confirmed (< 2 hours / last minute): ₹150 penalty debt applied to next payout.';
      } else if (hoursUntil < 2) {
        currentChargesSummary = '⚠️ Penalty to be charged: ₹150 (Last-minute cancellation)';
        policyRules =
            '• You are cancelling less than 2 hours before the meetup.\n'
            '• A ₹150 penalty will be recorded and automatically deducted from your next meetup payout.\n'
            '• Late cancellations negatively impact client meetup plans and partner rating.';
      } else {
        currentChargesSummary = '⚠️ Penalty to be charged: ₹50 (Early cancellation of confirmed meetup)';
        policyRules =
            '• You are cancelling more than 2 hours prior.\n'
            '• A ₹50 penalty will be recorded and deducted from your next meetup payout.\n'
            '• The slot will be released and marked as cancelled.';
      }
    } else {
      // User 1 (Client) Cancellation
      if (meetup.status == MeetupStatus.pending) {
        currentChargesSummary = 'Current Deduction: ₹0 (100% Full Refund of ₹${meetup.totalAmount.toStringAsFixed(2)})';
        policyRules =
            '• Pending Requests: 100% full refund credited immediately.\n'
            '• Confirmed (> 2 hours prior): 95% refund (5% gateway/admin fee).\n'
            '• Confirmed (< 2 hours prior): 70% refund (30% late cancellation fee).';
      } else if (hoursUntil < 2) {
        final penalty = (meetup.totalAmount * 0.30).roundToDouble();
        final refund = (meetup.totalAmount - penalty).clamp(0.0, double.infinity);
        currentChargesSummary = '⚠️ Late Fee (30%): -₹${penalty.toStringAsFixed(2)} • Refund to Wallet: ₹${refund.toStringAsFixed(2)}';
        policyRules =
            '• Cancelling within 2 hours of the scheduled meetup.\n'
            '• 30% late fee applies to compensate your companion for holding their schedule.\n'
            '• 70% (₹${refund.toStringAsFixed(2)}) will be refunded to your wallet immediately.';
      } else {
        final fee = (meetup.totalAmount * 0.05).roundToDouble();
        final refund = (meetup.totalAmount - fee).clamp(0.0, double.infinity);
        currentChargesSummary = 'Processing Fee (5%): -₹${fee.toStringAsFixed(2)} • Refund to Wallet: ₹${refund.toStringAsFixed(2)}';
        policyRules =
            '• Cancelling more than 2 hours prior.\n'
            '• Standard 5% payment gateway processing fee applies.\n'
            '• 95% (₹${refund.toStringAsFixed(2)}) will be refunded to your wallet immediately.';
      }
    }

    final messenger = ScaffoldMessenger.of(context);
    final reasonController = TextEditingController();
    String? reasonError;

    final cancellationReason = await showDialog<String?>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: Colors.red.shade700, size: 24),
              const SizedBox(width: 8),
              const Text('Cancel Meetup?', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Meetup on ${meetup.dateTime.day}/${meetup.dateTime.month}/${meetup.dateTime.year} with ${isBuddy ? meetup.clientName : meetup.buddyName}:',
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: Color(0xFF1E293B)),
                ),
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.red.shade50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.red.shade200),
                  ),
                  child: Text(
                    currentChargesSummary,
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5, color: Colors.red.shade900),
                  ),
                ),
                const SizedBox(height: 12),
                const Text('Cancellation Reason *', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: Color(0xFF1E293B))),
                const SizedBox(height: 6),
                TextField(
                  controller: reasonController,
                  maxLines: 2,
                  textCapitalization: TextCapitalization.sentences,
                  onChanged: (_) {
                    if (reasonError != null) {
                      setDialogState(() => reasonError = null);
                    }
                  },
                  decoration: InputDecoration(
                    hintText: 'Please enter why you are cancelling...',
                    hintStyle: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                    errorText: reasonError,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                const SizedBox(height: 12),
                const Text('Cancellation Rules & Policy:', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: Color(0xFF475569))),
                const SizedBox(height: 4),
                Text(
                  policyRules,
                  style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B), height: 1.4),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(null),
              child: const Text('Keep meetup', style: TextStyle(fontWeight: FontWeight.w600)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red.shade700,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: () {
                final text = reasonController.text.trim();
                if (text.isEmpty) {
                  setDialogState(() => reasonError = 'Cancellation reason is required');
                  return;
                }
                Navigator.of(ctx).pop(text);
              },
              child: const Text('Confirm Cancellation', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );

    if (cancellationReason != null && cancellationReason.isNotEmpty) {
      await BuddyRepository.instance.updateMeetupStatus(
        meetup.id,
        MeetupStatus.cancelled,
        cancelledByUserId: currentUid,
        cancellationReason: cancellationReason,
      );
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Meetup request has been cancelled.'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = BuddyRepository.instance;
    final canPop = Navigator.of(context).canPop();
    final shouldShowAppBar = showAppBar || canPop;

    Widget content = ListenableBuilder(
      listenable: repo,
      builder: (context, child) {
        if (!repo.isAuthenticated) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.lock_outline_rounded, size: 54, color: AppTheme.textMuted),
                  const SizedBox(height: 16),
                  const Text(
                    'Sign In to View Your Meetups',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Access your scheduled meetups, public meeting points, and buddy contact details.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: AppTheme.textSecondary),
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton(
                    onPressed: () {
                      showDialog(
                        context: context,
                        builder: (context) => const GoogleAuthDialog(),
                      );
                    },
                    child: const Text('Sign In with Google'),
                  ),
                ],
              ),
            ),
          );
        }

        final meetups = List<Meetup>.from(repo.meetups)
          ..sort((a, b) => b.dateTime.compareTo(a.dateTime));

        if (meetups.isEmpty) {
          return RefreshIndicator(
            onRefresh: () => repo.loadRemoteMeetups(),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                SizedBox(height: MediaQuery.of(context).size.height * 0.25),
                const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.calendar_today_outlined, size: 54, color: AppTheme.textMuted),
                        SizedBox(height: 16),
                        Text('No Meetups Yet', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                        SizedBox(height: 8),
                        Text(
                          'Explore buddies and request your first meetup!',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 13, color: AppTheme.textSecondary),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        }

        final now = DateTime.now();
        final todayStart = DateTime(now.year, now.month, now.day);
        final tomorrowStart = todayStart.add(const Duration(days: 1));
        final yesterdayStart = todayStart.subtract(const Duration(days: 1));
        // Week starts on Monday (weekday == 1)
        final thisWeekStart = todayStart.subtract(Duration(days: now.weekday - 1));
        final nextWeekStart = thisWeekStart.add(const Duration(days: 7));
        final nextWeekEnd = nextWeekStart.add(const Duration(days: 7));
        final lastWeekStart = thisWeekStart.subtract(const Duration(days: 7));

        String getBucket(DateTime dt) {
          final istDt = dt.isUtc ? dt.add(const Duration(hours: 5, minutes: 30)) : dt.toLocal();
          final d = DateTime(istDt.year, istDt.month, istDt.day);
          if (d == todayStart) return 'Today';
          if (d == tomorrowStart) return 'Tomorrow';
          if (d == yesterdayStart) return 'Yesterday';
          if (d.isAfter(tomorrowStart) && d.isBefore(nextWeekStart)) return 'This Week';
          if (!d.isBefore(nextWeekStart) && d.isBefore(nextWeekEnd)) return 'Next Week';
          if (d.isAfter(todayStart) && d.year == now.year && d.month == now.month) return 'This Month';
          final isNextMonth = (d.year == now.year && d.month == now.month + 1) ||
              (now.month == 12 && d.year == now.year + 1 && d.month == 1);
          if (isNextMonth) return 'Next Month';
          if (d.isAfter(todayStart)) return 'Future Meetups';
          if (!d.isBefore(lastWeekStart) && d.isBefore(thisWeekStart)) return 'Last Week';
          if (!d.isBefore(thisWeekStart) && d.isBefore(yesterdayStart)) return 'Earlier This Week';
          if (d.year == now.year && d.month == now.month && d.isBefore(lastWeekStart)) return 'Earlier This Month';
          final isLastMonth = (d.year == now.year && d.month == now.month - 1) ||
              (now.month == 1 && d.year == now.year - 1 && d.month == 12);
          if (isLastMonth) return 'Last Month';
          return 'Past Meetups';
        }

        const bucketOrder = [
          'Future Meetups',
          'Next Month',
          'This Month',
          'Next Week',
          'This Week',
          'Tomorrow',
          'Today',
          'Yesterday',
          'Earlier This Week',
          'Last Week',
          'Earlier This Month',
          'Last Month',
          'Past Meetups',
        ];

        final Map<String, List<Meetup>> grouped = {};
        for (final m in meetups) {
          final bucket = getBucket(m.dateTime);
          grouped.putIfAbsent(bucket, () => []).add(m);
        }

        final activeBuckets = bucketOrder.where((b) => grouped.containsKey(b)).toList();

        if (!_initializedDefaultBucket && activeBuckets.isNotEmpty) {
          _initializedDefaultBucket = true;
          const preferredOrder = [
            'Today',
            'Tomorrow',
            'This Week',
            'Next Week',
            'Next Month',
            'Next Year',
          ];
          for (final b in preferredOrder) {
            if (activeBuckets.contains(b)) {
              _expandedBucket = b;
              break;
            }
          }
        }

        return RefreshIndicator(
          onRefresh: () => repo.loadRemoteMeetups(),
          child: ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.symmetric(
              horizontal: MediaQuery.sizeOf(context).width < 600 ? 8 : 20,
              vertical: 12,
            ),
            itemCount: activeBuckets.length,
            itemBuilder: (context, bucketIdx) {
              final bucketName = activeBuckets[bucketIdx];
              final bucketMeetups = grouped[bucketName]!;
              final isExpanded = _expandedBucket == bucketName;

              return Container(
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AppTheme.cardBorderSubtle, width: 1.2),
                ),
                child: Theme(
                  data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                  child: ExpansionTile(
                    key: ValueKey('meetup_bucket_${bucketName}_$isExpanded'),
                    initiallyExpanded: isExpanded,
                    onExpansionChanged: (expanded) {
                      setState(() {
                        _expandedBucket = expanded ? bucketName : null;
                      });
                    },
                    tilePadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                    childrenPadding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
                    title: Row(
                      children: [
                        Text(
                          bucketName,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: isExpanded
                                ? AppTheme.primary.withValues(alpha: 0.12)
                                : const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '${bucketMeetups.length}',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: isExpanded ? AppTheme.primary : const Color(0xFF64748B),
                            ),
                          ),
                        ),
                      ],
                    ),
                    children: bucketMeetups.map((b) {
                      return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppTheme.cardBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        b.activity,
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: b.status == MeetupStatus.completed
                              ? const Color(0xFFDCFCE7) // Rich clear green background
                              : (b.status == MeetupStatus.confirmed
                                  ? const Color(0xFFE0F2FE) // Clear soft blue for confirmed
                                  : (b.status == MeetupStatus.inProgress
                                      ? const Color(0xFF6366F1).withOpacity(0.12)
                                      : (b.status == MeetupStatus.disputed
                                          ? Colors.orange.withOpacity(0.15)
                                          : (b.status == MeetupStatus.pending
                                              ? AppTheme.warning.withOpacity(0.12)
                                              : Colors.red.withOpacity(0.12))))),
                          borderRadius: BorderRadius.circular(12),
                          border: b.status == MeetupStatus.completed
                              ? Border.all(color: const Color(0xFF86EFAC), width: 1)
                              : null,
                        ),
                        child: Text(
                          b.status == MeetupStatus.inProgress
                              ? 'IN PROGRESS'
                              : (b.status == MeetupStatus.disputed ? 'DISPUTED' : b.status.name.toUpperCase()),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: b.status == MeetupStatus.completed
                                ? const Color(0xFF15803D) // Dark green text on green background
                                : (b.status == MeetupStatus.confirmed
                                    ? const Color(0xFF0369A1)
                                    : (b.status == MeetupStatus.inProgress
                                        ? const Color(0xFF4F46E5)
                                        : (b.status == MeetupStatus.disputed
                                            ? Colors.orange.shade900
                                            : (b.status == MeetupStatus.pending
                                                ? AppTheme.warning
                                                : Colors.red.shade700)))),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Icon(Icons.person_pin_circle_outlined, size: 16, color: AppTheme.primary),
                      const SizedBox(width: 4),
                      if (repo.currentUser != null && repo.currentUser!.id == b.buddyId) ...[
                        const Text('Client: ', style: TextStyle(fontSize: 13, color: AppTheme.textSecondary, fontWeight: FontWeight.w600)),
                        InkWell(
                          onTap: () => _openClientProfile(context, b),
                          borderRadius: BorderRadius.circular(4),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 1),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  b.clientName,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.primary,
                                    decoration: TextDecoration.underline,
                                    decorationColor: AppTheme.primary,
                                  ),
                                ),
                                const SizedBox(width: 3),
                                const Icon(Icons.open_in_new_rounded, size: 13, color: AppTheme.primary),
                              ],
                            ),
                          ),
                        ),
                        Text(' in ${b.city}', style: const TextStyle(fontSize: 13, color: AppTheme.textSecondary, fontWeight: FontWeight.w600)),
                      ] else ...[
                        const Text('With ', style: TextStyle(fontSize: 13, color: AppTheme.textSecondary)),
                        InkWell(
                          onTap: () => _openBuddyProfile(context, b),
                          borderRadius: BorderRadius.circular(4),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 1),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  b.buddyName,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.primary,
                                    decoration: TextDecoration.underline,
                                    decorationColor: AppTheme.primary,
                                  ),
                                ),
                                const SizedBox(width: 3),
                                const Icon(Icons.open_in_new_rounded, size: 13, color: AppTheme.primary),
                              ],
                            ),
                          ),
                        ),
                        Text(' in ${b.city}', style: const TextStyle(fontSize: 13, color: AppTheme.textSecondary)),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(Icons.access_time_rounded, size: 15, color: AppTheme.textMuted),
                      const SizedBox(width: 5),
                      Text(
                        _formatMeetupDateTime(b.dateTime, b.durationHours),
                        style: const TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(Icons.place_outlined, size: 15, color: AppTheme.textMuted),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          'Meeting Point: ${b.meetingLocation}',
                          style: const TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  if (b.notes.trim().isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(top: 2),
                          child: Icon(Icons.chat_bubble_outline_rounded, size: 14, color: AppTheme.textMuted),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: AppTheme.cardBorderSubtle),
                            ),
                            child: Text(
                              'Additional Note: "${b.notes.trim()}"',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppTheme.textSecondary,
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const Divider(height: 20, color: AppTheme.cardBorder),

                  // 1. Live Countdown Timer if session is currently In Progress
                  if (b.status == MeetupStatus.inProgress)
                    MeetupSessionTimerCard(meetup: b),

                  // Prominent Cancellation Notice identifying who cancelled to avoid misunderstanding
                  if (b.status == MeetupStatus.cancelled) ...[
                    Builder(
                      builder: (context) {
                        final currentUid = repo.currentUser?.id;
                        final wasCancelledByBuddy = b.cancelledByUserId.isNotEmpty
                            ? (b.cancelledByUserId == b.buddyId)
                            : false;
                        final wasCancelledByClient = b.cancelledByUserId.isNotEmpty
                            ? (b.cancelledByUserId == b.clientId)
                            : false;

                        String otherPartyName;
                        if (wasCancelledByBuddy) {
                          otherPartyName = b.buddyName;
                        } else if (wasCancelledByClient) {
                          otherPartyName = b.clientName;
                        } else {
                          // Fallback to the other participant's name relative to the current user
                          otherPartyName = (currentUid == b.clientId) ? b.buddyName : b.clientName;
                        }

                        final bool isCurrentUserCanceller = currentUid != null && currentUid == b.cancelledByUserId;

                        return Container(
                          padding: const EdgeInsets.all(12),
                          margin: const EdgeInsets.only(bottom: 12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEF2F2),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: const Color(0xFFFECACA), width: 1.2),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFEE2E2),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Icon(Icons.cancel_outlined, size: 18, color: Color(0xFFDC2626)),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            () {
                                              final who = isCurrentUserCanceller
                                                  ? 'Cancelled by You'
                                                  : 'Cancelled by $otherPartyName';
                                              if (b.cancelledAt == null) return who;
                                              final istDt = b.cancelledAt!.isUtc
                                                  ? b.cancelledAt!.add(const Duration(hours: 5, minutes: 30))
                                                  : b.cancelledAt!.toLocal();
                                              final hour12 = istDt.hour == 0 ? 12 : (istDt.hour > 12 ? istDt.hour - 12 : istDt.hour);
                                              final period = istDt.hour >= 12 ? 'PM' : 'AM';
                                              final minStr = istDt.minute.toString().padLeft(2, '0');
                                              final dayStr = istDt.day.toString().padLeft(2, '0');
                                              final monStr = istDt.month.toString().padLeft(2, '0');
                                              return '$who at $dayStr/$monStr/${istDt.year}, $hour12:$minStr $period IST';
                                            }(),
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w800,
                                              fontSize: 13,
                                              color: Color(0xFF991B1B),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    if (b.cancellationReason.trim().isNotEmpty) ...[
                                      const SizedBox(height: 2),
                                      Text(
                                        'Reason: ${b.cancellationReason.trim()}',
                                        style: const TextStyle(fontSize: 11.5, color: Color(0xFFB91C1C), fontWeight: FontWeight.w500),
                                      ),
                                    ],
                                    if (!isCurrentUserCanceller &&
                                        b.dateTime.difference(b.cancelledAt ?? DateTime.now()).inHours < 2) ...[
                                      const SizedBox(height: 4),
                                      Text(
                                        'Inconvenience Compensation: + ₹50 (last-minute cancellation by $otherPartyName)',
                                        style: const TextStyle(fontSize: 11.5, color: Color(0xFF15803D), fontWeight: FontWeight.w800),
                                      ),
                                    ],
                                    if (b.penaltyAmount > 0) ...[
                                      const SizedBox(height: 4),
                                      Text(
                                        () {
                                          final hoursBefore = b.dateTime.difference(b.cancelledAt ?? DateTime.now()).inHours;
                                          final isLessThan2h = hoursBefore < 2;
                                          if (wasCancelledByBuddy) {
                                            if (isCurrentUserCanceller) {
                                              return isLessThan2h
                                                  ? 'Penalty deducted: ₹${b.penaltyAmount.toStringAsFixed(2)} (cancelled when < 2 hours remained before meetup).'
                                                  : 'Penalty deducted: ₹${b.penaltyAmount.toStringAsFixed(2)} (cancelled confirmed meetup > 2 hours before start).';
                                            }
                                            return isLessThan2h
                                                ? 'Full amount refunded (cancelled by ${b.buddyName} when < 2 hours remained).'
                                                : 'Full amount refunded (cancelled by ${b.buddyName}).';
                                          } else {
                                            if (isCurrentUserCanceller) {
                                              return isLessThan2h
                                                  ? 'Cancellation fee deducted: ₹${b.penaltyAmount.toStringAsFixed(2)} (30% — cancelled when < 2 hours remained).'
                                                  : 'Cancellation fee deducted: ₹${b.penaltyAmount.toStringAsFixed(2)} (5% — cancelled confirmed meetup > 2 hours before start).';
                                            }
                                            return isLessThan2h
                                                ? 'Cancelled by ${b.clientName} when < 2 hours remained before meetup.'
                                                : 'Cancelled by ${b.clientName} (> 2 hours before meetup).';
                                          }
                                        }(),
                                        style: const TextStyle(fontSize: 11, color: Color(0xFF7F1D1D), fontWeight: FontWeight.w600),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ],

                  // 2. Start PIN Display for the Client when Confirmed
                  if (repo.currentUser != null && repo.currentUser!.id == b.clientId && b.status == MeetupStatus.confirmed) ...[
                    Container(
                      padding: const EdgeInsets.all(10),
                      margin: const EdgeInsets.only(bottom: 10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF0FDF4),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFBBF7D0)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(7),
                                decoration: const BoxDecoration(
                                  color: Color(0xFFDCFCE7),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(Icons.key_rounded, size: 18, color: Color(0xFF15803D)),
                              ),
                              const SizedBox(width: 10),
                              const Expanded(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    'Your Start Meetup PIN',
                                    maxLines: 1,
                                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5, color: Color(0xFF166534)),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: const Color(0xFF86EFAC), width: 1.5),
                                ),
                                child: Text(
                                  b.startPin.trim().isNotEmpty ? b.startPin.trim() : '••••',
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontWeight: FontWeight.w900,
                                    fontSize: 17,
                                    letterSpacing: 2,
                                    color: Color(0xFF166534),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Share this code in person when you meet your buddy to begin the meetup clock.',
                            style: TextStyle(fontSize: 11.5, color: Color(0xFF15803D), height: 1.35),
                          ),
                        ],
                      ),
                    ),
                  ],

                  // 3. Start PIN Entry Button for the Buddy when Confirmed
                  if (repo.currentUser != null && repo.currentUser!.id == b.buddyId && b.status == MeetupStatus.confirmed) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEFF6FF),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFBFDBFE)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.handshake_outlined, size: 18, color: Color(0xFF1D4ED8)),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Met with ${b.clientName} at the venue?',
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF1E40AF)),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Enter the 4-digit PIN provided by the client to activate the 2-hour session timer.',
                            style: TextStyle(fontSize: 12, color: Color(0xFF1E3A8A)),
                          ),
                          const SizedBox(height: 10),
                          ElevatedButton.icon(
                            onPressed: () => _showStartPinVerificationDialog(context, b),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppTheme.primary,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            icon: const Icon(Icons.pin_rounded, size: 16),
                            label: const Text('Enter Start PIN & Begin Session', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                          ),
                        ],
                      ),
                    ),
                  ],

                  // Client View: If buddy proposed a new time, allow client to Accept or Decline
                  if (repo.currentUser != null &&
                      repo.currentUser!.id == b.clientId &&
                      b.status == MeetupStatus.pending &&
                      b.suggestedDateTime != null) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFFBEB),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFFCD34D)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${b.buddyName} suggested a new time: ${_formatMeetupDateTime(b.suggestedDateTime!, b.durationHours)}',
                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Color(0xFF92400E)),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: ElevatedButton(
                                  onPressed: () async {
                                    await SupabaseService.instance.acceptSuggestedMeetupTime(
                                      b.id,
                                      b.suggestedDateTime!,
                                    );
                                    await BuddyRepository.instance.loadRemoteMeetups();
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(
                                          content: Text('New meetup time accepted!'),
                                          backgroundColor: AppTheme.success,
                                        ),
                                      );
                                    }
                                  },
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppTheme.success,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                  ),
                                  child: const Text('Accept', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: () => _confirmCancelMeetup(context, b),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: Colors.red.shade700,
                                    side: BorderSide(color: Colors.red.shade300),
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                  ),
                                  child: const Text('Decline', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],

                  // 4. If the current logged in user is the buddy and status is pending, show Confirm & Decline actions with Expiry Countdown
                  if (repo.currentUser != null && repo.currentUser!.id == b.buddyId && b.status == MeetupStatus.pending) ...[
                    _PendingExpiryCountdown(meetup: b),
                    Row(
                      children: [
                        Expanded(
                          child: _ConfirmAvailabilityButton(
                            MeetupId: b.id,
                            onConfirmed: () {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Meetup accepted! Slot confirmed.'),
                                    backgroundColor: AppTheme.success,
                                  ),
                                );
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => _showSuggestNewTimeDialog(context, b),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFFD97706),
                              side: const BorderSide(color: Color(0xFFF59E0B)),
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            icon: const Icon(Icons.edit_calendar_rounded, size: 15),
                            label: const FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text('Suggest Time', maxLines: 1, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                  ],
                  // Realistic Payment & Payout Breakdown (Platform fee 10%, Gateway fee 2%, UPI Disbursal)
                  Builder(
                    builder: (context) {
                      final isBuddyOfMeetup = repo.currentUser != null && repo.currentUser!.id == b.buddyId;
                      final isCompleted = b.status == MeetupStatus.completed;
                      final isExpiredPending = b.status == MeetupStatus.pending &&
                          b.autoExpiryDeadline.isBefore(DateTime.now());

                      if ((b.status == MeetupStatus.expired || isExpiredPending) && isBuddyOfMeetup) {
                        return const SizedBox.shrink();
                      }

                      // Accounting calculations:
                      final grossAmount = b.totalAmount; // Base meetup amount
                      final platformFee = ((grossAmount * 0.10) * 100).roundToDouble() / 100; // 10% platform fee
                      final gatewayFee = ((grossAmount * 0.02) * 100).roundToDouble() / 100; // 2% payment gateway processing fee
                      const upiFee = 2.0; // Flat ₹2 instant UPI payout gateway fee
                      const handlingFee = 15.0; // ₹15 platform safety & escrow handling fee

                      // Net received by User 2 (Companion):
                      // Gross meetup - 10% Platform commission - 2% Payment Gateway Fee - ₹2.00 UPI payout fee
                      final buddyNetPayout = (grossAmount - platformFee - gatewayFee - upiFee).clamp(0.0, double.infinity);

                      if (b.status == MeetupStatus.disputed) {
                        final start = b.startedAt;
                        final end = b.completedAt ?? DateTime.now();
                        final mins = start != null ? end.difference(start).inMinutes.clamp(0, 9999) : null;
                        final durationLabel = mins != null
                            ? (mins >= 60 ? '${mins ~/ 60} hr ${mins % 60} mins' : '$mins mins')
                            : 'N/A';

                        return Column(
                          children: [
                            if (!isBuddyOfMeetup)
                              Container(
                                margin: const EdgeInsets.only(bottom: 12),
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF8FAFC),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: AppTheme.cardBorderSubtle, width: 1.2),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Row(
                                      children: [
                                        Icon(Icons.receipt_long_rounded, size: 16, color: AppTheme.primary),
                                        SizedBox(width: 6),
                                        Text(
                                          'Escrow Payment Breakup',
                                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF1E293B)),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 10),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text('Base Meetup (${b.durationHours} hrs × ₹${b.hourlyRate.toStringAsFixed(2)}/hr):', style: const TextStyle(fontSize: 11.5, color: AppTheme.textSecondary)),
                                        Text('₹${grossAmount.toStringAsFixed(2)}', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppTheme.textPrimary)),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        const Text('Escrow Safety & Convenience Fee:', style: TextStyle(fontSize: 11.5, color: AppTheme.textSecondary)),
                                        Text('₹${handlingFee.toStringAsFixed(2)} (Included)', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppTheme.success)),
                                      ],
                                    ),
                                    const Divider(height: 14, thickness: 1, color: Color(0xFFE2E8F0)),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        const Text('Total Amount Paid / Escrowed:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF0F172A))),
                                        Text('₹${grossAmount.toStringAsFixed(2)}', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: AppTheme.primary)),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            Container(
                              margin: const EdgeInsets.only(bottom: 12),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFFBEB),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: const Color(0xFFFCD34D), width: 1.2),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Row(
                                    children: [
                                      Icon(Icons.warning_amber_rounded, size: 16, color: Color(0xFFD97706)),
                                      SizedBox(width: 6),
                                      Text(
                                        'Disputed Meetup — Under Review',
                                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF92400E)),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  if (b.cancellationReason.trim().isNotEmpty) ...[
                                    Container(
                                      width: double.infinity,
                                      padding: const EdgeInsets.all(10),
                                      margin: const EdgeInsets.only(bottom: 8),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFFEF2F2),
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(color: const Color(0xFFFECACA)),
                                      ),
                                      child: Builder(
                                        builder: (context) {
                                          final currentUid = repo.currentUser?.id;
                                          final isReporter = currentUid != null && currentUid == b.cancelledByUserId;
                                          final reporterName = b.cancelledByUserId == b.buddyId
                                              ? b.buddyName
                                              : (b.cancelledByUserId == b.clientId ? b.clientName : '');
                                          final whoLabel = isReporter
                                              ? 'Reported by You'
                                              : (reporterName.isNotEmpty ? 'Reported by $reporterName' : '');
                                          return Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              if (whoLabel.isNotEmpty) ...[
                                                Text(
                                                  whoLabel,
                                                  style: const TextStyle(
                                                    fontSize: 11.5,
                                                    fontWeight: FontWeight.w800,
                                                    color: Color(0xFF7F1D1D),
                                                  ),
                                                ),
                                                const SizedBox(height: 2),
                                              ],
                                              Text(
                                                b.cancellationReason.trim(),
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w700,
                                                  color: Color(0xFF991B1B),
                                                ),
                                              ),
                                            ],
                                          );
                                        },
                                      ),
                                    ),
                                  ],
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      const Text('Actual Meetup Duration:', style: TextStyle(fontSize: 11.5, color: AppTheme.textSecondary)),
                                      Text(durationLabel, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF0F172A))),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    isBuddyOfMeetup
                                        ? 'Payout will be disbursed based on the actual meetup duration after review.'
                                        : 'Refund will be processed based on the actual meetup duration after review.',
                                    style: const TextStyle(fontSize: 11.5, color: Color(0xFF92400E), fontWeight: FontWeight.w600, height: 1.35),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        );
                      }

                      return Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: isCompleted ? const Color(0xFFF0FDF4) : const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isCompleted ? const Color(0xFFBBF7D0) : AppTheme.cardBorderSubtle,
                            width: 1.2,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      isCompleted ? Icons.check_circle_rounded : Icons.receipt_long_rounded,
                                      size: 16,
                                      color: const Color(0xFF16A34A),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      b.status == MeetupStatus.cancelled
                                          ? 'Cancellation Breakup'
                                          : (b.status == MeetupStatus.disputed
                                              ? 'Disputed Meetup — Under Review'
                                              : (isBuddyOfMeetup
                                                  ? (isCompleted ? 'Payout Receipt (Disbursed to UPI)' : 'Estimated Payout Breakup')
                                                  : (isCompleted ? 'Payment Receipt (Settled via Escrow)' : 'Escrow Payment Breakup'))),
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: isCompleted ? const Color(0xFF15803D) : const Color(0xFF1E293B),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            if (b.status == MeetupStatus.disputed) ...[
                              Builder(
                                builder: (context) {
                                  final start = b.startedAt;
                                  final end = b.completedAt ?? DateTime.now();
                                  final mins = start != null ? end.difference(start).inMinutes.clamp(0, 9999) : null;
                                  final durationLabel = mins != null
                                      ? (mins >= 60 ? '${mins ~/ 60} hr ${mins % 60} mins' : '$mins mins')
                                      : 'N/A';

                                  return Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          const Text('Actual Meetup Duration:', style: TextStyle(fontSize: 11.5, color: AppTheme.textSecondary)),
                                          Text(durationLabel, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF0F172A))),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        isBuddyOfMeetup
                                            ? 'Payout will be disbursed based on the actual meetup duration after review.'
                                            : 'Refund will be processed based on the actual meetup duration after review.',
                                        style: const TextStyle(fontSize: 11.5, color: Color(0xFF92400E), fontWeight: FontWeight.w600, height: 1.35),
                                      ),
                                    ],
                                  );
                                },
                              ),
                            ] else if (b.status == MeetupStatus.cancelled && isBuddyOfMeetup) ...[
                              Builder(
                                builder: (context) {
                                  final cancelledByBuddy = b.cancelledByUserId == b.buddyId;
                                  final buddyPenalty = cancelledByBuddy ? b.penaltyAmount : 0.0;
                                  final isLastMinuteByClient = !cancelledByBuddy &&
                                      b.dateTime.difference(b.cancelledAt ?? DateTime.now()).inHours < 2;
                                  final compensation = isLastMinuteByClient ? 50.0 : 0.0;

                                  return Column(
                                    children: [
                                      const Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text('Meetup Amount:', style: TextStyle(fontSize: 11.5, color: AppTheme.textSecondary)),
                                          Text('₹0', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppTheme.textPrimary)),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          const Text('Penalty Charged:', style: TextStyle(fontSize: 11.5, color: AppTheme.textSecondary)),
                                          Text(
                                            buddyPenalty > 0 ? '- ₹${buddyPenalty.toStringAsFixed(2)}' : '₹0',
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w600,
                                              color: buddyPenalty > 0 ? const Color(0xFFDC2626) : AppTheme.textSecondary,
                                            ),
                                          ),
                                        ],
                                      ),
                                      if (compensation > 0) ...[
                                        const SizedBox(height: 4),
                                        Row(
                                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                          children: [
                                            const Text('Inconvenience Compensation:', style: TextStyle(fontSize: 11.5, color: Color(0xFF15803D), fontWeight: FontWeight.w600)),
                                            Text('+ ₹${compensation.toStringAsFixed(2)}', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFF15803D))),
                                          ],
                                        ),
                                      ],
                                      const Divider(height: 14, thickness: 1, color: Color(0xFFE2E8F0)),
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text(
                                            compensation > 0 ? 'Net Earnings:' : 'Net Deduction Amount:',
                                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                                          ),
                                          Text(
                                            compensation > 0 ? '₹${compensation.toStringAsFixed(2)}' : '₹${buddyPenalty.toStringAsFixed(2)}',
                                            style: TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w900,
                                              color: compensation > 0
                                                  ? const Color(0xFF16A34A)
                                                  : (buddyPenalty > 0 ? const Color(0xFFDC2626) : AppTheme.textSecondary),
                                            ),
                                          ),
                                        ],
                                      ),
                                      if (compensation > 0)
                                        const Align(
                                          alignment: Alignment.centerLeft,
                                          child: Text(
                                            '(Added to your wallet)',
                                            style: TextStyle(fontSize: 10.5, color: AppTheme.textMuted),
                                          ),
                                        ),
                                    ],
                                  );
                                },
                              ),
                            ] else if ((b.status == MeetupStatus.cancelled || b.status == MeetupStatus.expired) && !isBuddyOfMeetup) ...[
                              Builder(
                                builder: (context) {
                                  final cancelledByBuddy = b.status == MeetupStatus.expired || b.cancelledByUserId == b.buddyId;
                                  final clientPenalty = cancelledByBuddy ? 0.0 : b.penaltyAmount;
                                  final isLastMinuteByBuddy = b.status != MeetupStatus.expired &&
                                      cancelledByBuddy &&
                                      b.dateTime.difference(b.cancelledAt ?? DateTime.now()).inHours < 2;
                                  final compensation = isLastMinuteByBuddy ? 50.0 : 0.0;
                                  final totalRefunded = (grossAmount - clientPenalty + compensation).clamp(0.0, double.infinity);

                                  return Column(
                                    children: [
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          const Text('Total Amount Paid:', style: TextStyle(fontSize: 11.5, color: AppTheme.textSecondary)),
                                          Text('₹${grossAmount.toStringAsFixed(2)}', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppTheme.textPrimary)),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          const Text('Cancellation Charges:', style: TextStyle(fontSize: 11.5, color: AppTheme.textSecondary)),
                                          Text(
                                            clientPenalty > 0 ? '- ₹${clientPenalty.toStringAsFixed(2)}' : '₹0',
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w600,
                                              color: clientPenalty > 0 ? const Color(0xFFDC2626) : AppTheme.textSecondary,
                                            ),
                                          ),
                                        ],
                                      ),
                                      if (compensation > 0) ...[
                                        const SizedBox(height: 4),
                                        Row(
                                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                          children: [
                                            const Text('Inconvenience Compensation:', style: TextStyle(fontSize: 11.5, color: Color(0xFF15803D), fontWeight: FontWeight.w600)),
                                            Text('+ ₹${compensation.toStringAsFixed(2)}', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFF15803D))),
                                          ],
                                        ),
                                      ],
                                      const Divider(height: 14, thickness: 1, color: Color(0xFFE2E8F0)),
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text(
                                            compensation > 0 ? 'Total Refund & Compensation:' : 'Amount Refunded to You:',
                                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                                          ),
                                          Text(
                                            '₹${totalRefunded.toStringAsFixed(2)}',
                                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: Color(0xFF16A34A)),
                                          ),
                                        ],
                                      ),
                                      if (compensation > 0)
                                        Align(
                                          alignment: Alignment.centerLeft,
                                          child: Text(
                                            '₹${(grossAmount - clientPenalty).toStringAsFixed(2)} to original payment mode • ₹${compensation.toStringAsFixed(2)} to wallet',
                                            style: const TextStyle(fontSize: 10.5, color: AppTheme.textMuted),
                                          ),
                                        ),
                                    ],
                                  );
                                },
                              ),
                            ] else ...[
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Base Meetup (${b.durationHours} hrs × ₹${b.hourlyRate.toStringAsFixed(2)}/hr):',
                                  style: const TextStyle(fontSize: 11.5, color: AppTheme.textSecondary),
                                ),
                                Text(
                                  '₹${grossAmount.toStringAsFixed(2)}',
                                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFF1E293B)),
                                ),
                              ],
                            ),
                            if (isBuddyOfMeetup) ...[
                              const SizedBox(height: 4),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  const Text(
                                    'Platform Commission (10%):',
                                    style: TextStyle(fontSize: 11.5, color: Color(0xFFEF4444)),
                                  ),
                                  Text(
                                    '- ₹${platformFee.toStringAsFixed(2)}',
                                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFFEF4444)),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  const Text(
                                    'Payment Gateway Processing Fee (2%):',
                                    style: TextStyle(fontSize: 11.5, color: Color(0xFFEF4444)),
                                  ),
                                  Text(
                                    '- ₹${gatewayFee.toStringAsFixed(2)}',
                                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFFEF4444)),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              const Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'Instant UPI Payout Disbursal Fee:',
                                    style: TextStyle(fontSize: 11.5, color: Color(0xFFEF4444)),
                                  ),
                                  Text(
                                    '- ₹2.00',
                                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFFEF4444)),
                                  ),
                                ],
                              ),
                              if (b.penaltyRecovered > 0) ...[
                                const SizedBox(height: 4),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    const Row(
                                      children: [
                                        Icon(Icons.warning_amber_rounded, size: 14, color: Color(0xFFDC2626)),
                                        SizedBox(width: 4),
                                        Text(
                                          'Prior Penalty Deducted:',
                                          style: TextStyle(fontSize: 11.5, color: Color(0xFFDC2626), fontWeight: FontWeight.w700),
                                        ),
                                      ],
                                    ),
                                    Text(
                                      '- ₹${b.penaltyRecovered.toStringAsFixed(2)}',
                                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFFDC2626)),
                                    ),
                                  ],
                                ),
                                if (repo.currentUser != null && repo.currentUser!.penaltyDebt > 0 && isCompleted) ...[
                                  const SizedBox(height: 2),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      const Text(
                                        'Remaining Penalty Debt (Carried Forward):',
                                        style: TextStyle(fontSize: 10.5, color: Color(0xFFDC2626)),
                                      ),
                                      Text(
                                        '₹${repo.currentUser!.penaltyDebt.toStringAsFixed(2)}',
                                        style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFFDC2626)),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                              const Divider(height: 14),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        isCompleted ? 'Net Disbursed to Your UPI:' : 'Estimated Disbursal to Your UPI:',
                                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
                                      ),
                                      if (repo.currentUser?.upiId.isNotEmpty == true)
                                        Text(
                                          '(${repo.currentUser!.upiId})',
                                          style: const TextStyle(fontSize: 10.5, color: AppTheme.textMuted),
                                        ),
                                    ],
                                  ),
                                  Text(
                                    '₹${(buddyNetPayout - b.penaltyRecovered).clamp(0.0, double.infinity).toStringAsFixed(2)}',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w900,
                                      color: const Color(0xFF16A34A),
                                    ),
                                  ),
                                ],
                              ),
                            ] else ...[
                              const SizedBox(height: 4),
                              const Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'Escrow Safety & Convenience Fee:',
                                    style: TextStyle(fontSize: 11.5, color: AppTheme.textSecondary),
                                  ),
                                  Text(
                                    '₹15 (Included)',
                                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFF16A34A)),
                                  ),
                                ],
                              ),
                              const Divider(height: 14),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  const Text(
                                    'Total Amount Paid / Escrowed:',
                                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
                                  ),
                                  Text(
                                    '₹${grossAmount.toStringAsFixed(2)}',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w900,
                                      color: const Color(0xFF16A34A),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                            ],
                          ],
                        ),
                      );
                    },
                  ),
                  SizedBox(
                    width: double.infinity,
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                      if (b.status == MeetupStatus.confirmed ||
                          b.status == MeetupStatus.inProgress ||
                          b.status == MeetupStatus.completed)
                        OutlinedButton.icon(
                          onPressed: () => MeetupChatSheet.show(context, b),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppTheme.primary,
                            side: BorderSide(color: AppTheme.primary.withValues(alpha: 0.45)),
                            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          icon: const Icon(Icons.chat_bubble_outline_rounded, size: 17),
                          label: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text('Chat', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                              if ((_unreadChatCounts[b.id] ?? 0) > 0) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFDC2626),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    '${_unreadChatCounts[b.id]}',
                                    style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w800),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        )
                      else
                        const SizedBox.shrink(),
                          // If session is completed, show Rate & Review button for both User1 and User2
                          if (b.status == MeetupStatus.completed) ...[
                            Builder(
                              builder: (context) {
                                final alreadyReviewed = repo.hasReviewedMeetup(b.id);
                                return ElevatedButton.icon(
                                  onPressed: alreadyReviewed
                                      ? null
                                      : () => ReviewSubmissionDialog.show(context, b),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: alreadyReviewed ? Colors.grey.shade200 : const Color(0xFFFEF3C7),
                                    foregroundColor: alreadyReviewed ? AppTheme.textMuted : const Color(0xFFB45309),
                                    elevation: 0,
                                    side: BorderSide(
                                      color: alreadyReviewed ? Colors.transparent : const Color(0xFFFDE68A),
                                    ),
                                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                  ),
                                  icon: Icon(
                                    alreadyReviewed ? Icons.check_circle_rounded : Icons.star_rate_rounded,
                                    size: 17,
                                    color: alreadyReviewed ? AppTheme.textMuted : const Color(0xFFD97706),
                                  ),
                                  label: Text(
                                    alreadyReviewed ? 'Reviewed' : 'Rate & Review',
                                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                                  ),
                                );
                              },
                            ),
                            const SizedBox(width: 8),
                          ],
                          if (b.status == MeetupStatus.confirmed &&
                              b.startedAt == null &&
                              DateTime.now().isAfter(b.dateTime.add(Duration(hours: b.durationHours))))
                            OutlinedButton.icon(
                              onPressed: () async {
                                await BuddyRepository.instance.updateMeetupStatus(
                                  b.id,
                                  MeetupStatus.noShow,
                                  cancelledByUserId: repo.currentUser?.id,
                                  cancellationReason: 'Reported No-Show after scheduled meetup end time.',
                                );
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Meetup marked as No-Show.'),
                                      backgroundColor: Colors.orange,
                                    ),
                                  );
                                }
                              },
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.orange.shade800,
                                side: BorderSide(color: Colors.orange.shade300),
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              icon: const Icon(Icons.person_off_outlined, size: 15),
                              label: const Text('Report No-Show', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                            ),
                          if (b.status != MeetupStatus.cancelled &&
                              b.status != MeetupStatus.completed &&
                              b.status != MeetupStatus.disputed &&
                              b.status != MeetupStatus.noShow &&
                              b.status != MeetupStatus.expired &&
                              b.status != MeetupStatus.inProgress &&
                              !(b.status == MeetupStatus.pending && b.autoExpiryDeadline.isBefore(DateTime.now())))
                            ElevatedButton(
                              onPressed: () => _confirmCancelMeetup(context, b),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFFFEF2F2),
                                foregroundColor: Colors.red.shade700,
                                elevation: 0,
                                side: BorderSide(color: Colors.red.shade200),
                                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              child: const Text('Cancel meetup', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                            ),
                      ],
                    ),
                  ),
                  if (b.status == MeetupStatus.confirmed || b.status == MeetupStatus.inProgress) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          const issueOptions = [
                            'Fake / Wrong Identity',
                            'Companion Left Early / Dispute',
                            'Safety / Misconduct',
                            'Other Issue',
                          ];
                          String selectedIssue = issueOptions.first;
                          final reasonController = TextEditingController();
                          String? reasonError;
                          final result = await showDialog<String?>(
                            context: context,
                            builder: (ctx) => StatefulBuilder(
                              builder: (ctx, setDialogState) => AlertDialog(
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                                title: const Text('Need Support?', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
                                content: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Submitting a support report will halt the meetup, freeze escrow, and notify support for review.',
                                      style: TextStyle(fontSize: 12.5, color: AppTheme.textSecondary, height: 1.4),
                                    ),
                                    const SizedBox(height: 12),
                                    const Text('Issue Type *', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
                                    const SizedBox(height: 6),
                                    DropdownButtonFormField<String>(
                                      value: selectedIssue,
                                      borderRadius: BorderRadius.circular(14),
                                      dropdownColor: Colors.white,
                                      decoration: InputDecoration(
                                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                                      ),
                                      items: issueOptions
                                          .map((opt) => DropdownMenuItem(value: opt, child: Text(opt, style: const TextStyle(fontSize: 13))))
                                          .toList(),
                                      onChanged: (val) {
                                        if (val != null) setDialogState(() => selectedIssue = val);
                                      },
                                    ),
                                    const SizedBox(height: 12),
                                    const Text('Comment / Details *', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
                                    const SizedBox(height: 6),
                                    TextField(
                                      controller: reasonController,
                                      maxLines: 2,
                                      textCapitalization: TextCapitalization.sentences,
                                      onChanged: (_) {
                                        if (reasonError != null) {
                                          setDialogState(() => reasonError = null);
                                        }
                                      },
                                      decoration: InputDecoration(
                                        hintText: 'Describe the issue...',
                                        hintStyle: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                                        errorText: reasonError,
                                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                                      ),
                                    ),
                                  ],
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.of(ctx).pop(null),
                                    child: const Text('Cancel'),
                                  ),
                                  ElevatedButton(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.red.shade700,
                                      foregroundColor: Colors.white,
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                    ),
                                    onPressed: () {
                                      final text = reasonController.text.trim();
                                      if (text.isEmpty) {
                                        setDialogState(() => reasonError = 'Please enter a comment');
                                        return;
                                      }
                                      Navigator.of(ctx).pop('$selectedIssue: $text');
                                    },
                                    child: const Text('Submit & Freeze Escrow'),
                                  ),
                                ],
                              ),
                            ),
                          );
                          if (result != null && result.isNotEmpty) {
                            await BuddyRepository.instance.disputeSession(b.id, reason: result);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Support report submitted. Escrow frozen for review.'),
                                  backgroundColor: Colors.red,
                                ),
                              );
                            }
                          }
                        },
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.red.shade700,
                          side: BorderSide(color: Colors.red.shade300),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        icon: const Icon(Icons.support_agent_rounded, size: 17),
                        label: const Text('Need Support', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ],
                ],
              ),
            );
                    }).toList(),
                  ),
                ),
              );
            },
          ),
        );
    },
  );

  if (shouldShowAppBar) {
    return Scaffold(
      backgroundColor: AppTheme.bgLight,
      appBar: AppBar(
        title: const Text('My Meetups & Plans'),
        leading: canPop
            ? IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: () => Navigator.of(context).pop(),
              )
            : null,
      ),
      body: content,
    );
  }

  return content;
}
}

class _ConfirmAvailabilityButton extends StatefulWidget {
  final String MeetupId;
  final VoidCallback onConfirmed;

  const _ConfirmAvailabilityButton({
    required this.MeetupId,
    required this.onConfirmed,
  });

  @override
  State<_ConfirmAvailabilityButton> createState() => _ConfirmAvailabilityButtonState();
}

class _ConfirmAvailabilityButtonState extends State<_ConfirmAvailabilityButton> {
  bool _isLoading = false;

  @override
  Widget build(BuildContext context) {
    return ElevatedButton(
      onPressed: _isLoading
          ? null
          : () async {
              setState(() => _isLoading = true);
              await BuddyRepository.instance.updateMeetupStatus(
                widget.MeetupId,
                MeetupStatus.confirmed,
              );
              widget.onConfirmed();
            },
      style: ElevatedButton.styleFrom(
        backgroundColor: AppTheme.success,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      child: _isLoading
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
            )
          : const FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('Confirm Availability', maxLines: 1, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
            ),
    );
  }
}

class _PendingExpiryCountdown extends StatefulWidget {
  final Meetup meetup;
  const _PendingExpiryCountdown({required this.meetup});

  @override
  State<_PendingExpiryCountdown> createState() => _PendingExpiryCountdownState();
}

class _PendingExpiryCountdownState extends State<_PendingExpiryCountdown> {
  Timer? _timer;
  bool _expiredTriggered = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final remaining = widget.meetup.autoExpiryDeadline.difference(DateTime.now());
      if (remaining.isNegative && !_expiredTriggered) {
        _expiredTriggered = true;
        _timer?.cancel();
        BuddyRepository.instance.checkAndExpirePendingMeetups();
      } else {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final autoExpireAt = widget.meetup.autoExpiryDeadline;
    final remaining = autoExpireAt.difference(DateTime.now());
    final remainingHours = remaining.inHours;
    final remainingMinutes = remaining.inMinutes % 60;
    final remainingSeconds = remaining.inSeconds % 60;
    final isShortNotice = widget.meetup.isShortNoticeOrBoundaryMeetup;

    final timerText = remaining.isNegative
        ? 'Expiring immediately'
        : (remainingHours > 0
            ? '$remainingHours hrs ${remainingMinutes.toString().padLeft(2, '0')} mins ${remainingSeconds.toString().padLeft(2, '0')}s remaining'
            : '${remainingMinutes.toString().padLeft(2, '0')}:${remainingSeconds.toString().padLeft(2, '0')} remaining');

    final deadlineLabel = isShortNotice
        ? '⚡ Guaranteed Response Window: $timerText'
        : 'Response Deadline: $timerText';

    final explanationText = isShortNotice
        ? 'Short notice or near cutoff: You have a guaranteed 20-minute window to review and confirm. Otherwise, this request will automatically expire.'
        : 'Must confirm by ${autoExpireAt.hour.toString().padLeft(2, '0')}:${autoExpireAt.minute.toString().padLeft(2, '0')} (2 hours prior to meetup). Otherwise, this request will automatically expire.';

    return Container(
      padding: const EdgeInsets.all(12),
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: isShortNotice ? const Color(0xFFFFFBEB) : const Color(0xFFFEF3C7),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: isShortNotice ? const Color(0xFFFCD34D) : const Color(0xFFFDE68A)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (!isShortNotice) ...[
                const Icon(
                  Icons.timer_outlined,
                  size: 16,
                  color: Color(0xFFD97706),
                ),
                const SizedBox(width: 6),
              ],
              Expanded(
                child: Text(
                  deadlineLabel,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFFB45309)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            explanationText,
            style: const TextStyle(fontSize: 11.5, color: Color(0xFF92400E), height: 1.3),
          ),
        ],
      ),
    );
  }
}
