import 'package:flutter/material.dart';
import '../../models/meetup.dart';
import '../../models/user_profile.dart';
import '../../services/buddy_repository.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_avatar.dart';

class ScheduleMeetupModal extends StatefulWidget {
  final UserProfile buddy;

  const ScheduleMeetupModal({super.key, required this.buddy});

  @override
  State<ScheduleMeetupModal> createState() => _ScheduleMeetupModalState();
}

class _ScheduleMeetupModalState extends State<ScheduleMeetupModal> {
  final _formKey = GlobalKey<FormState>();
  late String _selectedActivity;
  late String _selectedCity;
  DateTime _selectedDate = DateTime.now().add(const Duration(days: 1));
  TimeOfDay _selectedTime = const TimeOfDay(hour: 16, minute: 0);
  int _durationHours = 2;
  final _locationController = TextEditingController();
  final _notesController = TextEditingController();
  bool _agreedToSafety = false;
  bool _useWallet = true;
  bool _safetyError = false;
  String? _availabilityError;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _selectedActivity = widget.buddy.categories.isNotEmpty
        ? widget.buddy.categories.first
        : 'Cafe & Dining';
    _selectedCity = widget.buddy.city;
  }

  @override
  void dispose() {
    _locationController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  double get _totalPrice => widget.buddy.hourlyRate * _durationHours;

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate.isBefore(today) ? today : _selectedDate,
      firstDate: today,
      lastDate: today.add(const Duration(days: 60)),
    );
    if (picked != null) {
      setState(() {
        _selectedDate = picked;
        // If selected date is today and current time is in the past, adjust time to nearest future hour
        final isToday = picked.year == now.year && picked.month == now.month && picked.day == now.day;
        if (isToday) {
          final selectedDt = DateTime(picked.year, picked.month, picked.day, _selectedTime.hour, _selectedTime.minute);
          if (selectedDt.isBefore(now)) {
            final nextHour = now.hour + 1;
            _selectedTime = TimeOfDay(hour: nextHour > 23 ? 23 : nextHour, minute: 0);
          }
        }
      });
    }
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _selectedTime,
    );
    if (picked != null) {
      final now = DateTime.now();
      final isToday = _selectedDate.year == now.year &&
          _selectedDate.month == now.month &&
          _selectedDate.day == now.day;

      if (isToday) {
        final chosenDt = DateTime(_selectedDate.year, _selectedDate.month, _selectedDate.day, picked.hour, picked.minute);
        if (chosenDt.isBefore(now)) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Cannot select past time for today. Please pick a future time.'),
                backgroundColor: AppTheme.warning,
                behavior: SnackBarBehavior.floating,
              ),
            );
          }
          return;
        }
      }
      setState(() => _selectedTime = picked);
    }
  }

  Future<void> _confirmMeetup() async {
    if (_isSubmitting) return;
    if (!_formKey.currentState!.validate()) return;

    final now = DateTime.now();
    // Construct local IST DateTime
    final meetupDateTime = DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
      _selectedTime.hour,
      _selectedTime.minute,
    );

    if (meetupDateTime.isBefore(now)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Meetup time must be in the future.'),
          backgroundColor: AppTheme.warning,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    // 1. Check companion's available days
    final weekday = meetupDateTime.weekday; // 1=Mon..7=Sun
    if (!widget.buddy.availableDays.contains(weekday)) {
      const dayNames = {1: 'Monday', 2: 'Tuesday', 3: 'Wednesday', 4: 'Thursday', 5: 'Friday', 6: 'Saturday', 7: 'Sunday'};
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${widget.buddy.fullName} is not available on ${dayNames[weekday]}. Please pick another date.'),
          backgroundColor: AppTheme.warning,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    // 2. Check companion's working availability hours
    final meetupEndHour = _selectedTime.hour + _durationHours;
    if (_selectedTime.hour < widget.buddy.availabilityStartHour || meetupEndHour > widget.buddy.availabilityEndHour) {
      final startSuffix = widget.buddy.availabilityStartHour >= 12 ? 'PM' : 'AM';
      final startH12 = widget.buddy.availabilityStartHour == 0 ? 12 : (widget.buddy.availabilityStartHour > 12 ? widget.buddy.availabilityStartHour - 12 : widget.buddy.availabilityStartHour);
      final endSuffix = widget.buddy.availabilityEndHour >= 12 ? 'PM' : 'AM';
      final endH12 = widget.buddy.availabilityEndHour == 0 ? 12 : (widget.buddy.availabilityEndHour > 12 ? widget.buddy.availabilityEndHour - 12 : widget.buddy.availabilityEndHour);

      setState(() {
        _availabilityError = '${widget.buddy.fullName} is available between $startH12:00 $startSuffix and $endH12:00 $endSuffix. Please select within these hours.';
      });
      return;
    }
    if (_availabilityError != null) {
      setState(() => _availabilityError = null);
    }

    // 3. Check for existing meetup slots collision (confirmed or inProgress)
    final existingMeetups = BuddyRepository.instance.meetups.where((b) {
      if (b.buddyId != widget.buddy.id) return false;
      return b.status == MeetupStatus.confirmed || b.status == MeetupStatus.inProgress || b.status == MeetupStatus.pending;
    });

    final meetupEnd = meetupDateTime.add(Duration(hours: _durationHours));
    final hasConflict = existingMeetups.any((b) {
      final bStart = b.dateTime;
      final bEnd = b.dateTime.add(Duration(hours: b.durationHours));
      // Overlap condition: meetup starts before bEnd and ends after bStart
      return meetupDateTime.isBefore(bEnd) && meetupEnd.isAfter(bStart);
    });

    if (hasConflict) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${widget.buddy.fullName} already has a scheduled meetup during this time window. Please pick another slot!'),
          backgroundColor: AppTheme.warning,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    if (!_agreedToSafety) {
      setState(() => _safetyError = true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please acknowledge and agree to meet only in safe public locations.'),
          backgroundColor: AppTheme.warning,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    } else {
      if (_safetyError) setState(() => _safetyError = false);
    }

    final currentUser = BuddyRepository.instance.currentUser;
    final wallet = BuddyRepository.instance.availableWalletBalance;
    final walletUsed = _useWallet ? (wallet >= _totalPrice ? _totalPrice : wallet) : 0.0;
    final remainingToPay = (_totalPrice - walletUsed).clamp(0.0, double.infinity);

    if (remainingToPay > 0 && mounted) {
      // TODO: Hook Cashfree Payment Gateway here for `remainingToPay`
      // For now, proceed with split payment (walletUsed + remainingToPay via UPI/Card)
    }

    setState(() => _isSubmitting = true);

    await BuddyRepository.instance.createMeetup(
      buddy: widget.buddy,
      activity: _selectedActivity,
      city: _selectedCity,
      dateTime: meetupDateTime,
      durationHours: _durationHours,
      meetingLocation: _locationController.text.trim(),
      notes: _notesController.text.trim(),
    );

    if (!mounted) return;
    setState(() => _isSubmitting = false);
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
      ),
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.92,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Drag handle & Top Header
          Padding(
            padding: const EdgeInsets.only(left: 24, right: 24, top: 16, bottom: 8),
            child: Column(
              children: [
                Center(
                  child: Container(
                    width: 50,
                    height: 5,
                    decoration: BoxDecoration(
                      color: AppTheme.cardBorder,
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    AppAvatar(
                      avatarUrl: widget.buddy.avatarUrl,
                      name: widget.buddy.fullName,
                      radius: 24,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Meetup with ${widget.buddy.fullName}',
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            '₹${widget.buddy.hourlyRate.toInt()}/hr • ${widget.buddy.city}',
                            style: const TextStyle(fontSize: 13, color: AppTheme.textSecondary, fontWeight: FontWeight.w500),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, color: AppTheme.textMuted),
                      onPressed: () => Navigator.of(context).pop(),
                      tooltip: 'Close',
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: AppTheme.cardBorder),

          // Scrollable Form Body
          Flexible(
            child: Form(
              key: _formKey,
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Companion Availability Card & Free Slots Visualizer
                    _buildCompanionAvailabilityCard(),
                    const SizedBox(height: 16),
                    const Text('Select Activity', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      value: _selectedActivity,
                      decoration: const InputDecoration(prefixIcon: Icon(Icons.sports_bar_outlined, color: AppTheme.primary)),
                      items: widget.buddy.categories
                          .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                          .toList(),
                      onChanged: (val) {
                        if (val != null) setState(() => _selectedActivity = val);
                      },
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _pickDate,
                            icon: const Icon(Icons.calendar_today_rounded, size: 16, color: AppTheme.primary),
                            label: Text(
                              '${_selectedDate.day}/${_selectedDate.month}/${_selectedDate.year}',
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _pickTime,
                            icon: const Icon(Icons.schedule_rounded, size: 16, color: AppTheme.secondary),
                            label: Text(
                              _selectedTime.format(context),
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (_availabilityError != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF3C7),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFF59E0B)),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.warning_amber_rounded, color: Color(0xFFD97706), size: 18),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _availabilityError!,
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF92400E)),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Hangout Duration:', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                        Container(
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                            children: [
                              IconButton(
                                icon: const Icon(Icons.remove_circle_outline_rounded, size: 20),
                                onPressed: _durationHours > 1
                                    ? () => setState(() => _durationHours--)
                                    : null,
                              ),
                              Text(
                                '$_durationHours hours',
                                style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
                              ),
                              IconButton(
                                icon: const Icon(Icons.add_circle_outline_rounded, size: 20),
                                onPressed: _durationHours < 12
                                    ? () => setState(() => _durationHours++)
                                    : null,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _locationController,
                      decoration: const InputDecoration(
                        labelText: 'Public Meeting Venue *',
                        hintText: 'e.g., Starbucks, Phoenix Marketcity, India Gate',
                        prefixIcon: Icon(Icons.place_rounded, color: AppTheme.primary),
                      ),
                      validator: (v) => (v == null || v.trim().isEmpty) ? 'Please specify a public venue' : null,
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _notesController,
                      decoration: const InputDecoration(
                        labelText: 'Additional Note (Optional)',
                        hintText: 'Any special requests, meetup preferences, or details for your buddy...',
                      ),
                    ),
                    const SizedBox(height: 16),
                    InkWell(
                      onTap: () {
                        setState(() {
                          _agreedToSafety = !_agreedToSafety;
                          if (_agreedToSafety) _safetyError = false;
                        });
                      },
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: _safetyError
                              ? Colors.red.shade50
                              : AppTheme.primary.withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: _safetyError ? Colors.red.shade400 : Colors.transparent,
                            width: 1.5,
                          ),
                        ),
                        child: Row(
                          children: [
                            Checkbox.adaptive(
                              value: _agreedToSafety,
                              activeColor: AppTheme.primary,
                              onChanged: (v) {
                                setState(() {
                                  _agreedToSafety = v ?? false;
                                  if (_agreedToSafety) _safetyError = false;
                                });
                              },
                            ),
                            const Expanded(
                              child: Text(
                                'I agree to meet only in safe public locations and uphold the Buddy Zero-Harassment Code. *',
                                style: TextStyle(fontSize: 12, color: AppTheme.textPrimary, height: 1.3, fontWeight: FontWeight.w600),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (_safetyError) ...[
                      const SizedBox(height: 6),
                      Padding(
                        padding: const EdgeInsets.only(left: 12),
                        child: Text(
                          'Please acknowledge and check this safety agreement to proceed.',
                          style: TextStyle(
                            color: Colors.red.shade700,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    // Price Summary
                    Builder(
                      builder: (context) {
                        final currentUser = BuddyRepository.instance.currentUser;
                        final rawWallet = currentUser?.walletBalance ?? 0.0;
                        final wallet = BuddyRepository.instance.availableWalletBalance;
                        final walletUsed = _useWallet ? (wallet >= _totalPrice ? _totalPrice : wallet) : 0.0;
                        final remainingToPay = (_totalPrice - walletUsed).clamp(0.0, double.infinity);

                        return Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: AppTheme.cardBorder),
                          ),
                          child: Column(
                            children: [
                              if (rawWallet > 0 && wallet <= 0) ...[
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    const Text(
                                      'Wallet Balance',
                                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppTheme.textSecondary),
                                    ),
                                    Text(
                                      '₹0 available (₹${rawWallet.toStringAsFixed(0)} held for pending)',
                                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.orange.shade700),
                                    ),
                                  ],
                                ),
                                const Divider(height: 16),
                              ],
                              if (wallet > 0) ...[
                                InkWell(
                                  onTap: () => setState(() => _useWallet = !_useWallet),
                                  borderRadius: BorderRadius.circular(10),
                                  child: Row(
                                    children: [
                                      SizedBox(
                                        width: 24,
                                        height: 24,
                                        child: Checkbox(
                                          value: _useWallet,
                                          onChanged: (v) => setState(() => _useWallet = v ?? true),
                                          activeColor: AppTheme.primary,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          'Use Wallet Balance (₹${wallet.toStringAsFixed(2)} available)',
                                          style: const TextStyle(fontSize: 12.5, color: AppTheme.textPrimary, fontWeight: FontWeight.w600),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 8),
                              ],
                              if (walletUsed > 0) ...[
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    const Text('Wallet Applied:', style: TextStyle(fontSize: 12, color: AppTheme.textSecondary)),
                                    Text('- ₹${walletUsed.toStringAsFixed(2)}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppTheme.success)),
                                  ],
                                ),
                                const SizedBox(height: 4),
                              ],
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    remainingToPay > 0 ? 'Pay via UPI / Card:' : 'Paid via Wallet:',
                                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
                                  ),
                                  Text(
                                    remainingToPay > 0 ? '₹${remainingToPay.toStringAsFixed(2)}' : '₹0',
                                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: AppTheme.primary),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  const Icon(Icons.shield_outlined, size: 13, color: Color(0xFF16A34A)),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: Text(
                                      'Escrow hold: only released to companion after End PIN confirmation.',
                                      style: const TextStyle(fontSize: 11, color: Color(0xFF475569)),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Pinned Bottom Action Bar (Always visible on all screens and viewports)
          Container(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 12,
              bottom: MediaQuery.of(context).viewInsets.bottom + 16,
            ),
            decoration: BoxDecoration(
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.06),
                  offset: const Offset(0, -3),
                  blurRadius: 10,
                ),
              ],
              border: const Border(top: BorderSide(color: AppTheme.cardBorder)),
            ),
            child: SafeArea(
              top: false,
              child: Row(
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'Total Escrow',
                        style: TextStyle(fontSize: 11.5, color: AppTheme.textSecondary, fontWeight: FontWeight.w600),
                      ),
                      Text(
                        '₹${_totalPrice.toStringAsFixed(2)}',
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                          color: AppTheme.primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: AppTheme.primaryGradient,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: AppTheme.primary.withValues(alpha: 0.35),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: ElevatedButton(
                        onPressed: _isSubmitting ? null : _confirmMeetup,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.transparent,
                          shadowColor: Colors.transparent,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        ),
                        child: _isSubmitting
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                              )
                            : const Text(
                                'Request Meetup',
                                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                              ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCompanionAvailabilityCard() {
    final startH = widget.buddy.availabilityStartHour;
    final endH = widget.buddy.availabilityEndHour;

    final startSuffix = startH >= 12 ? 'PM' : 'AM';
    final startH12 = startH == 0 ? 12 : (startH > 12 ? startH - 12 : startH);
    final endSuffix = endH >= 12 ? 'PM' : 'AM';
    final endH12 = endH == 0 ? 12 : (endH > 12 ? endH - 12 : endH);

    // Find any existing confirmed/pending meetups for this companion on the selected date
    final existingMeetupsForDay = BuddyRepository.instance.meetups.where((b) {
      if (b.buddyId != widget.buddy.id) return false;
      if (b.status != MeetupStatus.confirmed && b.status != MeetupStatus.inProgress && b.status != MeetupStatus.pending) return false;
      return b.dateTime.year == _selectedDate.year &&
          b.dateTime.month == _selectedDate.month &&
          b.dateTime.day == _selectedDate.day;
    }).toList();

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF0FDF4),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFBBF7D0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.access_time_filled_rounded, size: 16, color: Color(0xFF15803D)),
              const SizedBox(width: 6),
              Text(
                'Available: $startH12:00 $startSuffix – $endH12:00 $endSuffix',
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: Color(0xFF166534)),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFFDCFCE7),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text(
                  'Verified Hours',
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF15803D)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${widget.buddy.fullName.split(' ').first} typically accepts meetups during these hours.',
            style: const TextStyle(fontSize: 11.5, color: Color(0xFF15803D)),
          ),
          if (existingMeetupsForDay.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF3C7),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFFDE68A)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.event_busy_rounded, size: 14, color: Color(0xFFD97706)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Busy slots on this date: ${existingMeetupsForDay.map((b) => '${b.dateTime.hour.toString().padLeft(2, '0')}:${b.dateTime.minute.toString().padLeft(2, '0')} (${b.durationHours}h)').join(', ')}',
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF92400E)),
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
}
