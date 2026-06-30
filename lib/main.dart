import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:toastification/toastification.dart';
import 'core/theme/app_theme.dart';
import 'presentation/auth/splash_page.dart';
import 'presentation/auth/welcome_page.dart';
import 'presentation/auth/create_company_page.dart';
import 'presentation/auth/join_company_page.dart';
import 'presentation/auth/select_profile_page.dart';
import 'presentation/auth/pin_entry_page.dart';
import 'presentation/boss/boss_shell.dart';
import 'presentation/employee/employee_shell.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Load environment variables
  try {
    await dotenv.load(fileName: ".env.local");
    if (kDebugMode) {
      final mistralKey = dotenv.env['MISTRAL_API_KEY'] ?? '';
      final groqKey = dotenv.env['GROQ_API_KEY'] ?? '';
      debugPrint('[ENV] Mistral key: ${mistralKey.isEmpty ? "MISSING" : mistralKey.substring(0, 8) + "..."}');
      debugPrint('[ENV] Groq key: ${groqKey.isEmpty ? "MISSING" : groqKey.substring(0, 8) + "..."}');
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

  runZonedGuarded(
    () => runApp(const ProviderScope(child: PortScanApp())),
    (error, stack) {
      if (kDebugMode) {
        debugPrint('Uncaught error: $error');
        debugPrint('$stack');
      }
    },
  );
}

class PortScanApp extends StatelessWidget {
  const PortScanApp({super.key});

  @override
  Widget build(BuildContext context) {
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
        },
      ),
    );
  }
}
