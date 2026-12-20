import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ark_survival/ark_store.dart';
import 'package:ark_survival/main.dart';

void main() {
  testWidgets('dashboard opens the notes tool', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(ArkApp(store: await ArkStore.open()));
    expect(find.text('Offline by design'), findsOneWidget);
    await tester.tap(find.text('Notes').last);
    await tester.pumpAndSettle();
    expect(find.text('No notes yet'), findsOneWidget);
  });
}
