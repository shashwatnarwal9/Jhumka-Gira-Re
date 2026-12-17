import 'package:flutter_test/flutter_test.dart';
import 'package:jhumka_gira_re/presentation/app.dart';

void main() {
  testWidgets('app starts and shows its name', (tester) async {
    await tester.pumpWidget(const JhumkaApp());
    expect(find.text('Jhumka Gira Re'), findsOneWidget);
  });
}
