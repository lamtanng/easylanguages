import 'package:easy_languages/main.dart' as app;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('real local database opens and widget guidance is reachable', (
    tester,
  ) async {
    app.main();
    await tester.pumpAndSettle();
    expect(find.text('at my desk'), findsOneWidget);
    await tester.tap(find.text('Widget'));
    await tester.pumpAndSettle();
    expect(find.text('Gặp lại điều vừa học.'), findsOneWidget);
    // WidgetKit, voice availability and the OS lock screen are checked manually
    // on a signed physical-device build; this test does not claim to cover them.
  });
}
