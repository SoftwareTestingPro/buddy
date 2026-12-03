import 'package:flutter/material.dart';
import '../../data/app_data.dart';
import '../../models/meetup.dart';
import '../../models/user_profile.dart';
import '../../services/buddy_repository.dart';
import '../../theme/app_theme.dart';

class BecomeABuddyScreen extends StatefulWidget {
  final UserProfile profile;

  const BecomeABuddyScreen({super.key, required this.profile});

  @override
  State<BecomeABuddyScreen> createState() => _BecomeABuddyScreenState();
}

class _BecomeABuddyScreenState extends State<BecomeABuddyScreen> {
  final _formKey = GlobalKey<FormState>();
  late bool _isBuddy;
  late TextEditingController _rateController;
  late TextEditingController _upiController;
  late List<String> _selectedCategories;
  late int _startHour;
  late int _endHour;
  late List<int> _selectedDays;
  bool _isSaving = false;
  String? _expandedCategory;
  final ScrollController _scrollController = ScrollController();
  final Map<String, GlobalKey> _categoryKeys = {
    'received': GlobalKey(),
    'completed': GlobalKey(),
    'pending': GlobalKey(),
    'cancelled': GlobalKey(),
    'expired': GlobalKey(),
    'disputed': GlobalKey(),
  };

  @override
  void initState() {
    super.initState();
    final p = widget.profile;
    _isBuddy = p.isBuddy;
    _rateController = TextEditingController(
      text: p.hourlyRate > 0 ? p.hourlyRate.toInt().toString() : '299',
    );
    _upiController = TextEditingController(text: p.upiId);
    _selectedCategories = List.from(p.categories);
    _startHour = p.availabilityStartHour;
    _endHour = p.availabilityEndHour;
    _selectedDays = List.from(p.availableDays);
  }

  @override
  void dispose() {
    _rateController.dispose();
    _upiController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _saveBuddySettings() async {
    if (_isBuddy) {
      if (!_formKey.currentState!.validate()) return;
      if (_selectedCategories.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Please select at least one activity you are open for.'),
            backgroundColor: AppTheme.warning,
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }
    }

    setState(() => _isSaving = true);
    final rate = double.tryParse(_rateController.text) ?? widget.profile.hourlyRate;
    final upi = _upiController.text.trim();

    final updatedProfile = widget.profile.copyWith(
      isBuddy: _isBuddy,
      hourlyRate: rate,
      categories: _selectedCategories,
      upiId: upi,
      availabilityStartHour: _startHour,
      availabilityEndHour: _endHour,
      availableDays: _selectedDays,
    );

    await BuddyRepository.instance.updateProfile(updatedProfile);

    if (!mounted) return;
    setState(() => _isSaving = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          _isBuddy
              ? 'Buddy settings updated! You are now live.'
              : 'You have disabled Buddy services.',
        ),
        backgroundColor: AppTheme.success,
        behavior: SnackBarBehavior.floating,
      ),
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text('Offer Meetups & Earn'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: ListenableBuilder(
        listenable: BuddyRepository.instance,
        builder: (context, _) {
          final allmeetups = BuddyRepository.instance.meetups;
          final currentUid = widget.profile.id;

          // Filter meetups received where current user is the buddy (User 2)
          final buddyMeetups = allmeetups.where((b) => b.buddyId == currentUid).toList();

          // Aggregate stats
          final completedMeetups = buddyMeetups.where((b) => b.status == MeetupStatus.completed).toList();
          final cancelledMeetups = buddyMeetups.where((b) => b.status == MeetupStatus.cancelled).toList();
          final expiredMeetups = buddyMeetups.where((b) => b.status == MeetupStatus.expired).toList();
          final disputedMeetups = buddyMeetups.where((b) => b.status == MeetupStatus.disputed).toList();
          final pendingMeetups = buddyMeetups.where((b) => b.status == MeetupStatus.pending).toList();
          final confirmedMeetups = buddyMeetups.where((b) => b.status == MeetupStatus.confirmed || b.status == MeetupStatus.inProgress).toList();

          // Calculate Total Net Earnings from completed sessions:
          // Gross - 10% platform - 2% gateway - ₹2 UPI - penaltyRecovered
          double totalNetEarnings = 0.0;
          for (final b in completedMeetups) {
            final platformFee = (b.totalAmount * 0.10).roundToDouble();
            final gatewayFee = (b.totalAmount * 0.02).roundToDouble();
            const upiFee = 2.0;
            final preliminaryNet = (b.totalAmount - platformFee - gatewayFee - upiFee).clamp(0.0, double.infinity);
            final net = (preliminaryNet - b.penaltyRecovered).clamp(0.0, double.infinity);
            totalNetEarnings += net;
          }

          // Disputed Amount (funds currently locked in dispute for this buddy)
          double totalDisputedAmount = 0.0;
          for (final b in disputedMeetups) {
            totalDisputedAmount += b.totalAmount;
          }

          // Pending / In-Escrow Potential Earnings from confirmed/inProgress sessions
          double totalInEscrowEarnings = 0.0;
          for (final b in confirmedMeetups) {
            final platformFee = (b.totalAmount * 0.10).roundToDouble();
            final gatewayFee = (b.totalAmount * 0.02).roundToDouble();
            const upiFee = 2.0;
            totalInEscrowEarnings += (b.totalAmount - platformFee - gatewayFee - upiFee).clamp(0.0, double.infinity);
          }

          final outstandingPenaltyDebt = BuddyRepository.instance.currentUser?.penaltyDebt ?? widget.profile.penaltyDebt;

          return SingleChildScrollView(
            controller: _scrollController,
            padding: EdgeInsets.symmetric(horizontal: MediaQuery.sizeOf(context).width < 600 ? 8 : 20, vertical: 20),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 820),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Header Hero Banner
                      Container(
                        padding: const EdgeInsets.all(22),
                        decoration: BoxDecoration(
                          gradient: AppTheme.primaryGradient,
                          borderRadius: BorderRadius.circular(24),
                          boxShadow: [
                            BoxShadow(
                              color: AppTheme.primary.withValues(alpha: 0.35),
                              blurRadius: 16,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.workspace_premium_rounded, color: Colors.white, size: 26),
                                SizedBox(width: 8),
                                Text(
                                  'COMPANIONSHIP PARTNER DASHBOARD',
                                  style: TextStyle(
                                    color: Colors.white70,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.8,
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(height: 10),
                            Text(
                              'Share Experiences, Earn Income',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 22,
                                fontWeight: FontWeight.w900,
                                letterSpacing: -0.5,
                              ),
                            ),
                            SizedBox(height: 6),
                            Text(
                              'Track your earnings, meetup requests, settlements, and manage your companion listing.',
                              style: TextStyle(color: Colors.white, fontSize: 13, height: 1.4),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),

                      // Earnings & Financial Overview Cards
                      _buildEarningsOverview(
                        totalNetEarnings: totalNetEarnings,
                        totalDisputedAmount: totalDisputedAmount,
                        inEscrowEarnings: totalInEscrowEarnings,
                        outstandingPenaltyDebt: outstandingPenaltyDebt,
                      ),
                      const SizedBox(height: 20),

                      // meetup Statistics & Interactive Expandable Breakdown
                      _buildInteractiveMeetupBreakdown(
                        totalReceivedList: buddyMeetups,
                        completedList: completedMeetups,
                        cancelledList: cancelledMeetups,
                        expiredList: expiredMeetups,
                        disputedList: disputedMeetups,
                        pendingList: pendingMeetups,
                      ),
                      const SizedBox(height: 24),

                      // Settings & Toggle Card
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: AppTheme.cardBorderSubtle, width: 1.2),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.03),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: AppTheme.primary.withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: const Icon(Icons.tune_rounded, color: AppTheme.primary, size: 20),
                                ),
                                const SizedBox(width: 10),
                                const Text(
                                  'Buddy Listing Settings',
                                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            SwitchListTile.adaptive(
                              contentPadding: EdgeInsets.zero,
                              title: const Text(
                                'Offer Buddy Services',
                                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                              ),
                              subtitle: const Text(
                                'Enable to list your profile on Featured Buddies and receive paid meetup requests.',
                                style: TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
                              ),
                              value: _isBuddy,
                              activeColor: AppTheme.primary,
                              onChanged: (val) => setState(() => _isBuddy = val),
                            ),
                            if (_isBuddy) ...[
                              const Divider(height: 28),
                              const Text(
                                'Your Hourly Rate',
                                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 8),
                              TextFormField(
                                controller: _rateController,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(
                                  prefixText: '₹ ',
                                  hintText: 'e.g. 499',
                                  helperText: 'Clients will pay this rate per hour of meetup.',
                                ),
                                validator: (v) {
                                  if (_isBuddy && (double.tryParse(v ?? '') == null || double.parse(v!) <= 0)) {
                                    return 'Please enter a valid rate in Rupees';
                                  }
                                  return null;
                                },
                              ),
                              const SizedBox(height: 18),
                              const Text(
                                'Payout UPI ID (Instant Disbursal) *',
                                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 8),
                              TextFormField(
                                controller: _upiController,
                                keyboardType: TextInputType.emailAddress,
                                decoration: const InputDecoration(
                                  prefixIcon: Icon(Icons.account_balance_wallet_outlined, size: 20),
                                  hintText: 'e.g. yourname@okhdfcbank or 9876543210@upi',
                                  helperText: 'Your earnings are automatically disbursed here after every completed meetup.',
                                ),
                                validator: (v) {
                                  if (_isBuddy) {
                                    final val = (v ?? '').trim();
                                    if (val.isEmpty) {
                                      return 'Please enter your UPI ID to receive payouts';
                                    }
                                    if (!val.contains('@')) {
                                      return 'Enter a valid UPI ID (must include @, e.g. name@upi)';
                                    }
                                  }
                                  return null;
                                },
                              ),
                              const SizedBox(height: 20),
                              const Text(
                                'Daily Availability Window *',
                                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 4),
                              const Text(
                                'Clients can only select meetup slots within your active daily hours (e.g. after 4 PM):',
                                style: TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: DropdownButtonFormField<int>(
                                      value: _startHour,
                                      decoration: const InputDecoration(
                                        labelText: 'From Time',
                                        prefixIcon: Icon(Icons.wb_sunny_outlined, size: 18),
                                      ),
                                      items: List.generate(24, (h) {
                                        final suffix = h >= 12 ? 'PM' : 'AM';
                                        final hour12 = h == 0 ? 12 : (h > 12 ? h - 12 : h);
                                        return DropdownMenuItem(
                                          value: h,
                                          child: Text('$hour12:00 $suffix'),
                                        );
                                      }),
                                      onChanged: (val) {
                                        if (val != null) {
                                          setState(() {
                                            _startHour = val;
                                            if (_endHour <= _startHour) {
                                              _endHour = (_startHour + 4).clamp(0, 23);
                                            }
                                          });
                                        }
                                      },
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: DropdownButtonFormField<int>(
                                      value: _endHour,
                                      decoration: const InputDecoration(
                                        labelText: 'Until Time',
                                        prefixIcon: Icon(Icons.nightlight_outlined, size: 18),
                                      ),
                                      items: List.generate(24, (h) {
                                        final suffix = h >= 12 ? 'PM' : 'AM';
                                        final hour12 = h == 0 ? 12 : (h > 12 ? h - 12 : h);
                                        return DropdownMenuItem(
                                          value: h,
                                          child: Text('$hour12:00 $suffix'),
                                        );
                                      }),
                                      onChanged: (val) {
                                        if (val != null) {
                                          setState(() => _endHour = val);
                                        }
                                      },
                                      validator: (v) {
                                        if (_isBuddy && (v ?? 0) <= _startHour) {
                                          return 'Must be after start time';
                                        }
                                        return null;
                                      },
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 18),
                              const Text(
                                'Available Days of the Week',
                                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  {'day': 1, 'label': 'Mon'},
                                  {'day': 2, 'label': 'Tue'},
                                  {'day': 3, 'label': 'Wed'},
                                  {'day': 4, 'label': 'Thu'},
                                  {'day': 5, 'label': 'Fri'},
                                  {'day': 6, 'label': 'Sat'},
                                  {'day': 7, 'label': 'Sun'},
                                ].asMap().entries.map((entry) {
                                  final idx = entry.key;
                                  final d = entry.value;
                                  final dayNum = d['day'] as int;
                                  final isSelected = _selectedDays.contains(dayNum);
                                  return Expanded(
                                    child: Padding(
                                      padding: EdgeInsets.only(right: idx < 6 ? 5 : 0),
                                      child: InkWell(
                                        onTap: () {
                                          setState(() {
                                            if (!isSelected) {
                                              _selectedDays.add(dayNum);
                                            } else if (_selectedDays.length > 1) {
                                              _selectedDays.remove(dayNum);
                                            }
                                          });
                                        },
                                        borderRadius: BorderRadius.circular(10),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(vertical: 9),
                                          alignment: Alignment.center,
                                          decoration: BoxDecoration(
                                            color: isSelected ? const Color(0xFFDCFCE7) : const Color(0xFFFEE2E2),
                                            borderRadius: BorderRadius.circular(10),
                                            border: Border.all(
                                              color: isSelected ? const Color(0xFF16A34A) : const Color(0xFFDC2626),
                                              width: 1.2,
                                            ),
                                          ),
                                          child: FittedBox(
                                            fit: BoxFit.scaleDown,
                                            child: Text(
                                              d['label'] as String,
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700,
                                                color: isSelected ? const Color(0xFF15803D) : const Color(0xFFB91C1C),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                              const SizedBox(height: 20),
                              const Text(
                                'Select Activities You Offer *',
                                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 4),
                              const Text(
                                'Choose one or more activities you are comfortable providing:',
                                style: TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
                              ),
                              const SizedBox(height: 12),
                              GridView.builder(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                itemCount: AppData.categories.length,
                                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: 2,
                                  mainAxisSpacing: 8,
                                  crossAxisSpacing: 8,
                                  childAspectRatio: 3.6,
                                ),
                                itemBuilder: (context, idx) {
                                  final cat = AppData.categories[idx];
                                  final isSelected = _selectedCategories.contains(cat.name);
                                  return InkWell(
                                    onTap: () {
                                      setState(() {
                                        if (isSelected) {
                                          _selectedCategories.remove(cat.name);
                                        } else {
                                          _selectedCategories.add(cat.name);
                                        }
                                      });
                                    },
                                    borderRadius: BorderRadius.circular(10),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10),
                                      decoration: BoxDecoration(
                                        color: isSelected ? AppTheme.primary.withValues(alpha: 0.14) : Colors.white,
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: isSelected ? AppTheme.primary : AppTheme.cardBorder,
                                          width: 1.2,
                                        ),
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(
                                            isSelected ? Icons.check_circle_rounded : Icons.circle_outlined,
                                            size: 15,
                                            color: isSelected ? AppTheme.primary : AppTheme.textMuted,
                                          ),
                                          const SizedBox(width: 6),
                                          Expanded(
                                            child: FittedBox(
                                              fit: BoxFit.scaleDown,
                                              alignment: Alignment.centerLeft,
                                              child: Text(
                                                cat.name,
                                                maxLines: 1,
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                                                  color: isSelected ? AppTheme.primary : AppTheme.textPrimary,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 28),

                      ElevatedButton(
                        onPressed: _isSaving ? null : _saveBuddySettings,
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                        ),
                        child: _isSaving
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                              )
                            : Text(
                                _isBuddy ? 'Save Buddy Profile' : 'Confirm Setting',
                                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildEarningsOverview({
    required double totalNetEarnings,
    required double totalDisputedAmount,
    required double inEscrowEarnings,
    required double outstandingPenaltyDebt,
  }) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A), // Dark slate premium card
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.25),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Row(
                children: [
                  Icon(Icons.monetization_on_rounded, color: Color(0xFF10B981), size: 22),
                  SizedBox(width: 8),
                  Text(
                    'TOTAL EARNINGS DISBURSED',
                    style: TextStyle(
                      color: Color(0xFF94A3B8),
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981).withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  'NET DISBURSED',
                  style: TextStyle(
                    color: Color(0xFF34D399),
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            '₹${totalNetEarnings.toInt().toString()}',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 32,
              fontWeight: FontWeight.w900,
              letterSpacing: -1,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'After 10% platform, 2% gateway, ₹2 UPI fees & settled penalties',
            style: TextStyle(color: Color(0xFF64748B), fontSize: 11.5),
          ),
          const Divider(height: 26, color: Color(0xFF1E293B)),

          // Secondary financial metrics row: In Escrow, Disputed, Penalty Debt
          Row(
            children: [
              // In Escrow (Confirmed / In Progress)
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E293B),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.lock_clock_rounded, size: 14, color: Color(0xFF38BDF8)),
                          SizedBox(width: 4),
                          Text(
                            'In Safety Escrow',
                            style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '₹${inEscrowEarnings.toInt()}',
                        style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 2),
                      const Text(
                        'Active sessions',
                        style: TextStyle(color: Color(0xFF64748B), fontSize: 10),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),

              // Disputed Amount (if any)
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: totalDisputedAmount > 0
                        ? const Color(0xFF7F1D1D).withValues(alpha: 0.4)
                        : const Color(0xFF1E293B),
                    borderRadius: BorderRadius.circular(14),
                    border: totalDisputedAmount > 0
                        ? Border.all(color: const Color(0xFFEF4444).withValues(alpha: 0.6), width: 1)
                        : null,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.gavel_rounded,
                            size: 14,
                            color: totalDisputedAmount > 0 ? const Color(0xFFF87171) : const Color(0xFF94A3B8),
                          ),
                          SizedBox(width: 4),
                          Text(
                            'Disputed Amount',
                            style: TextStyle(
                              color: totalDisputedAmount > 0 ? const Color(0xFFFCA5A5) : const Color(0xFF94A3B8),
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '₹${totalDisputedAmount.toInt()}',
                        style: TextStyle(
                          color: totalDisputedAmount > 0 ? const Color(0xFFEF4444) : Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        totalDisputedAmount > 0 ? 'Under review' : 'No disputes',
                        style: TextStyle(
                          color: totalDisputedAmount > 0 ? const Color(0xFFF87171) : const Color(0xFF64748B),
                          fontSize: 10,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),

          if (outstandingPenaltyDebt > 0) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFF451A03),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFF59E0B).withValues(alpha: 0.4)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.warning_amber_rounded, color: Color(0xFFFBBF24), size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Outstanding Cancellation Penalty Debt: ₹${outstandingPenaltyDebt.toInt()} (will auto-deduct from your next completed session)',
                      style: const TextStyle(color: Color(0xFFFDE68A), fontSize: 11.5, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildInteractiveMeetupBreakdown({
    required List<Meetup> totalReceivedList,
    required List<Meetup> completedList,
    required List<Meetup> cancelledList,
    required List<Meetup> expiredList,
    required List<Meetup> disputedList,
    required List<Meetup> pendingList,
  }) {
    final categories = [
      {
        'id': 'received',
        'title': 'Requests Received',
        'subtitle': 'All incoming meetup requests',
        'count': totalReceivedList.length,
        'icon': Icons.inbox_rounded,
        'color': const Color(0xFF2563EB),
        'bg': const Color(0xFFEFF6FF),
        'meetups': totalReceivedList,
      },
      {
        'id': 'completed',
        'title': 'Completed Meetups',
        'subtitle': 'Finished & payout disbursed',
        'count': completedList.length,
        'icon': Icons.check_circle_rounded,
        'color': const Color(0xFF10B981),
        'bg': const Color(0xFFECFDF5),
        'meetups': completedList,
      },
      {
        'id': 'pending',
        'title': 'Pending Requests',
        'subtitle': 'Awaiting your confirmation',
        'count': pendingList.length,
        'icon': Icons.hourglass_top_rounded,
        'color': const Color(0xFFD97706),
        'bg': const Color(0xFFFFFBEB),
        'meetups': pendingList,
      },
      {
        'id': 'cancelled',
        'title': 'Cancelled',
        'subtitle': 'Cancelled by client or companion',
        'count': cancelledList.length,
        'icon': Icons.cancel_rounded,
        'color': const Color(0xFFEF4444),
        'bg': const Color(0xFFFEF2F2),
        'meetups': cancelledList,
      },
      {
        'id': 'expired',
        'title': 'Auto-Expired',
        'subtitle': 'Timed out without response',
        'count': expiredList.length,
        'icon': Icons.timer_off_rounded,
        'color': const Color(0xFF64748B),
        'bg': const Color(0xFFF8FAFC),
        'meetups': expiredList,
      },
      {
        'id': 'disputed',
        'title': 'Disputed Meetups',
        'subtitle': 'Under resolution review',
        'count': disputedList.length,
        'icon': Icons.gavel_rounded,
        'color': disputedList.isNotEmpty ? const Color(0xFFDC2626) : const Color(0xFF94A3B8),
        'bg': disputedList.isNotEmpty ? const Color(0xFFFEF2F2) : const Color(0xFFF8FAFC),
        'meetups': disputedList,
      },
    ];

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppTheme.cardBorderSubtle, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 14),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppTheme.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.analytics_rounded, color: AppTheme.primary, size: 20),
                ),
                const SizedBox(width: 10),
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Meetup Breakdown & History',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                    ),
                    Text(
                      'Tap any category to view individual meetups',
                      style: TextStyle(fontSize: 11.5, color: AppTheme.textSecondary),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: AppTheme.cardBorderSubtle),

          // Accordion Item List (Only 1 item expanded at a time)
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(vertical: 8),
            itemCount: categories.length,
            separatorBuilder: (_, _) => const Divider(height: 1, indent: 20, endIndent: 20, color: AppTheme.cardBorderSubtle),
            itemBuilder: (context, index) {
              final cat = categories[index];
              final catId = cat['id'] as String;
              final isExpanded = _expandedCategory == catId;
              final Color catColor = cat['color'] as Color;
              final Color catBg = cat['bg'] as Color;
              final meetups = cat['meetups'] as List<Meetup>;
              final count = cat['count'] as int;

              final targetKey = _categoryKeys[catId] ?? GlobalKey();

              return Column(
                key: targetKey,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  InkWell(
                    onTap: () {
                      final willExpand = _expandedCategory != catId;
                      setState(() {
                        // If user clicks the already expanded category, collapse it.
                        // If they click another category, collapse previous and expand the new one.
                        if (_expandedCategory == catId) {
                          _expandedCategory = null;
                        } else {
                          _expandedCategory = catId;
                        }
                      });

                      // Smoothly auto-scroll the newly opened section into clean view
                      if (willExpand) {
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          final keyContext = targetKey.currentContext;
                          if (keyContext != null) {
                            Scrollable.ensureVisible(
                              keyContext,
                              duration: const Duration(milliseconds: 320),
                              curve: Curves.easeInOutCubic,
                              alignment: 0.1, // Bring header near top of screen
                            );
                          }
                        });
                      }
                    },
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                      child: Row(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: catBg,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: catColor.withValues(alpha: 0.25)),
                            ),
                            child: Icon(cat['icon'] as IconData, color: catColor, size: 20),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  cat['title'] as String,
                                  style: TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: isExpanded ? FontWeight.w800 : FontWeight.w700,
                                    color: isExpanded ? catColor : const Color(0xFF1E293B),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  cat['subtitle'] as String,
                                  style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: isExpanded ? catColor : catBg,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: catColor.withValues(alpha: 0.3)),
                            ),
                            child: Text(
                              '$count',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: isExpanded ? Colors.white : catColor,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          AnimatedRotation(
                            duration: const Duration(milliseconds: 200),
                            turns: isExpanded ? 0.5 : 0.0,
                            child: Icon(
                              Icons.keyboard_arrow_down_rounded,
                              color: isExpanded ? catColor : const Color(0xFF94A3B8),
                              size: 22,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Expandable Details View
                  if (isExpanded)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                      color: const Color(0xFFF8FAFC),
                      child: meetups.isEmpty
                          ? Container(
                              padding: const EdgeInsets.symmetric(vertical: 20),
                              alignment: Alignment.center,
                              child: Text(
                                'No meetups in ${cat['title']}',
                                style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
                              ),
                            )
                          : ListView.separated(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: meetups.length,
                              separatorBuilder: (_, _) => const SizedBox(height: 8),
                              itemBuilder: (context, bIdx) {
                                final b = meetups[bIdx];
                                return _buildMeetupDetailCard(b, catColor);
                              },
                            ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildMeetupDetailCard(Meetup b, Color accentColor) {
    // Format date & time nicely
    final dt = b.dateTime.toLocal();
    final dateStr = '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year} at ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.cardBorderSubtle),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 14,
                    backgroundColor: accentColor.withValues(alpha: 0.12),
                    child: Text(
                      b.clientName.isNotEmpty ? b.clientName[0].toUpperCase() : 'C',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: accentColor),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    b.clientName,
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
                  ),
                ],
              ),
              Text(
                '₹${b.totalAmount.toInt()}',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: Color(0xFF0F172A)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(Icons.category_rounded, size: 13, color: Color(0xFF64748B)),
              const SizedBox(width: 4),
              Text(
                '${b.activity} (${b.durationHours} hrs)',
                style: const TextStyle(fontSize: 12, color: Color(0xFF475569), fontWeight: FontWeight.w600),
              ),
              const Spacer(),
              const Icon(Icons.place_outlined, size: 13, color: Color(0xFF64748B)),
              const SizedBox(width: 4),
              Text(
                b.city.isNotEmpty ? b.city : 'In Person',
                style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              const Icon(Icons.calendar_today_rounded, size: 12, color: Color(0xFF94A3B8)),
              const SizedBox(width: 4),
              Text(
                dateStr,
                style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  b.status.name.toUpperCase(),
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: accentColor),
                ),
              ),
            ],
          ),
          if (b.status == MeetupStatus.cancelled) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFFECACA)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.info_outline_rounded, size: 14, color: Color(0xFFDC2626)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      () {
                        final who = b.cancelledByUserId == b.buddyId
                            ? 'Cancelled by You'
                            : 'Cancelled by ${b.clientName}';
                        String timeStr = '';
                        if (b.cancelledAt != null) {
                          final istDt = b.cancelledAt!.isUtc
                              ? b.cancelledAt!.add(const Duration(hours: 5, minutes: 30))
                              : b.cancelledAt!.toLocal();
                          final hour12 = istDt.hour == 0 ? 12 : (istDt.hour > 12 ? istDt.hour - 12 : istDt.hour);
                          final period = istDt.hour >= 12 ? 'PM' : 'AM';
                          final minStr = istDt.minute.toString().padLeft(2, '0');
                          final dayStr = istDt.day.toString().padLeft(2, '0');
                          final monStr = istDt.month.toString().padLeft(2, '0');
                          timeStr = ' at $dayStr/$monStr/${istDt.year}, $hour12:$minStr $period IST';
                        }
                        final reasonStr = b.cancellationReason.isNotEmpty ? ': ${b.cancellationReason}' : '';
                        return '$who$timeStr$reasonStr';
                      }(),
                      style: const TextStyle(fontSize: 11, color: Color(0xFF991B1B), fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          ] else if (b.cancellationReason.isNotEmpty) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: AppTheme.cardBorderSubtle),
              ),
              child: Text(
                'Note: ${b.cancellationReason}',
                style: const TextStyle(fontSize: 11, color: Color(0xFF64748B), fontStyle: FontStyle.italic),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
