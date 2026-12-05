import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagewick/core/platform/app_installer.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('pagewick/installer');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  void androidAnswers(Object? Function() answer) =>
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'install');
        return answer();
      });

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('each status from Android becomes an outcome', () async {
    for (final outcome in InstallOutcome.values) {
      androidAnswers(() => outcome.name);
      expect(await AndroidAppInstaller().install('/u.apk'), outcome);
    }
    androidAnswers(() => 'something new');
    expect(
      await AndroidAppInstaller().install('/u.apk'),
      InstallOutcome.failed,
    );
  });

  test('an error from Android is a failed install, not a hang', () async {
    androidAnswers(
      () => throw PlatformException(code: 'busy', message: 'already running'),
    );
    expect(
      await AndroidAppInstaller().install('/u.apk'),
      InstallOutcome.failed,
    );
  });
}
