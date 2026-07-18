import 'package:integration_test/integration_test.dart';

import 'import_and_play_test.dart';
import 'store_screenshot_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  registerImportAndPlaybackIntegrationTest();
  registerStoreScreenshotIntegrationTest();
}
