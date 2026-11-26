import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/services/screen_capture_protection.dart';
import '../features/settings/presentation/providers/settings_provider.dart';
import '../features/subscription/presentation/providers/play_billing_provider.dart';
import 'theme/app_theme.dart';

class MyApp extends ConsumerStatefulWidget {
  const MyApp({required this.router, super.key});

  final GoRouter router;

  @override
  ConsumerState<MyApp> createState() => _MyAppState();
}

class _MyAppState extends ConsumerState<MyApp> with WidgetsBindingObserver {
  StreamSubscription<AuthState>? _authSubscription;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _authSubscription = Supabase.instance.client.auth.onAuthStateChange.listen((
      event,
    ) {
      if (usesPlayBilling &&
          (event.event == AuthChangeEvent.signedIn ||
              event.event == AuthChangeEvent.signedOut)) {
        ref.invalidate(playBillingProvider);
      }
      if (event.session != null) {
        unawaited(ref.read(settingsProvider.notifier).reloadFromRemote());
      }
    });
    // Uncomment to block screenshots and screen recordings on Android and iOS.
    // unawaited(ScreenCaptureProtection.acquire());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_authSubscription?.cancel());
    unawaited(ScreenCaptureProtection.release());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (usesPlayBilling && state == AppLifecycleState.resumed) {
      unawaited(ref.read(playBillingProvider.notifier).recover());
    }
  }

  @override
  Widget build(BuildContext context) {
    if (usesPlayBilling) ref.watch(playBillingProvider);
    return MaterialApp.router(
      debugShowCheckedModeBanner: false,
      title: 'Song List',
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: ThemeMode.system,
      routerConfig: widget.router,
    );
  }
}
