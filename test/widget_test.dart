// test/widget_test.dart

import 'package:flutter_test/flutter_test.dart';
import 'package:medsync/main.dart';

void main() {
  testWidgets('MedSync app loads successfully', (WidgetTester tester) async {
    await tester.pumpWidget(const MedSyncApp());

    expect(find.byType(MedSyncApp), findsOneWidget);
  });
}
