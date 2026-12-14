import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bloodonor/features/community/presentation/community_sos_screen.dart';
import 'package:bloodonor/shared/models/blood_request.dart';
import 'package:bloodonor/shared/models/enums.dart';

void main() {
  final request = BloodRequest(
    id: 'req',
    hospitalId: 'hospital',
    bloodGroup: BloodGroup.a,
    rhFactor: RhFactor.positive,
    units: 1,
    urgency: Urgency.critical,
    createdAt: DateTime(2026),
  );

  Future<void> fill(WidgetTester tester) async {
    await tester.enterText(find.byType(TextFormField).at(0), 'Test Person');
    await tester.enterText(find.byType(TextFormField).at(1), '98765 43210');
    await tester.ensureVisible(find.byType(CheckboxListTile));
    await tester.tap(find.byType(CheckboxListTile));
    await tester.ensureVisible(find.byType(ElevatedButton));
    await tester.pump();
  }

  testWidgets('success appears only after persistence completes', (
    tester,
  ) async {
    final saved = Completer<void>();
    var calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: CommunitySosScreen(
          request: request,
          hospitalName: 'Test Hospital',
          submitLead: (id, name, phone) {
            calls++;
            expect(id, 'req');
            expect(name, 'Test Person');
            expect(phone, '+919876543210');
            return saved.future;
          },
        ),
      ),
    );
    await fill(tester);
    await tester.tap(find.byType(ElevatedButton));
    await tester.pump();
    expect(find.text('Lead Submitted!'), findsNothing);
    expect(
      tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed,
      isNull,
    );
    saved.complete();
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(find.text('Lead Submitted!'), findsOneWidget);
  });

  testWidgets('failure offers retry without success', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: CommunitySosScreen(
          request: request,
          hospitalName: 'Test Hospital',
          submitLead: (id, name, phone) async => throw StateError('offline'),
        ),
      ),
    );
    await fill(tester);
    await tester.tap(find.byType(ElevatedButton));
    await tester.pumpAndSettle();
    expect(find.text('Lead Submitted!'), findsNothing);
    expect(find.textContaining('Could not save the lead'), findsOneWidget);
    expect(
      tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed,
      isNotNull,
    );
  });
}
