import 'dart:io';

void main() {
  final app = Directory.fromUri(Platform.script.resolve('../../my_app/'));
  final result = Process.runSync(Platform.resolvedExecutable, [
    File.fromUri(app.uri.resolve('tool/check_workflows.dart')).path,
  ], workingDirectory: app.path);
  stdout.write(result.stdout);
  stderr.write(result.stderr);
  exitCode = result.exitCode;
}
