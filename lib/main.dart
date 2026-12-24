import 'dart:async';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'config/app_config.dart';
import 'screens/auth/google_login_screen.dart';
import 'screens/auth/onboarding_screen.dart';
import 'screens/auth/profile_setup_screen.dart';
import 'screens/home/home_screen.dart';
import 'services/buddy_repository.dart';
import 'services/notification_service.dart';
import 'services/push_notification_service.dart';
import 'theme/app_theme.dart';

final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Load .env configs safely
  await AppConfig.init();

  // Initialize Auth & Database Repositories
  await BuddyRepository.instance.init();

  // Link notification service to navigator overlay
  NotificationService.instance.navigatorKey = appNavigatorKey;
  await NotificationService.instance.init(BuddyRepository.instance.currentUser?.id);

  runApp(const BuddyApp());

  // Initialize Push Notifications (FCM) without blocking first frame
  PushNotificationService.instance.initialize().then((_) {
    final currentUserId = BuddyRepository.instance.currentUser?.id;
    if (currentUserId != null) {
      PushNotificationService.instance.registerUser(currentUserId);
    }
  });
}

class BuddyApp extends StatelessWidget {
  const BuddyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: appNavigatorKey,
      title: 'Buddy — Local Meetups & Companionship',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      builder: (context, child) => _OfflineGuard(child: child ?? const SizedBox.shrink()),
      home: const AuthGate(),
    );
  }
}

/// Authentication Gateway:
/// Enforces mandatory Google Sign-In as the very first screen for new or logged-out users.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  bool? _hasSeenOnboarding;

  @override
  void initState() {
    super.initState();
    _loadOnboardingFlag();
  }

  Future<void> _loadOnboardingFlag() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) {
      setState(() => _hasSeenOnboarding = prefs.getBool('has_seen_onboarding') ?? false);
    }
  }

  Future<void> _completeOnboarding() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('has_seen_onboarding', true);
    if (mounted) {
      setState(() => _hasSeenOnboarding = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = BuddyRepository.instance;

    return ListenableBuilder(
      listenable: repo,
      builder: (context, _) {
        if (!repo.isAuthenticated) {
          if (_hasSeenOnboarding == null) {
            return const Scaffold(body: Center(child: CircularProgressIndicator()));
          }
          if (!_hasSeenOnboarding!) {
            return OnboardingScreen(onComplete: _completeOnboarding);
          }
          return const GoogleLoginScreen();
        }

        final user = repo.currentUser!;
        PushNotificationService.instance.registerUser(user.id);
        // Mandatory profile completion gate:
        // If a user has logged in but has not saved their mandatory profile details,
        // stay on ProfileSetupScreen across browser refreshes or app re-launches.
        if (!user.isProfileComplete) {
          return ProfileSetupScreen(
            initialProfile: user,
            isInitialSetup: true,
          );
        }

        return const HomeScreen();
      },
    );
  }
}

class _OfflineGuard extends StatefulWidget {
  final Widget child;
  const _OfflineGuard({required this.child});

  @override
  State<_OfflineGuard> createState() => _OfflineGuardState();
}

class _OfflineGuardState extends State<_OfflineGuard> with WidgetsBindingObserver {
  bool _isOffline = false;
  Timer? _timer;
  Timer? _resumeGraceTimer;
  DateTime? _ignoreOfflineUntil;

  static const ColorFilter _greyscaleFilter = ColorFilter.matrix(<double>[
    0.2126, 0.7152, 0.0722, 0, 0,
    0.2126, 0.7152, 0.0722, 0, 0,
    0.2126, 0.7152, 0.0722, 0, 0,
    0,      0,      0,      1, 0,
  ]);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ignoreOfflineUntil = DateTime.now().add(const Duration(milliseconds: 1500));
    _checkConnectivity();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _checkConnectivity());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _resumeGraceTimer?.cancel();
    _timer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _ignoreOfflineUntil = DateTime.now().add(const Duration(milliseconds: 1500));
      _resumeGraceTimer?.cancel();
      _resumeGraceTimer = Timer(const Duration(milliseconds: 1500), () {
        if (mounted) _checkConnectivity();
      });
    }
  }

  Future<void> _checkConnectivity() async {
    bool offline = false;
    try {
      final url = Uri.parse('${AppConfig.supabaseUrl}/rest/v1/');
      await http.get(
        url,
        headers: {'apikey': AppConfig.supabaseAnonKey},
      ).timeout(const Duration(seconds: 3));
      offline = false;
    } catch (_) {
      offline = true;
    }
    if (offline &&
        _ignoreOfflineUntil != null &&
        DateTime.now().isBefore(_ignoreOfflineUntil!)) {
      return;
    }
    if (mounted && offline != _isOffline) {
      setState(() => _isOffline = offline);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_isOffline) return widget.child;

    return Stack(
      children: [
        AbsorbPointer(
          absorbing: true,
          child: ColorFiltered(
            colorFilter: _greyscaleFilter,
            child: Opacity(
              opacity: 0.65,
              child: widget.child,
            ),
          ),
        ),
        Positioned(
          bottom: 0,
          left: 0,
          right: 0,
          child: Material(
            color: const Color(0xFFDC2626),
            elevation: 6,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Row(
                  children: [
                    const Icon(Icons.wifi_off_rounded, color: Colors.white, size: 18),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        'You are offline. Connect to internet to continue.',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: _checkConnectivity,
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text('Retry', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
