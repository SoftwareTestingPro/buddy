import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'app_avatar.dart';

class BuddyCard extends StatelessWidget {
  final String name;
  final String gender;
  final int? age;
  final String city;
  final String state;
  final String bio;
  final String avatarUrl;
  final double rating;
  final int reviews;
  final double hourlyRate;
  final bool isVerified;
  final String? activePlanId;
  final List<String> categories;
  final bool isWishlisted;
  final VoidCallback onTap;
  final VoidCallback onRequestMeetup;
  final VoidCallback? onToggleWishlist;

  const BuddyCard({
    super.key,
    required this.name,
    this.gender = '',
    this.age,
    required this.city,
    this.state = '',
    required this.bio,
    required this.avatarUrl,
    required this.rating,
    required this.reviews,
    required this.hourlyRate,
    required this.isVerified,
    this.activePlanId,
    required this.categories,
    this.isWishlisted = false,
    required this.onTap,
    required this.onRequestMeetup,
    this.onToggleWishlist,
  });

  static (IconData, Color)? _planBadgeData(String? planId) {
    switch (planId?.toLowerCase()) {
      case 'star_member':
        return (Icons.auto_awesome_rounded, const Color(0xFFD97706));
      case 'premium':
        return (Icons.favorite_rounded, const Color(0xFFE11D48));
      case 'standard':
        return (Icons.star_rounded, const Color(0xFF6366F1));
      case 'basic':
        return (Icons.navigation_rounded, const Color(0xFF0284C7));
      default:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: AppTheme.cardBorderSubtle, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.04),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.02),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(28),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(28),
          splashColor: AppTheme.primary.withValues(alpha: 0.05),
          highlightColor: AppTheme.primary.withValues(alpha: 0.02),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Premium Avatar with glow and verified badge
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFFFF3366), Color(0xFF6366F1)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(26),
                          ),
                          child: AppAvatar(
                            avatarUrl: avatarUrl,
                            name: name,
                            width: 82,
                            height: 82,
                            borderRadius: BorderRadius.circular(23),
                          ),
                        ),
                        if (_planBadgeData(activePlanId) != null)
                          Positioned(
                            bottom: -3,
                            right: -3,
                            child: Builder(
                              builder: (context) {
                                final badge = _planBadgeData(activePlanId)!;
                                return Container(
                                  padding: const EdgeInsets.all(4.5),
                                  decoration: const BoxDecoration(
                                    color: Colors.white,
                                    shape: BoxShape.circle,
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black12,
                                        blurRadius: 4,
                                        offset: Offset(0, 2),
                                      ),
                                    ],
                                  ),
                                  child: Icon(
                                    badge.$1,
                                    size: 17,
                                    color: badge.$2,
                                  ),
                                );
                              },
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(width: 16),
                    // Details
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  name,
                                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (onToggleWishlist != null)
                                InkWell(
                                  onTap: onToggleWishlist,
                                  borderRadius: BorderRadius.circular(20),
                                  child: Padding(
                                    padding: const EdgeInsets.all(4),
                                    child: Icon(
                                      isWishlisted ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                                      size: 22,
                                      color: isWishlisted ? const Color(0xFFEF4444) : const Color(0xFF94A3B8),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          if (gender.isNotEmpty || age != null) ...[
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                if (gender.isNotEmpty) ...[
                                  Icon(
                                    gender.toLowerCase() == 'female'
                                        ? Icons.female_rounded
                                        : (gender.toLowerCase() == 'male' ? Icons.male_rounded : Icons.person_rounded),
                                    size: 13.5,
                                    color: const Color(0xFF6366F1),
                                  ),
                                  const SizedBox(width: 3),
                                  Text(
                                    gender,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF475569),
                                    ),
                                  ),
                                  if (age != null)
                                    const Text(
                                      '  •  ',
                                      style: TextStyle(fontSize: 12, color: Color(0xFF94A3B8), fontWeight: FontWeight.w700),
                                    ),
                                ],
                                if (age != null)
                                  Text(
                                    '$age yrs',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF475569),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                          const SizedBox(height: 5),
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(4),
                                decoration: BoxDecoration(
                                  color: AppTheme.primary.withValues(alpha: 0.08),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(Icons.near_me_rounded, size: 12, color: AppTheme.primary),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  (state.isNotEmpty && state != 'All States' && !city.toLowerCase().contains(state.toLowerCase()))
                                      ? '$city, $state'
                                      : city,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: AppTheme.textSecondary,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (bio.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    bio,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppTheme.textSecondary,
                      fontSize: 13,
                      height: 1.45,
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                // Modern Pill Badges
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: categories.take(3).map((tag) {
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: const BoxDecoration(
                              color: AppTheme.secondary,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            tag,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF334155),
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),
                const Divider(height: 1, color: AppTheme.cardBorderSubtle),
                const SizedBox(height: 14),
                // Price & Actions
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'MEETUP RATE',
                          style: TextStyle(
                            fontSize: 10.5,
                            letterSpacing: 0.8,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.textMuted,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Text(
                              '₹${hourlyRate.toInt()}',
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w900,
                                color: AppTheme.primary,
                                letterSpacing: -0.5,
                              ),
                            ),
                            const Text(
                              ' / hr',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    Row(
                      children: [
                        // Rating & Reviews moved here
                        Container(
                          height: 38,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: reviews > 0 ? const Color(0xFFFEF3C7) : const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: reviews > 0 ? const Color(0xFFFDE68A) : const Color(0xFFE2E8F0),
                              width: 1,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.star_rounded,
                                size: 16,
                                color: reviews > 0 ? const Color(0xFFD97706) : Colors.grey.shade400,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                reviews > 0 ? rating.toStringAsFixed(1) : 'New',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13,
                                  color: reviews > 0 ? const Color(0xFF92400E) : Colors.grey.shade700,
                                ),
                              ),
                              if (reviews > 0)
                                Text(
                                  ' ($reviews)',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: Color(0xFFB45309),
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Container(
                          height: 38,
                          decoration: BoxDecoration(
                            gradient: AppTheme.primaryGradient,
                            borderRadius: BorderRadius.circular(14),
                            boxShadow: [
                              BoxShadow(
                                color: AppTheme.primary.withValues(alpha: 0.3),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: ElevatedButton(
                            onPressed: onRequestMeetup,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.transparent,
                              shadowColor: Colors.transparent,
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                              minimumSize: const Size(0, 38),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            ),
                            child: const Text('Request Meetup', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
