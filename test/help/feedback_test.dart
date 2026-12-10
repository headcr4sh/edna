import 'package:edna/help/feedback.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('requests go to the issue tracker of E.D.N.A.', () {
    final url = Uri.parse(ednaIssuesUrl);
    expect(url.scheme, 'https');
    expect(url.host, 'github.com');
    expect(url.pathSegments.last, 'issues');
  });

  testWidgets('the card says what to raise there and links to it', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: EdnaFeedback())),
    );
    expect(find.textContaining('your podcast added'), findsOneWidget);
    expect(find.byKey(const ValueKey('edna-feedback-issues')), findsOneWidget);
  });
}
