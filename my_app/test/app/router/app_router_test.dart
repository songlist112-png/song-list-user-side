import 'package:flutter_test/flutter_test.dart';
import 'package:my_app/app/router/app_router.dart';
import 'package:go_router/go_router.dart';

void main() {
  test('billing, settings and deletion remain outside paid content gates', () {
    final router = createAppRouter();
    addTearDown(router.dispose);
    final publicAndAccountPaths = router.configuration.routes
        .whereType<GoRoute>()
        .map((route) => route.path);
    expect(
      publicAndAccountPaths,
      containsAll([
        '/subscription',
        '/settings',
        '/account/delete',
        '/privacy',
        '/terms',
      ]),
    );
    final gatedPaths = router.configuration.routes
        .whereType<ShellRoute>()
        .single
        .routes
        .whereType<GoRoute>()
        .map((route) => route.path);
    expect(gatedPaths, containsAll(['/', '/board/:id']));
    expect(gatedPaths, isNot(contains('/subscription')));
  });
  test('uses selector when no board was remembered', () {
    expect(restoredBoardLocation(null), '/');
    expect(restoredBoardLocation('  '), '/');
  });

  test('builds restored board startup location', () {
    final location = Uri.parse(restoredBoardLocation('board-id'));

    expect(location.path, '/board/board-id');
    expect(location.queryParameters['restored'], 'true');
  });
}
