import 'package:flutter/material.dart';
import '../../data/app_data.dart';
import '../../models/booking.dart';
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
  bool _isSaving = false;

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
  }

  @override
  void dispose() {
    _rateController.dispose();
    _upiController.dispose();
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
        title: const Text('Earn as a Buddy'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: ListenableBuilder(
        listenable: BuddyRepository.instance,
        builder: (context, _) {
          final allBookings = BuddyRepository.instance.bookings;
          final currentUid = widget.profile.id;

          // Filter bookings received where current user is the buddy (User 2)
          final buddyBookings = allBookings.where((b) => b.buddyId == currentUid).toList();

          // Aggregate stats
          final totalReceived = buddyBookings.length;
          final completedBookings = buddyBookings.where((b) => b.status == BookingStatus.completed).toList();
          final cancelledBookings = buddyBookings.where((b) => b.status == BookingStatus.cancelled).toList();
          final expiredBookings = buddyBookings.where((b) => b.status == BookingStatus.expired).toList();
          final disputedBookings = buddyBookings.where((b) => b.status == BookingStatus.disputed).toList();
          final pendingBookings = buddyBookings.where((b) => b.status == BookingStatus.pending).toList();
          final confirmedBookings = buddyBookings.where((b) => b.status == BookingStatus.confirmed || b.status == BookingStatus.inProgress).toList();

          // Calculate Total Net Earnings from completed sessions:
          // Gross - 10% platform - 2% gateway - ₹2 UPI - penaltyRecovered
          double totalNetEarnings = 0.0;
          for (final b in completedBookings) {
            final platformFee = (b.totalAmount * 0.10).roundToDouble();
            final gatewayFee = (b.totalAmount * 0.02).roundToDouble();
            const upiFee = 2.0;
            final preliminaryNet = (b.totalAmount - platformFee - gatewayFee - upiFee).clamp(0.0, double.infinity);
            final net = (preliminaryNet - b.penaltyRecovered).clamp(0.0, double.infinity);
            totalNetEarnings += net;
          }

          // Disputed Amount (funds currently locked in dispute for this buddy)
          double totalDisputedAmount = 0.0;
          for (final b in disputedBookings) {
            totalDisputedAmount += b.totalAmount;
          }

          // Pending / In-Escrow Potential Earnings from confirmed/inProgress sessions
          double totalInEscrowEarnings = 0.0;
          for (final b in confirmedBookings) {
            final platformFee = (b.totalAmount * 0.10).roundToDouble();
            final gatewayFee = (b.totalAmount * 0.02).roundToDouble();
            const upiFee = 2.0;
            totalInEscrowEarnings += (b.totalAmount - platformFee - gatewayFee - upiFee).clamp(0.0, double.infinity);
          }

          final outstandingPenaltyDebt = BuddyRepository.instance.currentUser?.penaltyDebt ?? widget.profile.penaltyDebt;

          return SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 620),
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
                              'Track your earnings, booking requests, settlements, and manage your companion listing.',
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

                      // Booking Statistics Grid (Received, Completed, Cancelled, Expired, Disputed, Pending)
                      _buildBookingStatsGrid(
                        totalReceived: totalReceived,
                        completed: completedBookings.length,
                        cancelled: cancelledBookings.length,
                        expired: expiredBookings.length,
                        disputed: disputedBookings.length,
                        pending: pendingBookings.length,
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
                                  labelText: 'Hourly Rate (₹)',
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
                                  labelText: 'UPI ID / VPA',
                                  prefixIcon: Icon(Icons.account_balance_wallet_outlined, size: 20),
                                  hintText: 'e.g. yourname@okhdfcbank or 9876543210@upi',
                                  helperText: 'Your earnings are automatically disbursed here after every completed session.',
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
                                'Select Activities You Offer *',
                                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 4),
                              const Text(
                                'Choose one or more activities you are comfortable providing:',
                                style: TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
                              ),
                              const SizedBox(height: 12),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: AppData.categories.map((cat) {
                                  final isSelected = _selectedCategories.contains(cat.name);
                                  return FilterChip(
                                    label: Text(cat.name),
                                    selected: isSelected,
                                    onSelected: (sel) {
                                      setState(() {
                                        if (sel) {
                                          _selectedCategories.add(cat.name);
                                        } else {
                                          _selectedCategories.remove(cat.name);
                                        }
                                      });
                                    },
                                    selectedColor: AppTheme.primary.withValues(alpha: 0.18),
                                    checkmarkColor: AppTheme.primary,
                                  );
                                }).toList(),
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

  Widget _buildBookingStatsGrid({
    required int totalReceived,
    required int completed,
    required int cancelled,
    required int expired,
    required int disputed,
    required int pending,
  }) {
    return Container(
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
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Row(
                children: [
                  Icon(Icons.analytics_rounded, color: AppTheme.primary, size: 20),
                  SizedBox(width: 8),
                  Text(
                    'Booking Breakdown & History',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppTheme.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'Total: $totalReceived',
                  style: const TextStyle(color: AppTheme.primary, fontSize: 12, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // 2x3 Grid of Booking Metrics
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: 1.15,
            children: [
              _buildStatTile(
                label: 'Total Received',
                value: '$totalReceived',
                icon: Icons.inbox_rounded,
                color: const Color(0xFF3B82F6),
              ),
              _buildStatTile(
                label: 'Completed',
                value: '$completed',
                icon: Icons.check_circle_rounded,
                color: const Color(0xFF10B981),
              ),
              _buildStatTile(
                label: 'Pending',
                value: '$pending',
                icon: Icons.hourglass_top_rounded,
                color: const Color(0xFFF59E0B),
              ),
              _buildStatTile(
                label: 'Cancelled',
                value: '$cancelled',
                icon: Icons.cancel_rounded,
                color: const Color(0xFFEF4444),
              ),
              _buildStatTile(
                label: 'Auto-Expired',
                value: '$expired',
                icon: Icons.timer_off_rounded,
                color: const Color(0xFF6B7280),
              ),
              _buildStatTile(
                label: 'Disputed',
                value: '$disputed',
                icon: Icons.gavel_rounded,
                color: disputed > 0 ? const Color(0xFFDC2626) : const Color(0xFF9CA3AF),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatTile({
    required String label,
    required String value,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w900,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: Color(0xFF64748B),
            ),
          ),
        ],
      ),
    );
  }
}
