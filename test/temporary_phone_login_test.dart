import 'package:bloodonor/features/auth/logic/demo_provider.dart';
import 'package:bloodonor/features/auth/presentation/temporary_phone_login_screen.dart';
import 'package:bloodonor/features/donor/logic/donor_provider.dart';
import 'package:bloodonor/features/hospital/logic/hospital_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  test('temporary login is opt-in', () {
    expect(TemporaryPhoneLoginScreen.enabled, isFalse);
  });

  for (final hospital in [false, true]) {
    testWidgets(
      'local code opens ${hospital ? 'hospital' : 'donor'} without Supabase',
      (tester) async {
        final demo = DemoProvider();
        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider.value(value: demo),
              ChangeNotifierProvider(create: (_) => DonorProvider()),
              ChangeNotifierProvider(create: (_) => HospitalProvider()),
            ],
            child: const MaterialApp(home: TemporaryPhoneLoginScreen()),
          ),
        );
        await tester.enterText(
          find.byKey(const ValueKey('temporary-phone')),
          '+91 12345 67890',
        );
        if (hospital) {
          await tester.ensureVisible(find.text('Donor').last);
          await tester.tap(find.text('Donor').last);
          await tester.pumpAndSettle();
          await tester.tap(find.text('Hospital').last);
          await tester.pumpAndSettle();
        }
        await tester.ensureVisible(find.text('Continue'));
        await tester.tap(find.text('Continue'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('temporary-code')),
          '911234',
        );
        await tester.ensureVisible(find.text('Verify'));
        await tester.tap(find.text('Verify'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Incorrect code.'), findsOneWidget);
        expect(demo.isDemoMode, isFalse);
        await tester.enterText(
          find.byKey(const ValueKey('temporary-code')),
          '123456',
        );
        await tester.tap(find.text('Verify'));
        await tester.pumpAndSettle();
        expect(find.text('BlooDonor · Demo'), findsOneWidget);
        expect(demo.isDemoMode, isTrue);
        expect(tester.takeException(), isNull);
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(demo.isDemoMode, isFalse);
        expect(find.byKey(const ValueKey('temporary-phone')), findsOneWidget);
        expect(find.byKey(const ValueKey('temporary-code')), findsNothing);
        await tester.pumpWidget(const SizedBox());
        demo.dispose();
      },
    );
  }
}
