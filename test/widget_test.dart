import 'package:flutter_test/flutter_test.dart';
import 'package:phone_accessories/main.dart';

void main() {
  testWidgets('Shows Firebase setup screen when Firebase is not configured',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const PhoneAccessoriesPosApp(firebaseReady: false),
    );

    expect(find.text('Connect Your Firebase Project'), findsOneWidget);
  });
}
