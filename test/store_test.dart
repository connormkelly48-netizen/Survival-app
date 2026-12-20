import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ark_survival/ark_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test('notes survive reopening and valid backup restore', () async {
    final s = await ArkStore.open();
    s.notes.add({'id': '1', 'title': 'Test', 'body': 'Offline'});
    await s.save();
    expect((await ArkStore.open()).notes.single['body'], 'Offline');
    final backup = s.export();
    s.notes.clear();
    await s.import(backup);
    expect(s.notes.single['title'], 'Test');
  });
  test('rejects invalid backup without replacement', () async {
    final s = await ArkStore.open();
    s.tasks.add({'id':'1','title':'Example','done': true});
    expect(() => s.restore('{"version":1,"notes":[]}'), throwsFormatException);
    expect(s.completedTasks, 1);
  });
}
