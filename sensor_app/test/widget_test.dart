import 'package:flutter_test/flutter_test.dart';
import 'package:sensor_app/main.dart';

void main() {
  testWidgets('App renders', (WidgetTester tester) async {
    await tester.pumpWidget(const SensorApp());
    expect(find.text('Environmental Monitor'), findsOneWidget);
  });
}
