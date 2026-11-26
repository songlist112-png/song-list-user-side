import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_app/features/account/presentation/pages/account_deletion_page.dart';

void main() {
  testWidgets('requires confirmation and reports durable request accurately', (
    tester,
  ) async {
    var calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: AccountDeletionPage(
          requestDeletion: () async {
            calls++;
            return DateTime.utc(2026, 11, 17);
          },
        ),
      ),
    );
    final button = find.widgetWithText(FilledButton, 'Submit deletion request');
    expect(tester.widget<FilledButton>(button).onPressed, isNull);
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pump();
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(find.text('Deletion request received'), findsOneWidget);
    expect(find.textContaining('not been deleted yet'), findsOneWidget);
    expect(find.text('Account deleted'), findsNothing);
  });
  testWidgets('server failure stays retryable and never claims receipt', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: AccountDeletionPage(
          requestDeletion: () async {
            throw StateError('offline');
          },
        ),
      ),
    );
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pump();
    await tester.tap(find.text('Submit deletion request'));
    await tester.pumpAndSettle();
    expect(find.text('Deletion request received'), findsNothing);
    expect(find.textContaining('Could not submit'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Submit deletion request'),
          )
          .onPressed,
      isNotNull,
    );
  });
}
