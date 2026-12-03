import '../models/category_and_plans.dart';

/// Core system constants and configurations for the Buddy platform
class AppData {
  /// All official categories and activities available for companions
  static final List<BuddyCategory> categories = [
    const BuddyCategory(
      id: 'nightout',
      name: 'Nightout Buddy',
    ),
    const BuddyCategory(
      id: 'movie',
      name: 'Movie Buddy',
    ),
    const BuddyCategory(
      id: 'shopping',
      name: 'Shopping Buddy',
    ),
    const BuddyCategory(
      id: 'clubbing',
      name: 'Clubbing Buddy',
    ),
    const BuddyCategory(
      id: 'travel',
      name: 'Travel Buddy',
    ),
    const BuddyCategory(
      id: 'gaming',
      name: 'Gaming Buddy',
    ),
    const BuddyCategory(
      id: 'dance',
      name: 'Dance Buddy',
    ),
    const BuddyCategory(
      id: 'fitness',
      name: 'Fitness Buddy',
    ),
    const BuddyCategory(
      id: 'driving',
      name: 'Driving Buddy',
    ),
    const BuddyCategory(
      id: 'language',
      name: 'Language Buddy',
    ),
    const BuddyCategory(
      id: 'photography',
      name: 'Photography Buddy',
    ),
    const BuddyCategory(
      id: 'city_explorer',
      name: 'City Explorer Buddy',
    ),
    const BuddyCategory(
      id: 'interview',
      name: 'Interview Buddy',
    ),
    const BuddyCategory(
      id: 'cafe',
      name: 'Cafe Buddy',
    ),
    const BuddyCategory(
      id: 'carpooling',
      name: 'Car Pooling Buddy',
    ),
    const BuddyCategory(
      id: 'study_coworking',
      name: 'Study & Coworking Buddy',
    ),
    const BuddyCategory(
      id: 'events_plusone',
      name: 'Events & Plus-One Buddy',
    ),
    const BuddyCategory(
      id: 'pet_walking',
      name: 'Pet & Dog Walking Buddy',
    ),
    const BuddyCategory(
      id: 'food_crawl',
      name: 'Food Crawl & Dining Buddy',
    ),
  ];

  /// Popular metropolitan and Tier-1 hubs across India
  static const List<String> popularCities = [
    'All India',
    'Delhi NCR',
    'Bengaluru',
    'Mumbai',
    'Pune',
    'Hyderabad',
    'Kolkata',
    'Jaipur',
    'Goa',
    'Chandigarh',
    'Ahmedabad',
    'Chennai',
  ];

  /// Platform membership plans and passes
  static const List<MembershipPlan> membershipPlans = [
    MembershipPlan(
      id: 'basic',
      title: 'Basic',
      subtitle: 'Get started and explore',
      price: '₹299',
      originalPrice: '₹499',
      discountPercentage: '40% OFF',
      billingPeriod: '₹100 /month · billed for 3 months',
      buttonText: 'Get Basic',
      maxMeetupsPerMonth: 5,
      includedFeatures: [
        'Browse buddy discovery feed',
        'View buddy profiles (name, avatar, city, services)',
        'Send up to 5 meetup requests / month',
        'Standard position in discover feed',
      ],
      excludedFeatures: [
        'Membership badge on profile',
        'Social links visibility',
        'Priority placement in feed',
      ],
      isPopular: false,
    ),
    MembershipPlan(
      id: 'standard',
      title: 'Standard',
      subtitle: 'Great value to get started',
      price: '₹399',
      originalPrice: '₹999',
      discountPercentage: '60% OFF',
      billingPeriod: '₹67 /month · billed for 6 months',
      buttonText: 'Get Standard',
      maxMeetupsPerMonth: 10,
      includedFeatures: [
        'Everything in Basic',
        'Send up to 10 meetup requests / month',
        'View user social profile links',
        'Priority placement in discover',
        '"Standard" badge on your profile',
      ],
      excludedFeatures: [
        'Higher priority placement in feed',
        'Unlimited meetup requests',
      ],
      isPopular: false,
    ),
    MembershipPlan(
      id: 'premium',
      title: 'Premium',
      subtitle: 'For power users',
      price: '₹599',
      originalPrice: '₹1599',
      discountPercentage: '63% OFF',
      billingPeriod: '₹50 /month · billed for 12 months',
      buttonText: 'Go Premium',
      maxMeetupsPerMonth: 15,
      includedFeatures: [
        'Everything in Standard',
        'Send up to 15 meetup requests / month',
        'Higher priority placement in feed (above Standard)',
        '"Premium" badge on your profile',
      ],
      excludedFeatures: [
        'Pinned to top of discover',
        'Unlimited meetup requests',
      ],
      isPopular: true,
      badgeText: 'MOST POPULAR',
    ),
    MembershipPlan(
      id: 'star_member',
      title: 'Star Member',
      subtitle: 'Top tier. Pay once, keep forever.',
      price: '₹799',
      originalPrice: '₹2999',
      discountPercentage: '73% OFF',
      billingPeriod: 'lifetime access',
      buttonText: 'Become a Star',
      maxMeetupsPerMonth: -1,
      includedFeatures: [
        'Everything in Premium',
        'Unlimited meetup requests',
        'Pinned to top of discover',
        '"Star" badge on your profile',
        'Featured in "Top Buddies" section',
        'Lifetime access — pay once',
      ],
      excludedFeatures: [],
      isPopular: false,
      badgeText: 'BEST VALUE',
    ),
  ];
}
