import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import '../../tool/check_workflows.dart';

void main() {
  final production = File(
    '../.github/workflows/android-production.yml',
  ).readAsStringSync();
  test('accepts both configured Android workflows', () {
    for (final name in ['android-internal.yml', 'android-production.yml']) {
      expect(
        () => validateAndroidWorkflow(
          File('../.github/workflows/$name').readAsStringSync(),
        ),
        returnsNormally,
      );
    }
  });
  test('rejects wrong package without relying on enabled Dart assertions', () {
    expect(
      () => validateAndroidWorkflow(
        production.replaceAll('com.takas.songlistapp', 'com.example.myapp'),
      ),
      throwsFormatException,
    );
  });
  test('rejects missing public build configuration and source validation', () {
    for (final value in [
      '--dart-define-from-file=dart_defines.ci.json',
      'Validate source',
      'Configure public app settings',
    ]) {
      expect(
        () => validateAndroidWorkflow(production.replaceAll(value, 'removed')),
        throwsFormatException,
      );
    }
  });
  test('rejects missing backend tests and invalid YAML', () {
    expect(
      () => validateAndroidWorkflow(
        production.replaceAll(
          'node --experimental-strip-types --test',
          'removed',
        ),
      ),
      throwsFormatException,
    );
    expect(() => validateAndroidWorkflow('jobs: ['), throwsFormatException);
  });
}
