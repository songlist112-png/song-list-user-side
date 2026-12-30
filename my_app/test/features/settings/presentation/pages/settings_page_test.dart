import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoActivityIndicator;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:my_app/app/app.dart';
import 'package:my_app/database/local/models/profile.dart';
import 'package:my_app/features/auth/presentation/controllers/auth_controller.dart';
import 'package:my_app/features/profile/providers/current_profile_provider.dart';
import 'package:my_app/features/settings/domain/entities/user_preferences.dart';
import 'package:my_app/features/settings/domain/repositories/settings_repository.dart';
import 'package:my_app/features/settings/presentation/pages/settings_page.dart';
import 'package:my_app/features/settings/presentation/providers/settings_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _SettingsRepository implements SettingsRepository {
  UserPreferences preferences = const UserPreferences();

  @override
  Future<UserPreferences> load({bool preferRemote = false}) async =>
      preferences;

  @override
  Future<void> save(UserPreferences preferences) async {
    this.preferences = preferences;
  }
}

class _MockAuthController extends Mock implements AuthController {}

class _MockSession extends Mock implements Session {}

void main() {
  testWidgets(
    'Dark Mode overrides device appearance and saves both values',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final supabase = await tester.runAsync(
        () => Supabase.initialize(
          url: 'https://example.invalid',
          publishableKey: 'test-key',
          authOptions: const FlutterAuthClientOptions(
            autoRefreshToken: false,
            localStorage: EmptyLocalStorage(),
            detectSessionInUri: false,
          ),
        ),
      );
      addTearDown(supabase!.dispose);
      final repository = _SettingsRepository();
      final auth = _MockAuthController();
      when(() => auth.currentUser).thenReturn(null);
      final platform = tester.binding.platformDispatcher;
      platform.platformBrightnessTestValue = Brightness.dark;
      addTearDown(platform.clearPlatformBrightnessTestValue);

      await _pumpSettings(
        tester,
        repository: repository,
        auth: auth,
        buildApp: (router) => MyApp(router: router),
      );

      final darkMode = find.text('Dark Mode');
      expect(darkMode, findsOneWidget);
      expect(Theme.of(tester.element(darkMode)).brightness, Brightness.light);

      await tester.tap(darkMode);
      await tester.pumpAndSettle();
      expect(Theme.of(tester.element(darkMode)).brightness, Brightness.dark);
      expect(repository.preferences.darkMode, isTrue);

      await tester.tap(darkMode);
      await tester.pumpAndSettle();
      expect(Theme.of(tester.element(darkMode)).brightness, Brightness.light);
      expect(repository.preferences.darkMode, isFalse);
    },
    variant: const TargetPlatformVariant(<TargetPlatform>{TargetPlatform.iOS}),
  );

  testWidgets('shows account and persists all display toggles', (tester) async {
    final repository = _SettingsRepository();
    final auth = _MockAuthController();
    when(() => auth.currentUser).thenReturn(null);

    await _pumpSettings(tester, repository: repository, auth: auth);

    expect(find.text('Taylor Singer'), findsOneWidget);
    expect(find.text('taylor@example.com'), findsOneWidget);
    expect(find.text('View Mode'), findsOneWidget);
    expect(find.text('Wide Song Columns'), findsOneWidget);

    await tester.tap(find.text('View Mode'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Wide Song Columns'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show Labels'));
    await tester.pumpAndSettle();

    expect(repository.preferences.viewMode, isTrue);
    expect(repository.preferences.wideSongColumns, isTrue);
    expect(repository.preferences.showLabels, isFalse);
  });

  testWidgets('Log Out shows a full-screen spinner until login opens', (
    tester,
  ) async {
    final repository = _SettingsRepository();
    final auth = _MockAuthController();
    when(() => auth.currentUser).thenReturn(null);
    final pending = Completer<void>();
    when(auth.signOut).thenAnswer((_) => pending.future);

    await _pumpSettings(tester, repository: repository, auth: auth);
    await _tapLogOut(tester);

    final spinner = find.byType(CupertinoActivityIndicator);
    expect(spinner, findsOneWidget);
    expect(
      tester.widget<CupertinoActivityIndicator>(spinner).color,
      Colors.white,
    );
    expect(tester.getCenter(spinner), const Offset(400, 300));
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Log Out').hitTestable(), findsNothing);
    expect(
      find.byWidgetPredicate(
        (widget) => widget is ModalBarrier && widget.color == Colors.black54,
      ),
      findsOneWidget,
    );
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(spinner, findsOneWidget);

    pending.complete();
    await tester.pumpAndSettle();

    verify(auth.signOut).called(1);
    expect(spinner, findsNothing);
    expect(find.text('Login page'), findsOneWidget);
  });

  testWidgets('failed logout restores settings with a retry message', (
    tester,
  ) async {
    final auth = _MockAuthController();
    when(() => auth.currentUser).thenReturn(null);
    when(() => auth.currentSession).thenReturn(_MockSession());
    final pending = Completer<void>();
    when(auth.signOut).thenAnswer((_) => pending.future);

    await _pumpSettings(tester, repository: _SettingsRepository(), auth: auth);
    await _tapLogOut(tester);

    pending.completeError(StateError('sign-out failed'));
    await tester.pumpAndSettle();

    expect(find.byType(CupertinoActivityIndicator), findsNothing);
    expect(find.text('Log Out'), findsOneWidget);
    expect(find.text('Could not log out. Please try again.'), findsOneWidget);
  });

  testWidgets('failed server logout opens login if local session was cleared', (
    tester,
  ) async {
    final auth = _MockAuthController();
    when(() => auth.currentUser).thenReturn(null);
    when(() => auth.currentSession).thenReturn(null);
    when(auth.signOut).thenAnswer((_) async => throw StateError('offline'));

    await _pumpSettings(tester, repository: _SettingsRepository(), auth: auth);
    await _tapLogOut(tester);
    await tester.pumpAndSettle();

    expect(find.byType(CupertinoActivityIndicator), findsNothing);
    expect(find.text('Login page'), findsOneWidget);
  });
}

Future<void> _tapLogOut(WidgetTester tester) async {
  await tester.scrollUntilVisible(
    find.text('Log Out'),
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.tap(find.text('Log Out'));
  await tester.pump();
}

Future<void> _pumpSettings(
  WidgetTester tester, {
  required _SettingsRepository repository,
  required AuthController auth,
  Widget Function(GoRouter)? buildApp,
}) async {
  final profile = Profile()
    ..userId = 'user'
    ..fullName = 'Taylor Singer'
    ..email = 'taylor@example.com'
    ..role = 'user'
    ..createdAt = DateTime.utc(2026)
    ..updatedAt = DateTime.utc(2026);
  final router = GoRouter(
    initialLocation: '/settings',
    routes: [
      GoRoute(path: '/settings', builder: (_, _) => const SettingsPage()),
      GoRoute(
        path: '/login',
        builder: (_, _) => const Scaffold(body: Text('Login page')),
      ),
    ],
  );
  addTearDown(router.dispose);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        settingsRepositoryProvider.overrideWithValue(repository),
        authControllerProvider.overrideWithValue(auth),
        currentProfileProvider.overrideWith((_) => Stream.value(profile)),
      ],
      child: buildApp?.call(router) ?? MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
}
