import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glide_mobile/main.dart';
import 'package:glide_mobile/theme/glide_theme.dart';
import 'package:glide_mobile/widgets/glide_ui.dart';

void main() {
  testWidgets('GlideAppShell shows visible splash immediately', (tester) async {
    await tester.pumpWidget(const GlideAppShell());
    await tester.pump();

    expect(find.text('Glide'), findsOneWidget);
    expect(find.byType(AppIconMark), findsOneWidget);
  });

  testWidgets('borderless sections lay out inside a scroll view', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildGlideTheme(true),
        home: Scaffold(
          body: ListView(
            children: const [
              GlideCard(child: Text('Route content')),
              GlideCard(selected: true, child: Text('Selected route')),
              PrimaryButton(label: 'Continue'),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('Route content'), findsOneWidget);
    expect(find.text('Continue'), findsOneWidget);
  });
}
