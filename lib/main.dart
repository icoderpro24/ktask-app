import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'api.dart';
import 'push.dart';
import 'lock.dart';
import 'screens/login_screen.dart';
import 'screens/home_screen.dart';
import 'screens/lock_screen.dart';

// Fallback build number, only used if the real build number can't be read at
// runtime (see _checkForUpdate, which now reads the actual installed build via
// package_info_plus so this constant can never drift out of sync again).
// Keep it equal to the pubspec versionCode (the +N) just for that rare fallback.
const kBuildNumber = 18;

const kBlue = Color(0xFF2563EB);
const kIndigo = Color(0xFF1E3A8A);
const kPurple = Color(0xFF7C3AED);
const kBg = Color(0xFFF3F5FA);
const kRed = Color(0xFFE11B22); // Kiran brand red (accents / logo)
const kInk = Color(0xFF0F172A); // primary text
const kMuted = Color(0xFF64748B); // secondary text

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Api.loadToken(); // fast (local prefs) — decides the login vs. home route
  Api.warmUp(); // open the (slow) TLS connection in the background right away

  // Paint the UI immediately. Firebase + push used to be AWAITED here, but
  // Push.init() does slow/blocking work on first run: it pops the notification-
  // permission dialog and waits for the user, fetches the FCM token over the
  // network, and registers the device against the server (which has a ~20s TLS
  // handshake). Awaiting all that kept the native splash on screen for many
  // seconds on some phones — the "app opens but just shows the first screen"
  // problem. We now render the app first and set push up in the background, so
  // startup is instant and notifications still get wired up a moment later.
  runApp(const KTaskApp());
  _initPushInBackground();
}

/// Firebase + push-notification setup, run after the first frame so it can
/// never block app startup. All failures are swallowed (e.g. no Play Services).
Future<void> _initPushInBackground() async {
  try {
    await Firebase.initializeApp();
    await Push.init();
  } catch (_) {}
}

class KTaskApp extends StatelessWidget {
  const KTaskApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Kiran Task Manager',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: kBg,
        colorScheme: ColorScheme.fromSeed(
          seedColor: kBlue,
          primary: kBlue,
          surface: Colors.white,
        ).copyWith(surfaceTint: Colors.transparent),
        fontFamily: 'Roboto',
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.white,
          foregroundColor: kInk,
          elevation: 0,
          scrolledUnderElevation: 0.5,
          centerTitle: false,
          titleTextStyle: TextStyle(color: kInk, fontSize: 20, fontWeight: FontWeight.w800),
        ),
        cardTheme: CardThemeData(
          color: Colors.white,
          elevation: 0,
          shadowColor: const Color(0x14101828),
          surfaceTintColor: Colors.transparent,
          margin: const EdgeInsets.symmetric(vertical: 5, horizontal: 3),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: Color(0xFFEDF0F6)),
          ),
        ),
        navigationBarTheme: NavigationBarThemeData(
          backgroundColor: Colors.white,
          indicatorColor: kBlue.withOpacity(.12),
          elevation: 3,
          labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: s.contains(WidgetState.selected) ? kBlue : kMuted,
              )),
          iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(
                color: s.contains(WidgetState.selected) ? kBlue : kMuted,
              )),
        ),
        dividerTheme: const DividerThemeData(color: Color(0xFFEDF0F6), thickness: 1),
        snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Color(0xFFE1E6F0)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Color(0xFFE1E6F0)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: kBlue, width: 1.6),
          ),
        ),
      ),
      home: Api.isLoggedIn ? const _Gate() : const LoginScreen(),
      // Global wrapper for every screen:
      //  1. Bottom SafeArea — Android 15+ (targetSdk 35/36) is edge-to-edge, so
      //     bottom content (e.g. "Assign Task") would otherwise draw under the
      //     system nav bar. top:false so AppBars still extend under the status bar.
      //  2. Wide-screen (unfolded fold / tablet) → centre the content at a
      //     comfortable max width instead of stretching edge to edge.
      builder: (context, child) {
        Widget c = child ?? const SizedBox.shrink();
        final w = MediaQuery.of(context).size.width;
        if (w > 700) {
          c = Container(
            color: kBg,
            alignment: Alignment.topCenter,
            child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 640), child: c),
          );
        }
        return SafeArea(top: false, child: c);
      },
    );
  }
}

/// Between login and home: enforce App Lock (biometric / M-PIN) if enabled.
class _Gate extends StatefulWidget {
  const _Gate();
  @override
  State<_Gate> createState() => _GateState();
}

class _GateState extends State<_Gate> {
  bool? _locked; // null = checking

  @override
  void initState() { super.initState(); _check(); }

  Future<void> _check() async {
    final on = await Lock.isEnabled() && await Lock.hasPin();
    if (mounted) setState(() => _locked = on);
  }

  @override
  Widget build(BuildContext context) {
    if (_locked == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_locked == true) {
      return LockScreen(onUnlocked: () => setState(() => _locked = false));
    }
    return const HomeScreen();
  }
}
