import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:my_app/features/boards/data/board_repository.dart';
import 'package:my_app/features/boards/data/last_board_store.dart';
import 'package:my_app/features/boards/presentation/pages/board_route_page.dart';
import 'package:my_app/features/boards/presentation/pages/board_view_page.dart';
import 'package:my_app/features/boards/presentation/widgets/song_card_widget.dart';
import 'package:my_app/features/boards/presentation/widgets/song_column_widget.dart';
import 'package:my_app/features/settings/domain/entities/user_preferences.dart';
import 'package:my_app/features/settings/domain/repositories/settings_repository.dart';
import 'package:my_app/features/settings/presentation/providers/settings_provider.dart';
import 'package:my_app/features/songs/presentation/pages/add_edit_song_page.dart';
import 'package:my_app/shared/models/artist.dart';
import 'package:my_app/shared/models/label.dart';
import 'package:my_app/shared/models/song.dart';
import 'package:my_app/shared/models/song_column.dart';
import 'package:my_app/shared/models/song_list.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockBoardRepository extends Mock implements BoardRepository {}

class _MockSettingsRepository extends Mock implements SettingsRepository {}

class _MockLastBoardStore extends Mock implements LastBoardStore {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('glass clears text but keeps results until back closes search', (
    tester,
  ) async {
    await _pumpBoardPage(tester);

    await tester.tap(find.byTooltip('Search'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'Amazing');
    await tester.pump();

    expect(find.text('Amazing Grace'), findsOneWidget);
    expect(find.text('Way Maker'), findsNothing);

    await tester.tap(find.byTooltip('Search songs'));
    await tester.pumpAndSettle();

    expect(
      tester.widget<TextField>(find.byType(TextField)).controller?.text,
      '',
    );
    expect(find.text('Amazing Grace'), findsOneWidget);
    expect(find.text('Way Maker'), findsNothing);

    await tester.tap(find.byTooltip('Cancel search'));
    await tester.pump();

    expect(find.byType(TextField), findsNothing);
    expect(find.text('Amazing Grace'), findsOneWidget);
    expect(find.text('Way Maker'), findsOneWidget);

    await tester.tap(find.byTooltip('Search'));
    await tester.pump();

    expect(
      tester.widget<TextField>(find.byType(TextField)).controller?.text,
      '',
    );
  });

  testWidgets('expanded lyrics stay open across different searches', (
    tester,
  ) async {
    await _pumpBoardPage(tester);

    await tester.tap(find.byTooltip('Search'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'Amazing');
    await tester.pump();
    await tester.tap(
      find.descendant(
        of: find.byType(SongColumnWidget),
        matching: find.text('Amazing Grace'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Amazing lyrics'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Way');
    await tester.pump();
    expect(
      find.descendant(
        of: find.byType(SongColumnWidget),
        matching: find.text('Amazing Grace'),
      ),
      findsOneWidget,
    );
    expect(find.text('Amazing lyrics'), findsOneWidget);
    final wayMakerSong = find.descendant(
      of: find.byType(SongColumnWidget),
      matching: find.text('Way Maker'),
    );
    expect(wayMakerSong, findsOneWidget);

    await tester.tap(wayMakerSong);
    await tester.pumpAndSettle();
    expect(find.text('Way lyrics'), findsOneWidget);
  });

  testWidgets('search centers the column containing the matched song', (
    tester,
  ) async {
    await _pumpBoardPage(
      tester,
      additionalColumns: const [
        SongColumn(
          id: 'worship',
          title: 'Worship',
          songs: [Song(id: 'build-my-life', title: 'Build My Life')],
        ),
      ],
    );

    await tester.tap(find.text('Amazing Grace'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Search'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'Build My Life');
    await tester.pumpAndSettle();

    final controller = tester
        .widget<PageView>(find.byType(PageView))
        .controller!;
    expect(controller.page, 1);
    expect(find.text('Build My Life'), findsWidgets);
  });

  testWidgets('search suggestions scroll above keyboard without overflow', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 640);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetViewInsets);
    await _pumpBoardPage(
      tester,
      additionalSongs: List.generate(
        8,
        (index) => Song(id: 'history-$index', title: 'History song $index'),
      ),
    );

    await tester.tap(find.byTooltip('Search'));
    tester.view.viewInsets = const FakeViewPadding(bottom: 320);
    await tester.pump();
    final columnTopBeforeSuggestions = tester
        .getTopLeft(find.byType(SongColumnWidget))
        .dy;
    await tester.enterText(find.byType(TextField), 'History');
    await tester.pump(const Duration(milliseconds: 301));

    expect(
      find.byKey(const ValueKey('search-suggestions-card')),
      findsOneWidget,
    );
    expect(find.widgetWithText(ListTile, 'History song 0'), findsOneWidget);
    expect(
      tester.getTopLeft(find.byType(SongColumnWidget)).dy,
      columnTopBeforeSuggestions,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('owned board offers song management only for owned songs', (
    tester,
  ) async {
    await _pumpBoardPage(
      tester,
      canEdit: true,
      additionalSongs: const [
        Song(
          id: 'admin-song',
          title: 'Admin song',
          creatorType: SongCreatorType.admin,
        ),
      ],
    );

    expect(find.text('Add another column'), findsOneWidget);
    expect(find.text('Add song'), findsOneWidget);
    expect(find.byTooltip('Manage Admin song'), findsNothing);
    final card = find.widgetWithText(SongCardWidget, 'Amazing Grace');
    expect(
      tester.getSize(card).height,
      greaterThanOrEqualTo(kMinInteractiveDimension),
    );
    await tester.tap(find.text('Amazing Grace'));
    await tester.pumpAndSettle();

    expect(find.text('Amazing lyrics'), findsOneWidget);
    expect(find.byType(AddEditSongPage), findsNothing);
    expect(find.byType(EditableText), findsNothing);

    await tester.tap(find.byTooltip('Manage Amazing Grace'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit song'));
    await tester.pumpAndSettle();
    expect(find.byType(AddEditSongPage), findsOneWidget);
  });

  testWidgets('empty personal board settings show shared artists and labels', (
    tester,
  ) async {
    await _pumpBoardPage(
      tester,
      board: SongList(
        id: 'board',
        ownerId: 'user',
        name: 'My new board',
        createdAt: DateTime.utc(2026),
        artists: const [
          Artist(id: 'artist', name: 'Shared artist', canEdit: false),
        ],
        labels: const [
          Label(id: 'label', name: 'Shared label', canEdit: false),
        ],
      ),
    );
    expect(find.text('No columns yet'), findsOneWidget);
    await tester.tap(find.byTooltip('Board settings'));
    await tester.pumpAndSettle();
    expect(find.text('Shared artist'), findsOneWidget);
    expect(find.text('Shared label'), findsOneWidget);
  });

  testWidgets('add song creates and selects a personal artist and label', (
    tester,
  ) async {
    registerFallbackValue(const Song(id: 'fallback', title: 'Fallback'));
    final repository = await _pumpBoardPage(
      tester,
      canEdit: true,
      stubLabelCreation: true,
    );
    when(
      () => repository.createArtist('My Artist'),
    ).thenAnswer((_) async => const Artist(id: 'my-artist', name: 'My Artist'));
    when(
      () => repository.createSong('favorites', any(), 2),
    ).thenAnswer((call) async => call.positionalArguments[1] as Song);

    await tester.tap(find.text('Add song'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Enter song title'),
      'My song',
    );
    await tester.tap(find.byTooltip('Add new artist'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(
      find.widgetWithText(TextField, 'Artist name'),
      'My Artist',
    );
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    expect(find.text('My Artist'), findsOneWidget);

    final addLabel = find.byTooltip('Add new label');
    await tester.ensureVisible(addLabel);
    await tester.tap(addLabel);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(
      find.widgetWithText(TextField, 'Label name'),
      'Worship',
    );
    await tester.tap(find.text('Save Label'));
    await tester.pumpAndSettle();
    expect(find.text('Worship'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    verify(() => repository.createArtist('My Artist')).called(1);
    verify(
      () => repository.createLabel('board', 'Worship', Colors.blue),
    ).called(1);
    final saved =
        verify(
              () => repository.createSong('favorites', captureAny(), 2),
            ).captured.single
            as Song;
    expect(saved.artistName, 'My Artist');
    expect(saved.labels, ['worship-label']);
  });

  testWidgets('user can add the first column to a personal board', (
    tester,
  ) async {
    var board = SongList(
      id: 'board',
      ownerId: 'user',
      name: 'My board',
      createdAt: DateTime.utc(2026),
    );
    final repository = await _pumpBoardPage(tester, board: board);
    when(() => repository.fetchBoard('board')).thenAnswer((_) async => board);
    when(() => repository.createColumn('board', 'Favorites', 0)).thenAnswer((
      _,
    ) async {
      const column = SongColumn(id: 'favorites', title: 'Favorites');
      board = board.copyWith(columns: [column]);
      return column;
    });

    final addColumnButton = find.widgetWithText(
      FilledButton,
      'Add another column',
    );
    await tester.tap(addColumnButton);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Favorites');
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();

    verify(() => repository.createColumn('board', 'Favorites', 0)).called(1);
    expect(find.text('Favorites'), findsOneWidget);
    expect(find.text('Add song'), findsOneWidget);
    expect(
      find.descendant(of: find.byType(AppBar), matching: addColumnButton),
      findsNothing,
    );
    final columnFinder = find.byType(SongColumnWidget);
    final column = tester.getRect(columnFinder);
    final button = tester.getRect(addColumnButton);
    expect(button.top, closeTo(column.top, 1));
    expect(button.left, greaterThan(column.right));
    expect(button.width, closeTo(column.width, 1));
    final columnSurface = tester.widget<Container>(
      find.descendant(of: columnFinder, matching: find.byType(Container)).first,
    );
    expect(
      tester
          .widget<FilledButton>(addColumnButton)
          .style
          ?.backgroundColor
          ?.resolve({}),
      (columnSurface.decoration! as BoxDecoration).color,
    );

    await tester.fling(find.byType(PageView), const Offset(-700, 0), 1000);
    await tester.pumpAndSettle();
    await tester.tap(addColumnButton);
    await tester.pumpAndSettle();
    expect(
      find.widgetWithText(AlertDialog, 'Add another column'),
      findsOneWidget,
    );
  });

  for (final screenSize in [const Size(320, 640), const Size(1024, 800)]) {
    testWidgets('wraps full titles above system navigation on $screenSize', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = screenSize;
      tester.view.padding = const FakeViewPadding(bottom: 32);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetPadding);

      const longTitle =
          'A long song title that keeps going so the entire name wraps across '
          'multiple lines on phones and stays readable on tablets even with a '
          'long subtitle from the original live recording of the performance';
      await _pumpBoardPage(
        tester,
        additionalSongs: const [Song(id: 'long', title: longTitle)],
      );

      final title = find.text(longTitle);
      expect(
        tester.getSize(title).height,
        greaterThan(tester.getSize(find.text('Amazing Grace')).height),
      );
      expect(tester.widget<Text>(title).maxLines, isNull);
      expect(
        tester.getBottomRight(find.byType(PageView)).dy,
        lessThanOrEqualTo(screenSize.height - 32),
      );
      expect(
        tester.getSize(find.byType(SongColumnWidget)).width,
        closeTo(screenSize.width * 0.8 - 10, 0.1),
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('menu label creation waits for route teardown', (tester) async {
    final repository = await _pumpBoardPage(
      tester,
      canEdit: true,
      stubLabelCreation: true,
    );

    await tester.tap(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.byIcon(Icons.more_vert),
      ),
    );
    await tester.pumpAndSettle();
    final addLabelButton = find.text('Add Label');
    await tester.scrollUntilVisible(
      addLabelButton,
      300,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(addLabelButton);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(
      find.widgetWithText(TextField, 'Label name'),
      'Worship',
    );
    await tester.tap(find.text('Save Label'));
    await tester.pumpAndSettle();

    verify(
      () => repository.createLabel('board', 'Worship', Colors.blue),
    ).called(1);
    expect(find.text('Worship'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('uses persisted wide column preference', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 800);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await _pumpBoardPage(
      tester,
      canEdit: true,
      preferences: const UserPreferences(viewMode: true, wideSongColumns: true),
    );

    final pager = tester.widget<PageView>(find.byType(PageView));
    expect(pager.controller?.viewportFraction, 0.96);
  });

  testWidgets('Show Labels hides and restores labels on song cards', (
    tester,
  ) async {
    await _pumpBoardPage(
      tester,
      board: SongList(
        id: 'board',
        ownerId: 'admin',
        name: 'Admin board',
        canEdit: false,
        createdAt: DateTime.utc(2026),
        labels: const [Label(id: 'label', name: 'Worship', canEdit: false)],
        columns: const [
          SongColumn(
            id: 'column',
            title: 'Songs',
            songs: [
              Song(id: 'song', title: 'Labelled song', labels: ['label']),
            ],
          ),
        ],
      ),
      preferences: const UserPreferences(showLabels: false),
    );
    expect(find.text('Labelled song'), findsOneWidget);
    expect(find.text('Worship'), findsNothing);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(BoardViewPage)),
    );
    await container.read(settingsProvider.notifier).updateShowLabels(true);
    await tester.pumpAndSettle();
    expect(find.text('Worship'), findsOneWidget);
  });

  testWidgets('board back clears remembered board and opens selector', (
    tester,
  ) async {
    final store = _MockLastBoardStore();
    when(store.clear).thenAnswer((_) async {});
    await _pumpRoutedBoardPage(tester, store: store);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    expect(find.text('Board selector'), findsOneWidget);
    verify(store.clear).called(1);
  });

  testWidgets('system back clears remembered board and opens selector', (
    tester,
  ) async {
    final store = _MockLastBoardStore();
    when(store.clear).thenAnswer((_) async {});
    await _pumpRoutedBoardPage(tester, store: store);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text('Board selector'), findsOneWidget);
    verify(store.clear).called(1);
  });

  testWidgets('missing restored board clears state and opens selector', (
    tester,
  ) async {
    final store = _MockLastBoardStore();
    when(store.clear).thenAnswer((_) async {});
    await _pumpRoutedBoardPage(
      tester,
      store: store,
      restored: true,
      loadError: StateError('Board not available offline'),
    );

    expect(find.text('Board selector'), findsOneWidget);
    verify(store.clear).called(1);
  });

  testWidgets('restored board opens remembered column', (tester) async {
    final store = _MockLastBoardStore();
    when(store.clear).thenAnswer((_) async {});
    when(store.readColumnIndex).thenAnswer((_) async => 1);
    when(() => store.saveColumnIndex(any())).thenAnswer((_) async {});
    await _pumpRoutedBoardPage(tester, store: store, stubColumnStore: false);

    final controller = tester
        .widget<PageView>(find.byType(PageView))
        .controller!;
    expect(controller.page, 1);
  });
}

Future<_MockBoardRepository> _pumpBoardPage(
  WidgetTester tester, {
  SongList? board,
  List<Song> additionalSongs = const [],
  List<SongColumn> additionalColumns = const [],
  bool canEdit = false,
  bool stubLabelCreation = false,
  UserPreferences preferences = const UserPreferences(),
}) async {
  SharedPreferences.setMockInitialValues({});
  final boardChanges = StreamController<void>();
  addTearDown(boardChanges.close);
  final boardRepository = _MockBoardRepository();
  final settingsRepository = _MockSettingsRepository();
  final lastBoardStore = _MockLastBoardStore();
  when(lastBoardStore.readColumnIndex).thenAnswer((_) async => 0);
  when(() => lastBoardStore.saveColumnIndex(any())).thenAnswer((_) async {});
  when(boardRepository.watchChanges).thenAnswer((_) => boardChanges.stream);
  when(() => boardRepository.fetchBoard('board')).thenAnswer(
    (_) async =>
        board ??
        SongList(
          id: 'board',
          ownerId: 'user',
          name: 'Set List',
          canEdit: canEdit,
          columns: [
            SongColumn(
              id: 'favorites',
              title: 'Favorites',
              songs: <Song>[
                const Song(
                  id: 'amazing-grace',
                  title: 'Amazing Grace',
                  lyrics: 'Amazing lyrics',
                ),
                const Song(
                  id: 'way-maker',
                  title: 'Way Maker',
                  lyrics: 'Way lyrics',
                ),
                ...additionalSongs,
              ],
            ),
            ...additionalColumns,
          ],
          createdAt: DateTime.utc(2026),
        ),
  );
  if (stubLabelCreation) {
    when(
      () => boardRepository.createLabel('board', 'Worship', Colors.blue),
    ).thenAnswer(
      (_) async => const Label(id: 'worship-label', name: 'Worship'),
    );
  }
  when(
    () => settingsRepository.load(preferRemote: any(named: 'preferRemote')),
  ).thenAnswer((_) async => preferences);
  registerFallbackValue(preferences);
  when(() => settingsRepository.save(any())).thenAnswer((_) async {});

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        boardRepositoryProvider.overrideWithValue(boardRepository),
        settingsRepositoryProvider.overrideWithValue(settingsRepository),
        lastBoardStoreProvider.overrideWithValue(lastBoardStore),
      ],
      child: const MaterialApp(home: BoardViewPage(boardId: 'board')),
    ),
  );
  await tester.pumpAndSettle();
  return boardRepository;
}

Future<void> _pumpRoutedBoardPage(
  WidgetTester tester, {
  required LastBoardStore store,
  bool restored = false,
  StateError? loadError,
  bool stubColumnStore = true,
}) async {
  SharedPreferences.setMockInitialValues({});
  final boardChanges = StreamController<void>();
  addTearDown(boardChanges.close);
  final boardRepository = _MockBoardRepository();
  final settingsRepository = _MockSettingsRepository();
  when(boardRepository.watchChanges).thenAnswer((_) => boardChanges.stream);
  when(() => boardRepository.fetchBoard('board')).thenAnswer((_) async {
    if (loadError != null) throw loadError;
    return _board();
  });
  when(
    () => settingsRepository.load(preferRemote: any(named: 'preferRemote')),
  ).thenAnswer((_) async => const UserPreferences());
  if (stubColumnStore) {
    when(store.readColumnIndex).thenAnswer((_) async => 0);
    when(() => store.saveColumnIndex(any())).thenAnswer((_) async {});
  }
  final router = GoRouter(
    initialLocation: restored ? '/board/board?restored=true' : '/board/board',
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => const Scaffold(body: Text('Board selector')),
      ),
      GoRoute(
        path: '/board/:id',
        builder: (_, state) => BoardRoutePage(
          boardId: state.pathParameters['id']!,
          restoredFromPreviousSession:
              state.uri.queryParameters['restored'] == 'true',
        ),
      ),
    ],
  );
  addTearDown(router.dispose);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        boardRepositoryProvider.overrideWithValue(boardRepository),
        settingsRepositoryProvider.overrideWithValue(settingsRepository),
        lastBoardStoreProvider.overrideWithValue(store),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
}

SongList _board() => SongList(
  id: 'board',
  ownerId: 'user',
  name: 'Set List',
  canEdit: false,
  columns: const [
    SongColumn(
      id: 'favorites',
      title: 'Favorites',
      songs: [
        Song(id: 'amazing-grace', title: 'Amazing Grace'),
        Song(id: 'way-maker', title: 'Way Maker'),
      ],
    ),
    SongColumn(
      id: 'encore',
      title: 'Encore',
      songs: [Song(id: 'firm-foundation', title: 'Firm Foundation')],
    ),
  ],
  createdAt: DateTime.utc(2026),
);
