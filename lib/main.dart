import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';
import 'package:toastification/toastification.dart';
import 'core/theme/app_theme.dart';
import 'core/services/push_notification_service.dart';
import 'core/services/session_service.dart';
import 'core/services/upload_queue_worker.dart';
import 'presentation/auth/splash_page.dart';
import 'presentation/auth/welcome_page.dart';
import 'presentation/auth/create_company_page.dart';
import 'presentation/auth/join_company_page.dart';
import 'presentation/auth/select_profile_page.dart';
import 'presentation/auth/pin_entry_page.dart';
import 'presentation/boss/boss_shell.dart';
import 'presentation/employee/employee_shell.dart';
import 'core/debug/upload_debug_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (kDebugMode) {
    debugPrint('========== APP START ==========');
    debugPrint('[INIT] Flutter initialized');
  }

  // Load environment variables
  if (kDebugMode) {
    debugPrint('[INIT] Loading .env');
  }
  try {
    await dotenv.load(fileName: ".env.local");
    if (kDebugMode) {
      final geminiKey = dotenv.env['GEMINI_API_KEY'] ?? '';
      debugPrint('[ENV] Gemini key: ${geminiKey.isEmpty ? "MISSING" : '${geminiKey.substring(0, geminiKey.length.clamp(0, 8))}...'}');
    }
  } catch (e) {
    if (kDebugMode) {
      debugPrint('Warning: Could not load .env.local: $e');
    }
  }

  // Initialize Supabase
  try {
    await Supabase.initialize(
      url: dotenv.env['SUPABASE_URL'] ?? '',
      anonKey: dotenv.env['SUPABASE_ANON_KEY'] ?? '',
    );
    if (kDebugMode) {
      debugPrint('[INIT] Supabase initialized');
    }
    final supabase = Supabase.instance.client;
    if (supabase.auth.currentSession == null) {
      await supabase.auth.signInAnonymously();
      if (kDebugMode) {
        debugPrint('[AUTH] Anonymous session: ${Supabase.instance.client.auth.currentSession?.user.id}');
      }
    }
  } catch (e) {
    if (kDebugMode) {
      debugPrint('[AUTH] Supabase init/auth FAILED: $e');
    }
    // Do not rethrow — app can still show the welcome screen offline.
  }

  // Initialize Firebase (only on mobile platforms where configured)
  if (!kIsWeb) {
    if (kDebugMode) {
      debugPrint('[INIT] Firebase initialization started');
    }
    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
      if (kDebugMode) {
        debugPrint('[INIT] Firebase initialization successful');
      }
    } catch (e, stack) {
      if (kDebugMode) {
        debugPrint('[INIT] Firebase initialization FAILED (degraded offline mode)');
        debugPrint('$e');
        debugPrint('$stack');
      }
      // Do not rethrow — allow app to start even if notifications or Firebase fail
    }
  } else {
    if (kDebugMode) {
      debugPrint('[INIT] Firebase skipped on web (not configured for web)');
    }
  }

  // On web, Google Fonts network calls can hang before the widget tree renders,
  // causing a white screen. Disable runtime fetching on web; fonts fall back to
  // system defaults. On Android/iOS the cache works fine so we allow fetching.
  if (kIsWeb) {
    GoogleFonts.config.allowRuntimeFetching = false;
  }

  // Surface Flutter framework errors
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    if (kDebugMode) {
      debugPrint('FlutterError: ${details.exceptionAsString()}');
    }
  };

  // Catch unhandled async errors without Zone mismatch
  PlatformDispatcher.instance.onError = (error, stack) {
    if (kDebugMode) {
      debugPrint('Uncaught async error: $error');
      debugPrint('$stack');
    }
    return true;
  };

  runApp(const ProviderScope(child: PortScanApp()));
}

class PortScanApp extends ConsumerWidget {
  const PortScanApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Start background image upload worker
    ref.read(uploadQueueWorkerProvider);

    // Listen to session changes to register push notification tokens dynamically
    ref.listen<AppSession?>(sessionProvider, (previous, next) {
      if (next != null && next.companyId.isNotEmpty && next.memberId.isNotEmpty) {
        // Safe database client access
        final supabase = Supabase.instance.client;
        PushNotificationService.initialize(supabase, next.companyId, next.memberId);
      }
    });

    // Initialize push notifications immediately if already logged in on startup
    final session = ref.read(sessionProvider);
    if (session != null && session.companyId.isNotEmpty && session.memberId.isNotEmpty) {
      final supabase = Supabase.instance.client;
      PushNotificationService.initialize(supabase, session.companyId, session.memberId);
    }

    return ToastificationWrapper(
      child: MaterialApp(
        title: 'PortScan',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        initialRoute: '/',
        routes: {
          '/': (context) => const SplashPage(),
          '/welcome': (context) => const WelcomePage(),
          '/create-company': (context) => const CreateCompanyPage(),
          '/join-company': (context) => const JoinCompanyPage(),
          '/select-profile': (context) => const SelectProfilePage(),
          '/pin': (context) => const PinEntryPage(),
          '/boss': (context) => const BossShell(),
          '/employee': (context) => const EmployeeShell(),
          '/debug-upload': (context) => const UploadDebugScreen(),
        },
      ),
    );
  }
}
