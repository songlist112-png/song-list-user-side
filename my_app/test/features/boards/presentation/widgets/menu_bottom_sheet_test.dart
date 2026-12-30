import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_app/app/theme/app_colors.dart';
import 'package:my_app/app/theme/app_theme.dart';
import 'package:my_app/features/boards/presentation/widgets/menu_bottom_sheet.dart';
import 'package:my_app/features/settings/domain/entities/user_preferences.dart';
import 'package:my_app/features/settings/domain/repositories/settings_repository.dart';
import 'package:my_app/features/settings/presentation/providers/settings_provider.dart';
import 'package:my_app/shared/models/artist.dart';

void main() {
  testWidgets('only user-owned artists expose management actions', (
    tester,
  ) async {
    await tester.pumpWidget(
      _withSettings(
        child: MaterialApp(
          home: MenuBottomSheet(
            showArtist: true,
            showBpm: false,
            viewMode: false,
            wideColumns: false,
            showLabels: true,
            artists: const [
              Artist(id: 'user', name: 'User Artist'),
              Artist(id: 'admin', name: 'Admin Artist', canEdit: false),
            ],
            labels: const [],
            onShowArtistChanged: (_) async => true,
            onShowBpmChanged: (_) async => true,
            onViewModeChanged: (_) {},
            onWideColumnsChanged: (_) {},
            onShowLabelsChanged: (_) {},
            onAddArtist: () {},
            onRemoveArtist: (_) async {},
            onUpdateArtist: (_) {},
            onAddLabel: () {},
            onUpdateLabel: (_) {},
            onRemoveLabel: (_) async {},
          ),
        ),
      ),
    );

    await tester.scrollUntilVisible(
      find.text('Admin Artist'),
      200,
      scrollable: find.byType(Scrollable).first,
    );

    expect(find.byTooltip('Edit'), findsOneWidget);
    expect(find.byTooltip('Admin artist · read only'), findsOneWidget);
  });

  testWidgets('admin board keeps display settings but management read only', (
    tester,
  ) async {
    await tester.pumpWidget(
      _withSettings(
        child: MaterialApp(
          home: MenuBottomSheet(
            readOnly: true,
            showArtist: true,
            showBpm: false,
            viewMode: true,
            wideColumns: false,
            showLabels: true,
            artists: const [Artist(id: 'artist', name: 'Artist')],
            labels: const [],
            onShowArtistChanged: (_) async => true,
            onShowBpmChanged: (_) async => true,
            onViewModeChanged: (_) {},
            onWideColumnsChanged: (_) {},
            onShowLabelsChanged: (_) {},
            onAddArtist: () {},
            onRemoveArtist: (_) async {},
            onUpdateArtist: (_) {},
            onAddLabel: () {},
            onUpdateLabel: (_) {},
            onRemoveLabel: (_) async {},
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
    final switches = tester.widgetList<Switch>(find.byType(Switch)).toList();
    expect(switches, hasLength(6));
    expect(switches.every((control) => control.onChanged != null), isTrue);
    expect(find.text('Add Artist'), findsNothing);
    expect(find.byTooltip('Edit'), findsNothing);
  });

  testWidgets('dark mode switch reads and saves the shared preference', (
    tester,
  ) async {
    final repository = _SettingsRepository(
      preferences: const UserPreferences(darkMode: true),
    );
    await tester.pumpWidget(
      _withSettings(
        repository: repository,
        child: MaterialApp(home: _buildMenuBottomSheet()),
      ),
    );
    await tester.pumpAndSettle();

    final tile = find.widgetWithText(SwitchListTile, 'Dark Mode');
    expect(tile, findsOneWidget);
    expect(tester.widget<SwitchListTile>(tile).value, isTrue);

    await tester.tap(find.text('Dark Mode'));
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(tile).value, isFalse);
    expect(repository.preferences.darkMode, isFalse);

    await tester.tap(find.text('Dark Mode'));
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(tile).value, isTrue);
    expect(repository.preferences.darkMode, isTrue);
  });

  testWidgets('menu follows changes to system appearance', (tester) async {
    final dispatcher = tester.binding.platformDispatcher;
    dispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(dispatcher.clearPlatformBrightnessTestValue);

    await tester.pumpWidget(
      _withSettings(
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          home: _buildMenuBottomSheet(),
        ),
      ),
    );

    final scaffold = find.byType(Scaffold).last;
    expect(tester.widget<Scaffold>(scaffold).backgroundColor, AppColors.bgCard);

    dispatcher.platformBrightnessTestValue = Brightness.dark;
    await tester.pumpAndSettle();
    expect(
      tester.widget<Scaffold>(scaffold).backgroundColor,
      AppColors.bgCardDark,
    );
  });

  testWidgets('view mode toggle reports changes', (tester) async {
    bool? viewMode;
    await tester.pumpWidget(
      _withSettings(
        child: MaterialApp(
          home: MenuBottomSheet(
            showArtist: true,
            showBpm: false,
            viewMode: false,
            wideColumns: false,
            showLabels: true,
            artists: const [],
            labels: const [],
            onShowArtistChanged: (_) async => true,
            onShowBpmChanged: (_) async => true,
            onViewModeChanged: (enabled) => viewMode = enabled,
            onWideColumnsChanged: (_) {},
            onShowLabelsChanged: (_) {},
            onAddArtist: () {},
            onRemoveArtist: (_) async {},
            onUpdateArtist: (_) {},
            onAddLabel: () {},
            onUpdateLabel: (_) {},
            onRemoveLabel: (_) async {},
          ),
        ),
      ),
    );

    await tester.tap(find.byType(Switch).first);
    await tester.pump();

    expect(viewMode, isTrue);
    expect(tester.widget<Switch>(find.byType(Switch).first).value, isTrue);
  });

  testWidgets('wide columns toggle reports changes', (tester) async {
    bool? wideColumns;
    await tester.pumpWidget(
      _withSettings(
        child: MaterialApp(
          home: MenuBottomSheet(
            showArtist: true,
            showBpm: false,
            viewMode: false,
            wideColumns: false,
            showLabels: true,
            artists: const [],
            labels: const [],
            onShowArtistChanged: (_) async => true,
            onShowBpmChanged: (_) async => true,
            onViewModeChanged: (_) {},
            onWideColumnsChanged: (enabled) => wideColumns = enabled,
            onShowLabelsChanged: (_) {},
            onAddArtist: () {},
            onRemoveArtist: (_) async {},
            onUpdateArtist: (_) {},
            onAddLabel: () {},
            onUpdateLabel: (_) {},
            onRemoveLabel: (_) async {},
          ),
        ),
      ),
    );

    await tester.tap(find.byType(Switch).at(1));
    await tester.pump();

    expect(wideColumns, isTrue);
    expect(tester.widget<Switch>(find.byType(Switch).at(1)).value, isTrue);
  });

  for (final viewport in const {
    'narrow Android': Size(320, 568),
    'compact iOS': Size(375, 667),
  }.entries) {
    testWidgets('${viewport.key} keeps controls visible and sheet scrollable', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = viewport.value;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        _withSettings(child: MaterialApp(home: _buildMenuBottomSheet())),
      );

      final viewModeSwitch = find.byType(Switch).first;
      final switchBounds = tester.getRect(viewModeSwitch);
      expect(find.text('View Mode'), findsOneWidget);
      expect(switchBounds.left, greaterThanOrEqualTo(0));
      expect(switchBounds.right, lessThanOrEqualTo(viewport.value.width));
      expect(tester.takeException(), isNull);

      await tester.scrollUntilVisible(
        find.text('Add Label'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      expect(find.text('Add Label'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}

MenuBottomSheet _buildMenuBottomSheet() => MenuBottomSheet(
  showArtist: true,
  showBpm: false,
  viewMode: false,
  wideColumns: false,
  showLabels: true,
  artists: const [],
  labels: const [],
  onShowArtistChanged: (_) async => true,
  onShowBpmChanged: (_) async => true,
  onViewModeChanged: (_) {},
  onWideColumnsChanged: (_) {},
  onShowLabelsChanged: (_) {},
  onAddArtist: () {},
  onRemoveArtist: (_) async {},
  onUpdateArtist: (_) {},
  onAddLabel: () {},
  onUpdateLabel: (_) {},
  onRemoveLabel: (_) async {},
);

Widget _withSettings({
  required Widget child,
  _SettingsRepository? repository,
}) => ProviderScope(
  overrides: [
    settingsRepositoryProvider.overrideWithValue(
      repository ?? _SettingsRepository(),
    ),
  ],
  child: child,
);

class _SettingsRepository implements SettingsRepository {
  _SettingsRepository({this.preferences = const UserPreferences()});

  UserPreferences preferences;

  @override
  Future<UserPreferences> load({bool preferRemote = false}) async =>
      preferences;

  @override
  Future<void> save(UserPreferences preferences) async {
    this.preferences = preferences;
  }
}
