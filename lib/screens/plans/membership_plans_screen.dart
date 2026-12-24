import 'package:flutter/material.dart';
import '../../services/buddy_repository.dart';
import '../../data/app_data.dart';
import '../../theme/app_theme.dart';
import '../auth/google_auth_dialog.dart';

class MembershipPlansScreen extends StatelessWidget {
  final bool showAppBar;
  final ScrollController? scrollController;

  const MembershipPlansScreen({super.key, this.showAppBar = false, this.scrollController});

  @override
  Widget build(BuildContext context) {
    final repo = BuddyRepository.instance;
    final canPop = Navigator.of(context).canPop();
    final shouldShowAppBar = showAppBar || canPop;

    return ListenableBuilder(
      listenable: repo,
      builder: (context, _) {
        final currentPlanId = repo.currentUser?.activePlanId;

        return Scaffold(
          backgroundColor: AppTheme.bgLight,
          appBar: shouldShowAppBar
              ? AppBar(
                  title: const Text('Membership Plans & Passes'),
                  leading: canPop
                      ? IconButton(
                          icon: const Icon(Icons.arrow_back_rounded),
                          onPressed: () => Navigator.of(context).pop(),
                        )
                      : null,
                )
              : null,
          body: SingleChildScrollView(
            controller: scrollController,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1200),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                      decoration: BoxDecoration(
                        color: AppTheme.secondary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(30),
                      ),
                      child: const Text(
                        'PLANS & PRICING',
                        style: TextStyle(
                          color: AppTheme.secondary,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Simple, Transparent Pricing',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.displayMedium?.copyWith(
                        fontSize: 28,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.7,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Select a membership pass to start scheduling verified companions directly.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppTheme.textSecondary, fontSize: 14),
                    ),
                    const SizedBox(height: 36),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final width = constraints.maxWidth;
                        final isDesktop = width >= 992;
                        final isTablet = width >= 600 && width < 992;
                        final cardWidth = isDesktop
                            ? (width - (3 * 16)) / 4
                            : (isTablet ? (width - 16) / 2 : width);

                        return Wrap(
                          spacing: 16,
                          runSpacing: 24,
                          alignment: WrapAlignment.center,
                          children: AppData.membershipPlans.map((plan) {
                            final isCurrentPlan = currentPlanId == plan.id;
                            
                            // Visual theme colors per tier from attachment
                            Color tierColor;
                            Color tierBgLight;
                            IconData iconData;
                            switch (plan.id) {
                              case 'basic':
                                tierColor = const Color(0xFF2563EB); // Blue
                                tierBgLight = const Color(0xFFEFF6FF);
                                iconData = Icons.near_me_outlined;
                                break;
                              case 'standard':
                                tierColor = const Color(0xFF16A34A); // Green
                                tierBgLight = const Color(0xFFF0FDF4);
                                iconData = Icons.star_border_rounded;
                                break;
                              case 'premium':
                                tierColor = const Color(0xFFF43F5E); // Pink / Coral
                                tierBgLight = const Color(0xFFFFF1F2);
                                iconData = Icons.favorite_border_rounded;
                                break;
                              case 'star_member':
                              default:
                                tierColor = const Color(0xFF8B5CF6); // Purple
                                tierBgLight = const Color(0xFFF5F3FF);
                                iconData = Icons.auto_awesome_rounded;
                                break;
                            }

                            return Container(
                              width: cardWidth,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(24),
                                border: Border.all(
                                  color: isCurrentPlan
                                      ? AppTheme.success
                                      : (plan.isPopular || plan.badgeText.isNotEmpty ? tierColor : AppTheme.cardBorderSubtle),
                                  width: (isCurrentPlan || plan.isPopular || plan.badgeText.isNotEmpty) ? 2 : 1.2,
                                ),
                                boxShadow: [
                                  if (isCurrentPlan)
                                    BoxShadow(
                                      color: AppTheme.success.withValues(alpha: 0.15),
                                      blurRadius: 20,
                                      offset: const Offset(0, 8),
                                    )
                                  else if (plan.isPopular || plan.badgeText.isNotEmpty)
                                    BoxShadow(
                                      color: tierColor.withValues(alpha: 0.14),
                                      blurRadius: 22,
                                      offset: const Offset(0, 8),
                                    )
                                  else
                                    BoxShadow(
                                      color: const Color(0xFF0F172A).withValues(alpha: 0.04),
                                      blurRadius: 14,
                                      offset: const Offset(0, 4),
                                    ),
                                ],
                              ),
                              child: Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  // Top Ribbon / Pill for Most Popular or Best Value
                                  if (plan.badgeText.isNotEmpty)
                                    Positioned(
                                      top: -13,
                                      left: 0,
                                      right: 0,
                                      child: Center(
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                                          decoration: BoxDecoration(
                                            color: tierColor,
                                            borderRadius: BorderRadius.circular(20),
                                            boxShadow: [
                                              BoxShadow(
                                                color: tierColor.withValues(alpha: 0.35),
                                                blurRadius: 8,
                                                offset: const Offset(0, 2),
                                              ),
                                            ],
                                          ),
                                          child: Text(
                                            plan.badgeText,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w900,
                                              letterSpacing: 0.6,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),

                                  Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.stretch,
                                      children: [
                                        const SizedBox(height: 4),
                                        // Top Icon in circle
                                        Align(
                                          alignment: Alignment.centerLeft,
                                          child: Container(
                                            padding: const EdgeInsets.all(10),
                                            decoration: BoxDecoration(
                                              color: tierBgLight,
                                              borderRadius: BorderRadius.circular(14),
                                            ),
                                            child: Icon(iconData, color: tierColor, size: 24),
                                          ),
                                        ),
                                        const SizedBox(height: 14),
                                        Text(
                                          plan.title,
                                          style: TextStyle(
                                            fontSize: 20,
                                            fontWeight: FontWeight.w800,
                                            color: (plan.isPopular || plan.badgeText.isNotEmpty) ? tierColor : AppTheme.textPrimary,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          plan.subtitle,
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            color: AppTheme.textSecondary,
                                            height: 1.3,
                                          ),
                                        ),
                                        const SizedBox(height: 16),

                                        // Pricing Row: Final Price + Original Price + Discount Badge
                                        Row(
                                          crossAxisAlignment: CrossAxisAlignment.center,
                                          children: [
                                            Text(
                                              plan.price,
                                              style: TextStyle(
                                                fontSize: 32,
                                                fontWeight: FontWeight.w900,
                                                letterSpacing: -1.0,
                                                color: (plan.isPopular || plan.badgeText.isNotEmpty) ? tierColor : AppTheme.textPrimary,
                                              ),
                                            ),
                                            if (plan.originalPrice.isNotEmpty) ...[
                                              const SizedBox(width: 8),
                                              Text(
                                                plan.originalPrice,
                                                style: const TextStyle(
                                                  fontSize: 14,
                                                  decoration: TextDecoration.lineThrough,
                                                  color: AppTheme.textMuted,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ],
                                            if (plan.discountPercentage.isNotEmpty) ...[
                                              const SizedBox(width: 8),
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                decoration: BoxDecoration(
                                                  color: tierBgLight,
                                                  borderRadius: BorderRadius.circular(6),
                                                  border: Border.all(color: tierColor.withValues(alpha: 0.3)),
                                                ),
                                                child: Text(
                                                  plan.discountPercentage,
                                                  style: TextStyle(
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.w800,
                                                    color: tierColor,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          plan.billingPeriod,
                                          style: const TextStyle(fontSize: 11.5, color: AppTheme.textMuted, fontWeight: FontWeight.w500),
                                        ),
                                        const SizedBox(height: 20),
                                        const Divider(height: 1, color: AppTheme.cardBorderSubtle),
                                        const SizedBox(height: 18),

                                        // Included Features
                                        ...plan.includedFeatures.map(
                                          (feat) => Padding(
                                            padding: const EdgeInsets.only(bottom: 11),
                                            child: Row(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Padding(
                                                  padding: const EdgeInsets.only(top: 2),
                                                  child: Icon(Icons.check_rounded, size: 16, color: tierColor),
                                                ),
                                                const SizedBox(width: 10),
                                                Expanded(
                                                  child: Text(
                                                    feat,
                                                    style: const TextStyle(fontSize: 12.5, color: Color(0xFF334155), height: 1.35),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),

                                        // Excluded Features (greyed with cross icon)
                                        ...plan.excludedFeatures.map(
                                          (feat) => Padding(
                                            padding: const EdgeInsets.only(bottom: 11),
                                            child: Row(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                const Padding(
                                                  padding: EdgeInsets.only(top: 2),
                                                  child: Icon(Icons.close_rounded, size: 16, color: Color(0xFFCBD5E1)),
                                                ),
                                                const SizedBox(width: 10),
                                                Expanded(
                                                  child: Text(
                                                    feat,
                                                    style: const TextStyle(
                                                      fontSize: 12.5,
                                                      color: Color(0xFF94A3B8),
                                                      height: 1.35,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),

                                        const SizedBox(height: 20),
                                        // Action Button
                                        Container(
                                          decoration: BoxDecoration(
                                            color: isCurrentPlan
                                                ? AppTheme.success
                                                : (plan.isPopular ? tierColor : Colors.white),
                                            borderRadius: BorderRadius.circular(16),
                                            border: Border.all(
                                              color: isCurrentPlan
                                                  ? AppTheme.success
                                                  : tierColor,
                                              width: 1.5,
                                            ),
                                            boxShadow: [
                                              if (plan.isPopular)
                                                BoxShadow(
                                                  color: tierColor.withValues(alpha: 0.35),
                                                  blurRadius: 10,
                                                  offset: const Offset(0, 4),
                                                ),
                                            ],
                                          ),
                                          child: ElevatedButton(
                                            onPressed: isCurrentPlan
                                                ? null
                                                : () async {
                                                    if (!repo.isAuthenticated) {
                                                      showDialog(
                                                        context: context,
                                                        builder: (context) => const GoogleAuthDialog(),
                                                      );
                                                      return;
                                                    }

                                                    final price = double.tryParse(plan.price.replaceAll(RegExp(r'[^0-9.]'), '')) ?? 0.0;
                                                    if (price <= 0) {
                                                      await repo.subscribeToPlan(plan.id);
                                                      if (context.mounted) {
                                                        ScaffoldMessenger.of(context).showSnackBar(
                                                          SnackBar(
                                                            behavior: SnackBarBehavior.floating,
                                                            content: Text('${plan.title} activated!'),
                                                            backgroundColor: AppTheme.success,
                                                          ),
                                                        );
                                                      }
                                                      return;
                                                    }

                                                    await _showPlanPaymentSheet(context, repo, plan, price);
                                                  },
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor: Colors.transparent,
                                              foregroundColor: (isCurrentPlan || plan.isPopular)
                                                  ? Colors.white
                                                  : tierColor,
                                              shadowColor: Colors.transparent,
                                              padding: const EdgeInsets.symmetric(vertical: 14),
                                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                                            ),
                                            child: Text(
                                              isCurrentPlan ? 'Active Plan ✓' : plan.buttonText,
                                              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                        );
                      },
                    ),
                    const SizedBox(height: 48),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _showPlanPaymentSheet(
    BuildContext context,
    BuddyRepository repo,
    dynamic plan,
    double price,
  ) async {
    final wallet = repo.currentUser?.walletBalance ?? 0.0;
    final hasEnoughWallet = wallet >= price;
    final pending = (price - wallet).clamp(0.0, price);
    String method = 'UPI';
    bool processing = false;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Activate ${plan.title}',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppTheme.cardBorderSubtle),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Plan Price', style: TextStyle(color: AppTheme.textSecondary)),
                        Text('₹${price.toStringAsFixed(0)}', style: const TextStyle(fontWeight: FontWeight.w800)),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Wallet Balance', style: TextStyle(color: AppTheme.textSecondary)),
                        Text(
                          '₹${wallet.toStringAsFixed(0)}',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: hasEnoughWallet ? AppTheme.success : Colors.orange.shade700,
                          ),
                        ),
                      ],
                    ),
                    if (!hasEnoughWallet) ...[
                      const Divider(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Pending to Pay', style: TextStyle(fontWeight: FontWeight.w700)),
                          Text(
                            '₹${pending.toStringAsFixed(0)}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 16,
                              color: AppTheme.primary,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              if (!hasEnoughWallet) ...[
                const SizedBox(height: 14),
                const Text(
                  'Pay pending amount via:',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Row(
                  children: ['UPI', 'Card'].map((m) {
                    final selected = method == m;
                    return Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(right: m == 'UPI' ? 8 : 0),
                        child: ChoiceChip(
                          label: Center(child: Text(m)),
                          selected: selected,
                          onSelected: (_) => setSheetState(() => method = m),
                          selectedColor: AppTheme.primary.withValues(alpha: 0.15),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
              const SizedBox(height: 18),
              ElevatedButton(
                onPressed: processing
                    ? null
                    : () async {
                        setSheetState(() => processing = true);
                        final newWallet = hasEnoughWallet ? (wallet - price) : 0.0;
                        if (repo.currentUser != null) {
                          await repo.updateProfile(
                            repo.currentUser!.copyWith(walletBalance: newWallet),
                          );
                        }
                        await repo.subscribeToPlan(plan.id);
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              behavior: SnackBarBehavior.floating,
                              content: Text(
                                hasEnoughWallet
                                    ? '${plan.title} activated! ₹${price.toStringAsFixed(0)} deducted from Wallet.'
                                    : '${plan.title} activated via Wallet + $method!',
                              ),
                              backgroundColor: AppTheme.success,
                            ),
                          );
                        }
                      },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: processing
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : Text(
                        hasEnoughWallet
                            ? 'Pay ₹${price.toStringAsFixed(0)} from Wallet'
                            : 'Pay ₹${pending.toStringAsFixed(0)} via $method & Activate',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
