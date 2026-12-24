import 'dart:async';
import 'package:flutter/material.dart';
import '../../data/india_location_data.dart';
import '../../data/app_data.dart';
import '../../models/user_profile.dart';
import '../../services/buddy_repository.dart';
import '../../services/notification_service.dart';
import '../../theme/app_theme.dart';
import '../auth/google_auth_dialog.dart';
import '../meetup/schedule_meetup_modal.dart';
import '../calculator/earnings_calculator_screen.dart';
import '../explore/buddy_detail_screen.dart';
import '../plans/membership_plans_screen.dart';
import '../profile/profile_tab_screen.dart';
import '../../widgets/plan_required_dialog.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _currentTab = 0;
  String? _selectedState;
  String _selectedCity = 'All India';
  Set<String> _selectedCategories = {};
  String? _selectedGender; // 'Male', 'Female', or null for all
  RangeValues? _selectedAgeRange; // Min & Max age filter (e.g. 18 to 45)
  double? _maxPrice;
  String _sortBy = 'recommended';
  final TextEditingController _searchController = TextEditingController();

  final ScrollController _exploreScrollController = ScrollController();
  Timer? _presenceTimer;
  final ScrollController _earningsScrollController = ScrollController();
  final ScrollController _plansScrollController = ScrollController();
  final ScrollController _profileScrollController = ScrollController();

  ScrollController _getScrollControllerForTab(int tabIndex) {
    switch (tabIndex) {
      case 0:
        return _exploreScrollController;
      case 1:
        return _earningsScrollController;
      case 2:
        return _plansScrollController;
      case 3:
      default:
        return _profileScrollController;
    }
  }

  void _scrollToTopOfTab(int tabIndex) {
    final controller = _getScrollControllerForTab(tabIndex);
    if (controller.hasClients) {
      controller.animateTo(
        0,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }
  }

  void _showNotificationCenterModal(BuildContext context) {
    final currentUserId = BuddyRepository.instance.currentUser?.id;
    if (currentUserId != null) {
      NotificationService.instance.syncRemoteNotifications(currentUserId);
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          height: MediaQuery.of(ctx).size.height * 0.75,
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 12),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.notifications_active_rounded, color: AppTheme.primary, size: 22),
                        SizedBox(width: 8),
                        Text(
                          'Notifications',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                        ),
                      ],
                    ),
                    if (currentUserId != null)
                      TextButton(
                        onPressed: () {
                          NotificationService.instance.markAllAsRead(currentUserId);
                        },
                        child: const Text('Mark all as read', style: TextStyle(fontSize: 12)),
                      ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListenableBuilder(
                  listenable: NotificationService.instance,
                  builder: (context, _) {
                    final notifs = List.of(NotificationService.instance.notifications)
                      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
                    if (notifs.isEmpty) {
                      return const Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.notifications_none_rounded, size: 54, color: AppTheme.textMuted),
                            SizedBox(height: 12),
                            Text(
                              'No Notifications Yet',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                            ),
                            SizedBox(height: 6),
                            Text(
                              'Meetup requests, acceptances, and status alerts will appear here.',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
                            ),
                          ],
                        ),
                      );
                    }

                    return ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: notifs.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (context, idx) {
                        final n = notifs[idx];
                        Color iconColor = AppTheme.primary;
                        IconData iconData = Icons.notifications_rounded;

                        if (n.type == 'meetup_request') {
                          iconColor = const Color(0xFFD97706);
                          iconData = Icons.event_available_rounded;
                        } else if (n.type == 'meetup_accepted' || n.type == 'meetup_ended') {
                          iconColor = AppTheme.success;
                          iconData = Icons.check_circle_rounded;
                        } else if (n.type == 'meetup_declined' || n.type == 'meetup_cancelled' || n.type == 'dispute') {
                          iconColor = Colors.red;
                          iconData = Icons.event_busy_rounded;
                        } else if (n.type == 'meetup_started') {
                          iconColor = const Color(0xFF4F46E5);
                          iconData = Icons.timer_rounded;
                        }

                        return InkWell(
                          onTap: () {
                            if (currentUserId != null && !n.isRead) {
                              NotificationService.instance.markAsRead(n.id, currentUserId);
                            }
                          },
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: n.isRead ? const Color(0xFFF8FAFC) : const Color(0xFFEFF6FF),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: n.isRead ? AppTheme.cardBorderSubtle : const Color(0xFFBFDBFE),
                              ),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: iconColor.withOpacity(0.12),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(iconData, color: iconColor, size: 20),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        crossAxisAlignment: CrossAxisAlignment.center,
                                        children: [
                                          Expanded(
                                            child: Text(
                                              n.title,
                                              style: TextStyle(
                                                fontWeight: n.isRead ? FontWeight.w600 : FontWeight.bold,
                                                fontSize: 13.5,
                                                color: AppTheme.textPrimary,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Text(
                                            () {
                                              final istDt = n.createdAt.isUtc
                                                  ? n.createdAt.add(const Duration(hours: 5, minutes: 30))
                                                  : n.createdAt.toLocal();
                                              final dd = istDt.day.toString().padLeft(2, '0');
                                              final mm = istDt.month.toString().padLeft(2, '0');
                                              final yy = (istDt.year % 100).toString().padLeft(2, '0');
                                              final hh = istDt.hour.toString().padLeft(2, '0');
                                              final min = istDt.minute.toString().padLeft(2, '0');
                                              return '$dd/$mm/$yy $hh:$min IST';
                                            }(),
                                            style: const TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.w500,
                                              color: AppTheme.textMuted,
                                            ),
                                          ),
                                          if (!n.isRead) ...[
                                            const SizedBox(width: 6),
                                            Container(
                                              width: 8,
                                              height: 8,
                                              decoration: const BoxDecoration(
                                                color: AppTheme.primary,
                                                shape: BoxShape.circle,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        n.message,
                                        style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary, height: 1.3),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    _exploreScrollController.dispose();
    _presenceTimer?.cancel();
    _earningsScrollController.dispose();
    _plansScrollController.dispose();
    _profileScrollController.dispose();
    super.dispose();
  }

  bool get _hasActiveFilters =>
      (_selectedState != null && _selectedState != 'All States') ||
      (_selectedCity != 'All India' && _selectedCity.isNotEmpty) ||
      _selectedCategories.isNotEmpty ||
      _selectedGender != null ||
      _selectedAgeRange != null ||
      _maxPrice != null;

  void _openAdvancedFilterDialog() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        String? tempState = _selectedState ?? 'All States';
        String tempCity = _selectedCity;
        Set<String> tempCategories = Set<String>.from(_selectedCategories);
        String? tempGender = _selectedGender;
        RangeValues? tempAgeRange = _selectedAgeRange;
        double? tempMaxPrice = _maxPrice;
    String tempSortBy = _sortBy;

        return StatefulBuilder(
          builder: (context, setModalState) {
            final availableCities = (tempState != null && tempState != 'All States' && indiaStatesAndDistricts.containsKey(tempState))
                ? ['All Cities in State', ...indiaStatesAndDistricts[tempState]!]
                : ['All India', ...AppData.popularCities.where((c) => c != 'All India')];

            return Container(
              height: MediaQuery.of(context).size.height * 0.82,
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              ),
              padding: EdgeInsets.fromLTRB(MediaQuery.sizeOf(context).width < 600 ? 14 : 24, 16, MediaQuery.sizeOf(context).width < 600 ? 14 : 24, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 44,
                      height: 5,
                      decoration: BoxDecoration(
                        color: Colors.grey.shade300,
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.tune_rounded, color: AppTheme.primary, size: 22),
                          SizedBox(width: 8),
                          Text(
                            'Filter Companions',
                            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                      TextButton(
                        onPressed: () {
                          setModalState(() {
                            tempState = 'All States';
                            tempCity = 'All India';
                            tempCategories.clear();
                            tempMaxPrice = null;
                          });
                        },
                        child: const Text('Reset All', style: TextStyle(color: AppTheme.textMuted, fontSize: 13)),
                      ),
                    ],
                  ),
                  const Divider(height: 24),
                  Expanded(
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // 1. State Filter
                          const Text(
                            'State / Union Territory',
                            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                          ),
                          const SizedBox(height: 8),
                          DropdownButtonFormField<String>(
                            value: tempState,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              prefixIcon: Icon(Icons.map_outlined),
                              contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            ),
                            items: ['All States', ...indiaStatesAndDistricts.keys].map((st) {
                              return DropdownMenuItem(value: st, child: Text(st, overflow: TextOverflow.ellipsis));
                            }).toList(),
                            onChanged: (val) {
                              if (val != null) {
                                setModalState(() {
                                  tempState = val;
                                  if (val == 'All States') {
                                    tempCity = 'All India';
                                  } else {
                                    tempCity = 'All Cities in State';
                                  }
                                });
                              }
                            },
                          ),
                          const SizedBox(height: 18),

                          // 2. City Filter
                          const Text(
                            'City / District',
                            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                          ),
                          const SizedBox(height: 8),
                          DropdownButtonFormField<String>(
                            value: availableCities.contains(tempCity) ? tempCity : availableCities.first,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              prefixIcon: Icon(Icons.location_city_rounded),
                              contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            ),
                            items: availableCities.map((ct) {
                              return DropdownMenuItem(value: ct, child: Text(ct, overflow: TextOverflow.ellipsis));
                            }).toList(),
                            onChanged: (val) {
                              if (val != null) {
                                setModalState(() => tempCity = val);
                              }
                            },
                          ),
                          const SizedBox(height: 18),

                          // 3. Category Filter (Multiselect, 2-column aligned grid)
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'Activity Category',
                                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                              ),
                              if (tempCategories.isNotEmpty)
                                GestureDetector(
                                  onTap: () => setModalState(() => tempCategories.clear()),
                                  child: const Text(
                                    'Clear',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.primary,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Builder(
                            builder: (context) {
                              final allItems = ['All Activities', ...AppData.categories.map((c) => c.name)];
                              return GridView.builder(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                itemCount: allItems.length,
                                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: 2,
                                  mainAxisSpacing: 8,
                                  crossAxisSpacing: 8,
                                  childAspectRatio: 3.6,
                                ),
                                itemBuilder: (context, idx) {
                                  final label = allItems[idx];
                                  final isAll = idx == 0;
                                  final isSel = isAll ? tempCategories.isEmpty : tempCategories.contains(label);
                                  return InkWell(
                                    onTap: () {
                                      setModalState(() {
                                        if (isAll) {
                                          tempCategories.clear();
                                        } else if (tempCategories.contains(label)) {
                                          tempCategories.remove(label);
                                        } else {
                                          tempCategories.add(label);
                                        }
                                      });
                                    },
                                    borderRadius: BorderRadius.circular(10),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10),
                                      decoration: BoxDecoration(
                                        color: isSel ? AppTheme.secondary.withValues(alpha: 0.16) : Colors.white,
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: isSel ? AppTheme.secondary : AppTheme.cardBorder,
                                          width: 1.2,
                                        ),
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(
                                            isSel ? Icons.check_circle_rounded : Icons.circle_outlined,
                                            size: 15,
                                            color: isSel ? AppTheme.secondary : AppTheme.textMuted,
                                          ),
                                          const SizedBox(width: 6),
                                          Expanded(
                                            child: FittedBox(
                                              fit: BoxFit.scaleDown,
                                              alignment: Alignment.centerLeft,
                                              child: Text(
                                                label,
                                                maxLines: 1,
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: isSel ? FontWeight.w700 : FontWeight.w600,
                                                  color: isSel ? AppTheme.secondary : AppTheme.textPrimary,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              );
                            },
                          ),
                          const SizedBox(height: 20),

                          // Sort By
                          const Text(
                            'Sort By',
                            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: ChoiceChip(
                                  label: const Center(child: Text('Recommended', style: TextStyle(fontSize: 11.5))),
                                  selected: tempSortBy == 'recommended',
                                  showCheckmark: false,
                                  onSelected: (_) => setModalState(() => tempSortBy = 'recommended'),
                                  selectedColor: AppTheme.primary.withValues(alpha: 0.18),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: ChoiceChip(
                                  label: const Center(child: Text('Price: Low', style: TextStyle(fontSize: 11.5))),
                                  selected: tempSortBy == 'price_low',
                                  showCheckmark: false,
                                  onSelected: (_) => setModalState(() => tempSortBy = 'price_low'),
                                  selectedColor: AppTheme.primary.withValues(alpha: 0.18),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: ChoiceChip(
                                  label: const Center(child: Text('Top Rated', style: TextStyle(fontSize: 11.5))),
                                  selected: tempSortBy == 'highest_rated',
                                  showCheckmark: false,
                                  onSelected: (_) => setModalState(() => tempSortBy = 'highest_rated'),
                                  selectedColor: AppTheme.primary.withValues(alpha: 0.18),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 20),

                          // 4. Gender Filter (Single row: Everyone, Females, Males)
                          const Text(
                            'Gender Preference',
                            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: FilterChip(
                                  label: const Center(child: Text('Everyone', style: TextStyle(fontSize: 12))),
                                  selected: tempGender == null,
                                  showCheckmark: false,
                                  onSelected: (_) => setModalState(() => tempGender = null),
                                  selectedColor: AppTheme.primary.withValues(alpha: 0.18),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: FilterChip(
                                  avatar: const Icon(Icons.female_rounded, size: 15, color: Color(0xFFDB2777)),
                                  label: const Text('Females', style: TextStyle(fontSize: 12)),
                                  selected: tempGender == 'Female',
                                  showCheckmark: false,
                                  onSelected: (sel) => setModalState(() => tempGender = sel ? 'Female' : null),
                                  selectedColor: const Color(0xFFFCE7F3),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: FilterChip(
                                  avatar: const Icon(Icons.male_rounded, size: 15, color: Color(0xFF2563EB)),
                                  label: const Text('Males', style: TextStyle(fontSize: 12)),
                                  selected: tempGender == 'Male',
                                  showCheckmark: false,
                                  onSelected: (sel) => setModalState(() => tempGender = sel ? 'Male' : null),
                                  selectedColor: const Color(0xFFDBEAFE),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 20),

                          // 5. Age Range Filter (Min & Max Age)
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Companion Age Range', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                              Text(
                                tempAgeRange != null
                                    ? '${tempAgeRange!.start.round()} – ${tempAgeRange!.end.round()} yrs'
                                    : 'Any Age (18–65)',
                                style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.primary),
                              ),
                            ],
                          ),
                          RangeSlider(
                            values: tempAgeRange ?? const RangeValues(18, 65),
                            min: 18,
                            max: 65,
                            divisions: 47,
                            labels: RangeLabels(
                              '${(tempAgeRange ?? const RangeValues(18, 65)).start.round()}',
                              '${(tempAgeRange ?? const RangeValues(18, 65)).end.round()}',
                            ),
                            activeColor: AppTheme.primary,
                            onChanged: (values) {
                              setModalState(() {
                                if (values.start == 18 && values.end == 65) {
                                  tempAgeRange = null;
                                } else {
                                  tempAgeRange = values;
                                }
                              });
                            },
                          ),
                          const SizedBox(height: 18),

                          // 6. Max Hourly Rate
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Max Hourly Rate', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                              Text(
                                tempMaxPrice != null ? '₹ ${tempMaxPrice!.round()}/hr' : 'Any Rate',
                                style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.primary),
                              ),
                            ],
                          ),
                          Slider(
                            value: tempMaxPrice ?? 1500,
                            min: 199,
                            max: 1500,
                            divisions: 13,
                            label: '₹ ${(tempMaxPrice ?? 1500).round()}',
                            activeColor: AppTheme.primary,
                            onChanged: (val) {
                              setModalState(() => tempMaxPrice = val == 1500 ? null : val);
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.of(context).pop(),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          ),
                          child: const Text('Cancel'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: ElevatedButton(
                          onPressed: () {
                            setState(() {
                              _selectedState = tempState;
                              if (tempCity == 'All Cities in State' || tempCity == 'All India') {
                                _selectedCity = 'All India';
                              } else {
                                _selectedCity = tempCity;
                              }
                              _selectedCategories = tempCategories;
                              _selectedGender = tempGender;
                              _selectedAgeRange = tempAgeRange;
                              _maxPrice = tempMaxPrice;
                              _sortBy = tempSortBy;
                            });
                            Navigator.of(context).pop();
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.primary,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          ),
                          child: const Text('Apply Filters', style: TextStyle(fontWeight: FontWeight.bold)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _openBuddyDetail(UserProfile buddy) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (context) => BuddyDetailScreen(buddy: buddy)),
    );
  }

  void _openMeetupDirect(UserProfile buddy) {
    final repo = BuddyRepository.instance;
    if (!repo.isAuthenticated) {
      showDialog(
        context: context,
        builder: (context) => const GoogleAuthDialog(),
      );
      return;
    }

    // Guard: Prevent scheduling with yourself
    if (repo.currentUser?.id == buddy.id) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('You cannot book your own buddy profile.'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    // Guard: Plan check - user must have an active plan to book
    if (!repo.canRequestMeetups) {
      showDialog(
        context: context,
        builder: (context) => PlanRequiredDialog(
          buddyName: buddy.fullName,
          onNavigateToPlansTab: () {
            setState(() => _currentTab = 2); // Switch to Plans tab with full header & footer
          },
        ),
      );
      return;
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => ScheduleMeetupModal(buddy: buddy),
    ).then((booked) {
      if (booked == true && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: AppTheme.success,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            content: const Row(
              children: [
                Icon(Icons.schedule_rounded, color: Colors.white),
                SizedBox(width: 10),
                Expanded(
                  child: Text('Meetup request sent! Awaiting buddy confirmation in "My Meetups".'),
                ),
              ],
            ),
          ),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final repo = BuddyRepository.instance;

    return ListenableBuilder(
      listenable: repo,
      builder: (context, _) {
        if (repo.activeHomeTabIndex != _currentTab) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              setState(() => _currentTab = repo.activeHomeTabIndex);
              _scrollToTopOfTab(repo.activeHomeTabIndex);
            }
          });
        }

        return Scaffold(
          backgroundColor: AppTheme.bgLight,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(68),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.95),
            border: Border(
              bottom: BorderSide(color: AppTheme.cardBorderSubtle, width: 1.2),
            ),
          ),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              child: Row(
                children: [
                  // App Brand Logo with Gradient
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.asset(
                      'assets/app_icon.png',
                      width: 40,
                      height: 40,
                      fit: BoxFit.cover,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Row(
                        children: [
                          Text(
                            'Buddy',
                            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              fontSize: 22,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -0.6,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: AppTheme.primary.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              () {
                                final plan = (repo.currentUser?.activePlanId ?? 'starter').toLowerCase();
                                if (plan == 'star_member') return 'STAR';
                                return plan.toUpperCase();
                              }(),
                              style: const TextStyle(
                                color: AppTheme.primary,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const Text(
                        'Pan-India Companionship',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.textMuted,
                        ),
                      ),
                    ],
                  ),
                  const Spacer(),
                  // Notification Center Bell with live unread badge
                  ListenableBuilder(
                    listenable: NotificationService.instance,
                    builder: (context, _) {
                      final unread = NotificationService.instance.unreadCount;
                      return InkResponse(
                        onTap: () => _showNotificationCenterModal(context),
                        radius: 24,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            const Padding(
                              padding: EdgeInsets.all(8.0),
                              child: Icon(Icons.notifications_outlined, color: AppTheme.textPrimary, size: 24),
                            ),
                            if (unread > 0)
                              Positioned(
                                top: 4,
                                right: 4,
                                child: IgnorePointer(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                                    decoration: const BoxDecoration(
                                      color: Colors.red,
                                      shape: BoxShape.circle,
                                    ),
                                    constraints: const BoxConstraints(
                                      minWidth: 18,
                                      minHeight: 18,
                                    ),
                                    child: Center(
                                      child: Text(
                                        unread > 9 ? '9+' : '$unread',
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.bold,
                                          height: 1.1,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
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
      ),
      body: IndexedStack(
        index: _currentTab,
        children: [
          _buildExploreTab(repo),
          EarningsCalculatorScreen(scrollController: _earningsScrollController),
          MembershipPlansScreen(scrollController: _plansScrollController),
          ProfileTabScreen(scrollController: _profileScrollController),
        ],
      ),
      // Modern Floating Glass Navigation Bar
      bottomNavigationBar: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: AppTheme.cardBorderSubtle, width: 1.2)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 20,
              offset: const Offset(0, -6),
            ),
          ],
        ),
        child: SafeArea(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _buildNavButton(0, Icons.explore_outlined, Icons.explore_rounded, 'Explore'),
              _buildNavButton(1, Icons.auto_graph_outlined, Icons.auto_graph_rounded, 'Earnings'),
              _buildNavButton(2, Icons.workspace_premium_outlined, Icons.workspace_premium_rounded, 'Plans'),
              _buildNavButton(3, Icons.person_outline_rounded, Icons.person_rounded, 'Profile'),
            ],
          ),
        ),
      ),
        );
      },
    );
  }

  Widget _buildNavButton(int index, IconData unselectedIcon, IconData selectedIcon, String label) {
    final isSelected = _currentTab == index;
    return InkWell(
      onTap: () {
        if (_currentTab == index) {
          // If already on the tab, tapping scrolls to top smoothly
          _scrollToTopOfTab(index);
        } else {
          BuddyRepository.instance.setActiveHomeTab(index);
          setState(() => _currentTab = index);
          // When switching tabs, ensure the target tab starts at the top
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _scrollToTopOfTab(index);
          });
        }
        if (index == 0) {
          BuddyRepository.instance.loadRemoteBuddies();
        } else if (index == 3) {
          BuddyRepository.instance.loadRemoteMeetups();
        }
      },
      borderRadius: BorderRadius.circular(20),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        padding: EdgeInsets.symmetric(horizontal: isSelected ? 18 : 12, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? AppTheme.primary.withValues(alpha: 0.1) : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isSelected ? selectedIcon : unselectedIcon,
              color: isSelected ? AppTheme.primary : AppTheme.textSecondary,
              size: 21,
            ),
            if (isSelected) ...[
              const SizedBox(width: 8),
              Text(
                label,
                style: const TextStyle(
                  color: AppTheme.primary,
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildQuickCategoryChip(String label, IconData icon, {bool isAll = false}) {
    final isSelected = isAll
        ? _selectedCategories.isEmpty
        : _selectedCategories.contains(label);
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: InkWell(
        onTap: () {
          setState(() {
            if (isAll) {
              _selectedCategories.clear();
            } else if (_selectedCategories.contains(label)) {
              _selectedCategories.remove(label);
            } else {
              _selectedCategories.add(label);
            }
          });
        },
        borderRadius: BorderRadius.circular(20),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: isSelected ? AppTheme.primary : Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isSelected ? AppTheme.primary : AppTheme.cardBorderSubtle,
              width: 1.2,
            ),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: AppTheme.primary.withValues(alpha: 0.25),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 15,
                color: isSelected ? Colors.white : AppTheme.textSecondary,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: isSelected ? Colors.white : AppTheme.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildExploreTab(BuddyRepository repo) {
    return ListenableBuilder(
      listenable: repo,
      builder: (context, _) {
        final filteredBuddies = repo.searchBuddies(
          query: _searchController.text.trim(),
          state: _selectedState,
          city: _selectedCity,
          categories: _selectedCategories,
          gender: _selectedGender,
          minAge: _selectedAgeRange?.start.round(),
          maxAge: _selectedAgeRange?.end.round(),
          maxPrice: _maxPrice,
        );

        int planRank(String? planId) {
          switch (planId?.toLowerCase()) {
            case 'star_member':
              return 4;
            case 'premium':
              return 3;
            case 'standard':
              return 2;
            case 'basic':
              return 1;
            default:
              return 0;
          }
        }

        double weightedScore(UserProfile b) {
          final rating = repo.getRatingForUser(b.id);
          final reviews = repo.getReviewCountForUser(b.id);
          final sessions = repo.getCompletedSessionsCount(b.id);
          if (reviews == 0 && sessions == 0) return 0.0;
          final n = reviews + (sessions * 0.5);
          const priorMean = 3.5;
          const m = 10.0;
          return (n / (n + m)) * rating + (m / (n + m)) * priorMean;
        }

        filteredBuddies.sort((a, b) {
          if (_sortBy == 'price_low') {
            final priceCmp = a.hourlyRate.compareTo(b.hourlyRate);
            if (priceCmp != 0) return priceCmp;
            return weightedScore(b).compareTo(weightedScore(a));
          }
          if (_sortBy == 'highest_rated') {
            final scoreCmp = weightedScore(b).compareTo(weightedScore(a));
            if (scoreCmp != 0) return scoreCmp;
            return planRank(b.activePlanId).compareTo(planRank(a.activePlanId));
          }
          final planCmp = planRank(b.activePlanId).compareTo(planRank(a.activePlanId));
          if (planCmp != 0) return planCmp;
          final scoreCmp = weightedScore(b).compareTo(weightedScore(a));
          if (scoreCmp != 0) return scoreCmp;
          final sessionsCmp = repo.getCompletedSessionsCount(b.id).compareTo(repo.getCompletedSessionsCount(a.id));
          if (sessionsCmp != 0) return sessionsCmp;
          return repo.getReviewCountForUser(b.id).compareTo(repo.getReviewCountForUser(a.id));
        });

        return RefreshIndicator(
          onRefresh: () => repo.loadRemoteBuddies(),
          child: SingleChildScrollView(
            controller: _exploreScrollController,
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.symmetric(
              horizontal: MediaQuery.sizeOf(context).width < 600 ? 8 : 20,
              vertical: 16,
            ),
            child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 960),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Search Bar and Advanced Filter Row
                  Row(
                    children: [
                      Expanded(
                        child: Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(color: AppTheme.cardBorderSubtle, width: 1.5),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF0F172A).withValues(alpha: 0.04),
                                blurRadius: 20,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: TextField(
                            controller: _searchController,
                            onChanged: (_) => setState(() {}),
                            decoration: InputDecoration(
                              filled: false,
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                              hintText: 'Search buddy by name, city, hobbies, music...',
                              prefixIcon: const Icon(Icons.search_rounded, color: AppTheme.primary, size: 22),
                              suffixIcon: _searchController.text.isNotEmpty
                                  ? IconButton(
                                      icon: const Icon(Icons.clear_rounded, size: 18),
                                      onPressed: () {
                                        _searchController.clear();
                                        setState(() {});
                                      },
                                    )
                                  : null,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      // Advanced Filter Icon Button
                      Tooltip(
                        message: 'Advanced Filters (All India States & Cities)',
                        child: InkWell(
                          onTap: _openAdvancedFilterDialog,
                          borderRadius: BorderRadius.circular(20),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            height: 54,
                            width: 54,
                            decoration: BoxDecoration(
                              color: _hasActiveFilters ? AppTheme.primary : Colors.white,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: _hasActiveFilters ? AppTheme.primary : AppTheme.cardBorderSubtle,
                                width: 1.5,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: _hasActiveFilters
                                      ? AppTheme.primary.withValues(alpha: 0.35)
                                      : const Color(0xFF0F172A).withValues(alpha: 0.04),
                                  blurRadius: 14,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                Icon(
                                  Icons.tune_rounded,
                                  color: _hasActiveFilters ? Colors.white : AppTheme.textPrimary,
                                  size: 24,
                                ),
                                if (_hasActiveFilters)
                                  Positioned(
                                    top: 6,
                                    right: 6,
                                    child: Builder(
                                      builder: (context) {
                                        int count = 0;
                                        if (_selectedState != null && _selectedState != 'All States') count++;
                                        if (_selectedCity != 'All India') count++;
                                        if (_selectedCategories.isNotEmpty) count++;
                                        if (_selectedGender != null) count++;
                                        if (_selectedAgeRange != null) count++;
                                        if (_maxPrice != null) count++;
                                        return Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                          decoration: BoxDecoration(
                                            color: Colors.amberAccent,
                                            borderRadius: BorderRadius.circular(10),
                                          ),
                                          child: Text(
                                            '$count',
                                            style: const TextStyle(
                                              color: Color(0xFF0F172A),
                                              fontSize: 10,
                                              fontWeight: FontWeight.w900,
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // Quick Category Filter Chips
                  SizedBox(
                    height: 40,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        _buildQuickCategoryChip('All', Icons.auto_awesome_rounded, isAll: true),
                        _buildQuickCategoryChip('Coffee', Icons.coffee_rounded),
                        _buildQuickCategoryChip('Movies', Icons.movie_rounded),
                        _buildQuickCategoryChip('Dining', Icons.restaurant_rounded),
                        _buildQuickCategoryChip('Fitness', Icons.fitness_center_rounded),
                        _buildQuickCategoryChip('Gaming', Icons.sports_esports_rounded),
                        _buildQuickCategoryChip('Walk', Icons.directions_walk_rounded),
                        _buildQuickCategoryChip('Shopping', Icons.shopping_bag_rounded),
                      ],
                    ),
                  ),

                  // Active Filter Pills
                  if (_hasActiveFilters) ...[
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        const Text(
                          'Active filters:',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.textSecondary),
                        ),
                        if (_selectedState != null && _selectedState != 'All States')
                          Chip(
                            label: Text('State: $_selectedState'),
                            onDeleted: () => setState(() => _selectedState = 'All States'),
                            deleteIconColor: AppTheme.primary,
                            backgroundColor: AppTheme.primary.withValues(alpha: 0.1),
                            labelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.primary),
                          ),
                        if (_selectedCity != 'All India' && _selectedCity.isNotEmpty)
                          Chip(
                            label: Text('City: $_selectedCity'),
                            onDeleted: () => setState(() => _selectedCity = 'All India'),
                            deleteIconColor: AppTheme.primary,
                            backgroundColor: AppTheme.primary.withValues(alpha: 0.1),
                            labelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.primary),
                          ),
                        if (_selectedCategories.isNotEmpty)
                          Chip(
                            label: Text('Activities: ${_selectedCategories.join(', ')}'),
                            onDeleted: () => setState(() => _selectedCategories.clear()),
                            deleteIconColor: AppTheme.secondary,
                            backgroundColor: AppTheme.secondary.withValues(alpha: 0.1),
                            labelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.secondary),
                          ),
                        if (_selectedGender != null)
                          Chip(
                            avatar: Icon(
                              _selectedGender == 'Female' ? Icons.female_rounded : Icons.male_rounded,
                              size: 14,
                              color: _selectedGender == 'Female' ? const Color(0xFFDB2777) : const Color(0xFF2563EB),
                            ),
                            label: Text('Gender: $_selectedGender'),
                            onDeleted: () => setState(() => _selectedGender = null),
                            deleteIconColor: _selectedGender == 'Female' ? const Color(0xFFDB2777) : const Color(0xFF2563EB),
                            backgroundColor: _selectedGender == 'Female'
                                ? const Color(0xFFFCE7F3)
                                : const Color(0xFFDBEAFE),
                            labelStyle: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: _selectedGender == 'Female' ? const Color(0xFFDB2777) : const Color(0xFF2563EB),
                            ),
                          ),
                        if (_selectedAgeRange != null)
                          Chip(
                            avatar: const Icon(Icons.cake_outlined, size: 14, color: Color(0xFF7C3AED)),
                            label: Text('Age: ${_selectedAgeRange!.start.round()}–${_selectedAgeRange!.end.round()} yrs'),
                            onDeleted: () => setState(() => _selectedAgeRange = null),
                            deleteIconColor: const Color(0xFF7C3AED),
                            backgroundColor: const Color(0xFFF3E8FF),
                            labelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF7C3AED)),
                          ),
                        if (_maxPrice != null)
                          Chip(
                            label: Text('Max ₹${_maxPrice!.round()}/hr'),
                            onDeleted: () => setState(() => _maxPrice = null),
                            deleteIconColor: Colors.deepOrange,
                            backgroundColor: Colors.deepOrange.withValues(alpha: 0.1),
                            labelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.deepOrange),
                          ),
                        ActionChip(
                          avatar: const Icon(Icons.close_rounded, size: 14, color: AppTheme.textMuted),
                          label: const Text('Clear all', style: TextStyle(fontSize: 11, color: AppTheme.textMuted)),
                          onPressed: () {
                            setState(() {
                              _selectedState = 'All States';
                              _selectedCity = 'All India';
                              _selectedCategories.clear();
                              _selectedGender = null;
                              _selectedAgeRange = null;
                              _maxPrice = null;
                            });
                          },
                        ),
                      ],
                    ),
                  ],
                  // Results Header
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Text(
                            'Explore Buddies',
                            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          if (_selectedGender != null) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: _selectedGender == 'Female'
                                    ? const Color(0xFFFCE7F3)
                                    : const Color(0xFFDBEAFE),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: _selectedGender == 'Female'
                                      ? const Color(0xFFF472B6)
                                      : const Color(0xFF60A5FA),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    _selectedGender == 'Female' ? Icons.female_rounded : Icons.male_rounded,
                                    size: 13,
                                    color: _selectedGender == 'Female' ? const Color(0xFFBE185D) : const Color(0xFF1D4ED8),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    _selectedGender == 'Female' ? 'Female Only' : 'Male Only',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: _selectedGender == 'Female' ? const Color(0xFFBE185D) : const Color(0xFF1D4ED8),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppTheme.primary.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '${filteredBuddies.length}',
                          style: const TextStyle(
                            color: AppTheme.primary,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Buddy Cards List
                  if (repo.isLoading && filteredBuddies.isEmpty)
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final width = constraints.maxWidth;
                        final crossAxisCount = width >= 820 ? 4 : width >= 560 ? 3 : 2;
                        return GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: crossAxisCount * 2,
                          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: crossAxisCount,
                            crossAxisSpacing: 12,
                            mainAxisSpacing: 14,
                            childAspectRatio: 0.72,
                          ),
                          itemBuilder: (_, __) => const _ShimmerBuddyCard(),
                        );
                      },
                    )
                  else if (filteredBuddies.isEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: AppTheme.cardBorderSubtle),
                      ),
                      child: Column(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: AppTheme.primary.withValues(alpha: 0.08),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.person_search_rounded, size: 48, color: AppTheme.primary),
                          ),
                          const SizedBox(height: 16),
                          const Text(
                            'No matching buddies found',
                            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16.5),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Try selecting "All India" or clearing your activity filter to see more profiles.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: AppTheme.textSecondary, fontSize: 13),
                          ),
                          const SizedBox(height: 16),
                          OutlinedButton(
                            onPressed: () {
                              setState(() {
                                _selectedState = 'All States';
                                _selectedCity = 'All India';
                                _selectedCategories.clear();
                                _maxPrice = null;
                                _searchController.clear();
                              });
                            },
                            child: const Text('Reset All Filters'),
                          ),
                        ],
                      ),
                    )
                  else ...[
                    // Featured / Top Rated Horizontal Carousel (when no search/filters active)
                    if (!_hasActiveFilters &&
                        _searchController.text.trim().isEmpty &&
                        filteredBuddies.length >= 2) ...[
                      Row(
                        children: [
                          const Icon(Icons.local_fire_department_rounded, color: AppTheme.primary, size: 20),
                          const SizedBox(width: 6),
                          Text(
                            'Top Rated Near You',
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                              fontSize: 16,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        height: 210,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: filteredBuddies.take(6).length,
                          separatorBuilder: (_, __) => const SizedBox(width: 12),
                          itemBuilder: (context, index) {
                            final buddy = filteredBuddies[index];
                            return SizedBox(
                              width: 155,
                              child: _ModernBuddyGridCard(
                                buddy: buddy,
                                rating: repo.getRatingForUser(buddy.id),
                                reviews: repo.getReviewCountForUser(buddy.id),
                                isWishlisted: repo.isWishlisted(buddy.id),
                                compact: true,
                                onToggleWishlist: () => repo.toggleWishlist(buddy.id),
                                onTap: () => _openBuddyDetail(buddy),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 22),
                      Row(
                        children: [
                          const Icon(Icons.explore_rounded, color: AppTheme.primary, size: 19),
                          const SizedBox(width: 6),
                          Text(
                            'All Buddies',
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                              fontSize: 16,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                    ],

                    // Responsive Photo-First Grid
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final width = constraints.maxWidth;
                        final crossAxisCount = width >= 820
                            ? 4
                            : width >= 560
                                ? 3
                                : 2;
                        return GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: filteredBuddies.length,
                          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: crossAxisCount,
                            crossAxisSpacing: 12,
                            mainAxisSpacing: 14,
                            childAspectRatio: 0.72,
                          ),
                          itemBuilder: (context, index) {
                            final buddy = filteredBuddies[index];
                            final isWish = repo.isWishlisted(buddy.id);
                            return _ModernBuddyGridCard(
                              buddy: buddy,
                              rating: repo.getRatingForUser(buddy.id),
                              reviews: repo.getReviewCountForUser(buddy.id),
                              isWishlisted: isWish,
                              onToggleWishlist: () {
                                repo.toggleWishlist(buddy.id);
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      !isWish
                                          ? '${buddy.fullName} added to your Wishlist!'
                                          : '${buddy.fullName} removed from your Wishlist.',
                                    ),
                                    duration: const Duration(seconds: 2),
                                    behavior: SnackBarBehavior.floating,
                                  ),
                                );
                              },
                              onTap: () => _openBuddyDetail(buddy),
                            );
                          },
                        );
                      },
                    ),
                  ],
                  const SizedBox(height: 40),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}
}

class _ModernBuddyGridCard extends StatefulWidget {
  final UserProfile buddy;
  final double rating;
  final int reviews;
  final bool isWishlisted;
  final bool compact;
  final VoidCallback onToggleWishlist;
  final VoidCallback onTap;

  const _ModernBuddyGridCard({
    required this.buddy,
    required this.rating,
    required this.reviews,
    required this.isWishlisted,
    this.compact = false,
    required this.onToggleWishlist,
    required this.onTap,
  });

  @override
  State<_ModernBuddyGridCard> createState() => _ModernBuddyGridCardState();
}

class _ModernBuddyGridCardState extends State<_ModernBuddyGridCard> {
  int _photoIndex = 0;

  String? _presenceBadgeText() {
    final ls = widget.buddy.lastSeen;
    if (ls == null) return null;
    final diff = DateTime.now().difference(ls);
    if (diff.inMinutes < 5) return 'Available';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return '${(diff.inDays / 7).floor()}w ago';
  }

  bool get _isOnlineNow {
    final ls = widget.buddy.lastSeen;
    if (ls == null) return false;
    return DateTime.now().difference(ls).inMinutes < 5;
  }

  @override
  Widget build(BuildContext context) {
    final buddy = widget.buddy;
    final age = buddy.ageInYearsAndMonths?['years'];
    final genderTag = buddy.gender.toLowerCase() == 'female'
        ? 'F'
        : (buddy.gender.toLowerCase() == 'male' ? 'M' : '');
    final suffix = [
      if (genderTag.isNotEmpty) genderTag,
      if (age != null) '$age',
    ].join(' ');
    final nameAge = suffix.isNotEmpty ? '${buddy.fullName}, $suffix' : buddy.fullName;
    final photos = buddy.allPhotos;
    final presenceText = _presenceBadgeText();
    final isOnline = _isOnlineNow;
    final shortState = _shortState(buddy.state);
    final locationText = [
      if (buddy.city.trim().isNotEmpty) buddy.city.trim(),
      if (shortState.isNotEmpty) shortState,
    ].join(', ');

    return GestureDetector(
      onTap: widget.onTap,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF0F172A).withValues(alpha: 0.08),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Full-bleed Photo (supports tap left/right when multiple photos exist)
              if (photos.isNotEmpty)
                Image.network(
                  photos[_photoIndex % photos.length],
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => _buildFallbackAvatar(),
                )
              else
                _buildFallbackAvatar(),

              // Story-style multi-photo indicator bar
              if (photos.length > 1)
                Positioned(
                  top: 6,
                  left: 10,
                  right: 10,
                  child: Row(
                    children: List.generate(photos.length, (i) {
                      final active = i == (_photoIndex % photos.length);
                      return Expanded(
                        child: Container(
                          height: 2.5,
                          margin: EdgeInsets.only(right: i < photos.length - 1 ? 3 : 0),
                          decoration: BoxDecoration(
                            color: active
                                ? Colors.white
                                : Colors.white.withValues(alpha: 0.35),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      );
                    }),
                  ),
                ),

              // Tap left/right zones to cycle photos when > 1 photo
              if (photos.length > 1)
                Positioned(
                  top: 40,
                  left: 0,
                  right: 0,
                  bottom: 85,
                  child: Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.translucent,
                          onTap: () => setState(() {
                            _photoIndex = (_photoIndex - 1 + photos.length) % photos.length;
                          }),
                        ),
                      ),
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.translucent,
                          onTap: () => setState(() {
                            _photoIndex = (_photoIndex + 1) % photos.length;
                          }),
                        ),
                      ),
                    ],
                  ),
                ),

              // Bottom Gradient Overlay
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.black.withValues(alpha: 0.05),
                        Colors.transparent,
                        Colors.black.withValues(alpha: 0.78),
                      ],
                      stops: const [0.0, 0.45, 1.0],
                    ),
                  ),
                ),
              ),

              // Top-left Verified + Available Now badges
              Positioned(
                top: 10,
                left: 10,
                right: 44,
                child: Wrap(
                  spacing: 5,
                  runSpacing: 4,
                  children: [
                    if (presenceText != null)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                        decoration: BoxDecoration(
                          color: isOnline
                              ? const Color(0xFF16A34A).withValues(alpha: 0.9)
                              : Colors.black.withValues(alpha: 0.52),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (isOnline) ...[
                              const Icon(Icons.circle, color: Color(0xFF86EFAC), size: 7),
                              const SizedBox(width: 4),
                            ],
                            Text(
                              presenceText,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (buddy.isVerified)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.verified_rounded, color: Color(0xFF38BDF8), size: 13),
                            SizedBox(width: 3),
                            Text(
                              'Verified',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),

              // Top-right Wishlist Heart
              Positioned(
                top: 8,
                right: 8,
                child: InkWell(
                  onTap: widget.onToggleWishlist,
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.42),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      widget.isWishlisted ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                      color: widget.isWishlisted ? const Color(0xFFFF4D6D) : Colors.white,
                      size: 17,
                    ),
                  ),
                ),
              ),

              // Bottom Info Overlay
              Positioned(
                left: 11,
                right: 11,
                bottom: 11,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      nameAge,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: widget.compact ? 13.5 : 15,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        const Icon(Icons.location_on_rounded, color: Colors.white70, size: 12),
                        const SizedBox(width: 2),
                        Expanded(
                          child: Text(
                            locationText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white70, fontSize: 11.5),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        // Price Pill
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: AppTheme.primary,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '₹${buddy.hourlyRate.round()}/hr',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        // Rating
                        if (widget.reviews > 0)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.star_rounded, color: Colors.amber, size: 14),
                              const SizedBox(width: 2),
                              Text(
                                widget.rating.toStringAsFixed(1),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _shortState(String state) {
    final s = state.trim();
    if (s.isEmpty) return '';
    const map = <String, String>{
      'andhra pradesh': 'AP',
      'arunachal pradesh': 'AR',
      'assam': 'AS',
      'bihar': 'BR',
      'chhattisgarh': 'CG',
      'goa': 'GA',
      'gujarat': 'GJ',
      'haryana': 'HR',
      'himachal pradesh': 'HP',
      'jharkhand': 'JH',
      'karnataka': 'KA',
      'kerala': 'KL',
      'madhya pradesh': 'MP',
      'maharashtra': 'MH',
      'manipur': 'MN',
      'meghalaya': 'ML',
      'mizoram': 'MZ',
      'nagaland': 'NL',
      'odisha': 'OD',
      'punjab': 'PB',
      'rajasthan': 'RJ',
      'sikkim': 'SK',
      'tamil nadu': 'TN',
      'telangana': 'TS',
      'tripura': 'TR',
      'uttar pradesh': 'UP',
      'uttarakhand': 'UK',
      'west bengal': 'WB',
      'delhi': 'DL',
      'new delhi': 'DL',
      'chandigarh': 'CH',
      'jammu and kashmir': 'JK',
      'jammu & kashmir': 'JK',
      'ladakh': 'LA',
      'puducherry': 'PY',
      'andaman and nicobar islands': 'AN',
      'dadra and nagar haveli and daman and diu': 'DD',
      'lakshadweep': 'LD',
    };
    return map[s.toLowerCase()] ?? s;
  }

  Widget _buildFallbackAvatar() {
    final buddy = widget.buddy;
    final initial = buddy.fullName.isNotEmpty ? buddy.fullName[0].toUpperCase() : 'B';
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppTheme.primary.withValues(alpha: 0.85),
            AppTheme.secondary.withValues(alpha: 0.85),
          ],
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        initial,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 42,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }
}

class _ShimmerBuddyCard extends StatefulWidget {
  const _ShimmerBuddyCard();

  @override
  State<_ShimmerBuddyCard> createState() => _ShimmerBuddyCardState();
}

class _ShimmerBuddyCardState extends State<_ShimmerBuddyCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final color = Color.lerp(
          const Color(0xFFE2E8F0),
          const Color(0xFFF1F5F9),
          _controller.value,
        )!;
        return Container(
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(20),
          ),
        );
      },
    );
  }
}
