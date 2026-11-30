class BuddyCategory {
  final String id;
  final String name;
  final String description;
  final String iconName;
  final String startingPrice;

  const BuddyCategory({
    required this.id,
    required this.name,
    required this.description,
    required this.iconName,
    required this.startingPrice,
  });
}

class MembershipPlan {
  final String id;
  final String title;
  final String subtitle;
  final String price;
  final String originalPrice;
  final String discountPercentage;
  final String billingPeriod;
  final String iconName;
  final List<String> includedFeatures;
  final List<String> excludedFeatures;
  final bool isPopular;
  final String badgeText;
  final String buttonText;
  final int maxMeetupsPerMonth; // -1 for unlimited

  const MembershipPlan({
    required this.id,
    required this.title,
    this.subtitle = '',
    required this.price,
    this.originalPrice = '',
    this.discountPercentage = '',
    required this.billingPeriod,
    this.iconName = 'send',
    this.includedFeatures = const [],
    this.excludedFeatures = const [],
    this.isPopular = false,
    this.badgeText = '',
    this.buttonText = 'Select Plan',
    this.maxMeetupsPerMonth = -1,
  });

  // Backward compatibility getter for any old feature list references
  List<String> get features => includedFeatures;
}
