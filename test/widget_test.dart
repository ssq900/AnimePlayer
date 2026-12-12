import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Flutter widget test harness is configured', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: Text('AnimePlayer test harness')),
    ));
    expect(find.text('AnimePlayer test harness'), findsOneWidget);
  });
}
