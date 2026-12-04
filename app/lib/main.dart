import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/config.dart';
import 'core/theme.dart';
import 'core/theme_mode.dart';
import 'router.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(url: AppConfig.supabaseUrl, publishableKey: AppConfig.supabaseKey);
  // انتظار استعادة الجلسة المحفوظة قبل أول توجيه، حتى لا تظهر شاشة الدخول
  // لحظياً لمستخدم مسجل (خصوصاً عند إعادة فتح التطبيق على الآيفون).
  try {
    await Supabase.instance.client.auth.onAuthStateChange
        .firstWhere((s) => s.event == AuthChangeEvent.initialSession)
        .timeout(const Duration(seconds: 4));
  } catch (_) {}
  runApp(const ProviderScope(child: ThimarApp()));
}

class ThimarApp extends ConsumerWidget {
  const ThimarApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: 'ثمار',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: ref.watch(themeModeProvider),
      routerConfig: ref.watch(routerProvider),
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
    );
  }
}
