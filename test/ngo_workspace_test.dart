import 'package:bloodonor/features/ngo/data/ngo_service.dart';
import 'package:bloodonor/features/ngo/presentation/ngo_home.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class StubNgoService implements NgoService {
  StubNgoService(this.load);

  final Future<NgoWorkspace?> Function() load;

  @override
  Future<NgoWorkspace?> loadWorkspace() => load();
}

void main() {
  testWidgets(
    'shows saved organization and camp after retrying a fetch error',
    (tester) async {
      var calls = 0;
      final service = StubNgoService(() async {
        if (++calls == 1) throw StateError('Synthetic fetch failure');
        return NgoWorkspace(
          name: 'Community Volunteers',
          city: 'Hyderabad',
          verified: false,
          camps: [
            NgoCamp(
              title: 'Community centre drive',
              description: null,
              date: DateTime(2026, 11, 25),
              city: 'Hyderabad',
            ),
          ],
        );
      });

      await tester.pumpWidget(MaterialApp(home: NgoHome(service: service)));
      await tester.pumpAndSettle();
      expect(find.text('Could not load your organization'), findsOneWidget);
      expect(find.text('No organization profile linked'), findsNothing);

      await tester.tap(find.byTooltip('Refresh'));
      await tester.pumpAndSettle();
      expect(find.text('Community Volunteers'), findsOneWidget);
      expect(find.text('Not verified'), findsOneWidget);
      expect(find.text('Community centre drive'), findsOneWidget);
      expect(find.text('Could not load your organization'), findsNothing);
    },
  );

  testWidgets(
    'reports a missing NGO profile without inventing an organization',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(home: NgoHome(service: StubNgoService(() async => null))),
      );
      await tester.pumpAndSettle();
      expect(find.text('No organization profile linked'), findsOneWidget);
      expect(find.text('No camps recorded'), findsNothing);
    },
  );
}
