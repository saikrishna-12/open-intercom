import 'package:flutter_test/flutter_test.dart';
import 'package:open_intercom/main.dart';

void main() {
  testWidgets('Home screen shows create and QR join', (tester) async {
    await tester.pumpWidget(const OpenIntercomApp());
    expect(find.text('OpenIntercom'), findsWidgets);
    expect(find.text('Create room (become host)'), findsOneWidget);
    expect(find.text('Scan QR to join'), findsOneWidget);
    expect(find.textContaining('Join'), findsWidgets);
    expect(find.text('Help & voice commands'), findsOneWidget);
  });
}
