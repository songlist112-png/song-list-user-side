import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_app/app/theme/app_colors.dart';
import 'package:my_app/app/theme/app_theme.dart';
import 'package:my_app/features/boards/presentation/widgets/menu_bottom_sheet.dart';
import 'package:my_app/shared/models/artist.dart';

void main() {
  testWidgets('only user-owned artists expose management actions', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: MenuBottomSheet(
            showArtist: true,
            showBpm: false,
            viewMode: false,
            wideColumns: false,
            artists: const [
              Artist(id: 'user', name: 'User Artist'),
              Artist(id: 'admin', name: 'Admin Artist', canEdit: false),
            ],
            labels: const [],
            onShowArtistChanged: (_) async => true,
            onShowBpmChanged: (_) async => true,
            onViewModeChanged: (_) {},
            onWideColumnsChanged: (_) {},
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
      ProviderScope(
        child: MaterialApp(
          home: MenuBottomSheet(
            readOnly: true,
            showArtist: true,
            showBpm: false,
            viewMode: true,
            wideColumns: false,
            artists: const [Artist(id: 'artist', name: 'Artist')],
            labels: const [],
            onShowArtistChanged: (_) async => true,
            onShowBpmChanged: (_) async => true,
            onViewModeChanged: (_) {},
            onWideColumnsChanged: (_) {},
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

    final switches = tester.widgetList<Switch>(find.byType(Switch)).toList();
    expect(switches, hasLength(4));
    expect(switches.every((control) => control.onChanged != null), isTrue);
    expect(find.text('Add Artist'), findsNothing);
    expect(find.byTooltip('Edit'), findsNothing);
  });

  testWidgets('menu follows changes to system appearance', (tester) async {
    final dispatcher = tester.binding.platformDispatcher;
    dispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(dispatcher.clearPlatformBrightnessTestValue);

    await tester.pumpWidget(
      ProviderScope(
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
      ProviderScope(
        child: MaterialApp(
          home: MenuBottomSheet(
            showArtist: true,
            showBpm: false,
            viewMode: false,
            wideColumns: false,
            artists: const [],
            labels: const [],
            onShowArtistChanged: (_) async => true,
            onShowBpmChanged: (_) async => true,
            onViewModeChanged: (enabled) => viewMode = enabled,
            onWideColumnsChanged: (_) {},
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
      ProviderScope(
        child: MaterialApp(
          home: MenuBottomSheet(
            showArtist: true,
            showBpm: false,
            viewMode: false,
            wideColumns: false,
            artists: const [],
            labels: const [],
            onShowArtistChanged: (_) async => true,
            onShowBpmChanged: (_) async => true,
            onViewModeChanged: (_) {},
            onWideColumnsChanged: (enabled) => wideColumns = enabled,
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
        ProviderScope(child: MaterialApp(home: _buildMenuBottomSheet())),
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
  artists: const [],
  labels: const [],
  onShowArtistChanged: (_) async => true,
  onShowBpmChanged: (_) async => true,
  onViewModeChanged: (_) {},
  onWideColumnsChanged: (_) {},
  onAddArtist: () {},
  onRemoveArtist: (_) async {},
  onUpdateArtist: (_) {},
  onAddLabel: () {},
  onUpdateLabel: (_) {},
  onRemoveLabel: (_) async {},
);
