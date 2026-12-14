import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bloodonor/main.dart';
import 'package:bloodonor/features/auth/logic/auth_provider.dart';
import 'package:bloodonor/features/donor/logic/donor_provider.dart';
import 'package:bloodonor/features/hospital/logic/hospital_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'default providers can be constructed without initializing Supabase',
    () {
      final auth = AuthProvider();
      final donor = DonorProvider();
      final hospital = HospitalProvider();
      auth.dispose();
      donor.dispose();
      hospital.dispose();
    },
  );

  for (final role in ['Donor', 'Hospital']) {
    testWidgets('real unconfigured app opens $role demo without a backend', (
      tester,
    ) async {
      await tester.pumpWidget(const BlooDonorApp());
      await tester.pumpAndSettle();
      expect(find.text('DEMO MODE'), findsOneWidget);
      final button = find.text('Enter as $role');
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.text('BlooDonor · Demo'), findsOneWidget);
      expect(find.textContaining('No requests'), findsOneWidget);
      expect(find.text('Hospital Profile'), findsNothing);
      expect(tester.takeException(), isNull);
      final context = tester.element(find.text('BlooDonor · Demo'));
      Navigator.of(context).pop();
      await tester.pumpAndSettle();
      expect(find.text('DEMO MODE'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
