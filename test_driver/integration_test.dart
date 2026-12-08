// Runs an integration test in a release build, where R8 shrinks the Kotlin
// side and Google's libraries as it does for users (docs/gotchas.md):
//   flutter drive --release --driver test_driver/integration_test.dart \
//     --target integration_test/ocr_device_test.dart -d emulator-5554
import 'package:integration_test/integration_test_driver.dart';

Future<void> main() => integrationDriver();
