// Runs every device test from one build:
//   flutter test integration_test/all_test.dart -d <device> \
//     --dart-define=USE_EMULATORS=true
import 'change_test.dart' as change;
import 'prediction_test.dart' as prediction;
import 'priority_test.dart' as priority;
import 'queue_test.dart' as queue;
import 'status_test.dart' as status;

void main() {
  queue.main();
  priority.main();
  prediction.main();
  status.main();
  change.main();
}
