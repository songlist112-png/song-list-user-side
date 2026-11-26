import 'dart:io';
import 'package:yaml/yaml.dart';

void validateAndroidWorkflow(String source) {
  final workflow = loadYaml(source);
  if (workflow is! YamlMap || workflow['jobs'] is! YamlMap) {
    throw const FormatException('Workflow must define jobs');
  }
  final jobs = workflow['jobs'] as YamlMap;
  if (jobs.length != 1 || jobs.values.single is! YamlMap) {
    throw const FormatException('Expected one Android build job');
  }
  final steps = (jobs.values.single as YamlMap)['steps'];
  if (steps is! YamlList) throw const FormatException('Missing build steps');
  final namedSteps = steps.whereType<YamlMap>();
  final build = namedSteps.where((step) => step['name'] == 'Build AAB');
  if (build.length != 1 ||
      !(build.single['run'] as String? ?? '').contains(
        '--dart-define-from-file=dart_defines.ci.json',
      ) ||
      !namedSteps.any((step) => step['name'] == 'Validate source') ||
      !namedSteps.any(
        (step) => step['name'] == 'Configure public app settings',
      ) ||
      !source.contains('--package_name "com.takas.songlistapp"') ||
      source.contains('com.example.myapp') ||
      !source.contains('node --experimental-strip-types --test')) {
    throw const FormatException(
      'Android package, configuration or validation wiring is missing',
    );
  }
}

void main() {
  final root = Directory.fromUri(Platform.script.resolve('../../'));
  for (final name in ['android-internal.yml', 'android-production.yml']) {
    validateAndroidWorkflow(
      File.fromUri(
        root.uri.resolve('.github/workflows/$name'),
      ).readAsStringSync(),
    );
    stdout.writeln('$name: parsed and release configuration verified');
  }
}
