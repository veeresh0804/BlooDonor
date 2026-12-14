import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:bloodonor/config/theme/app_theme.dart';
import 'package:bloodonor/features/auth/logic/auth_provider.dart';
import 'package:bloodonor/features/auth/presentation/auth_gate.dart';
import 'package:bloodonor/features/auth/presentation/login_screen.dart';
import 'package:bloodonor/features/auth/presentation/otp_screen.dart';
import 'package:bloodonor/features/auth/presentation/register_screen.dart';
import 'package:bloodonor/features/auth/presentation/complete_profile_screen.dart';

class DesignAuth extends ChangeNotifier implements AuthProvider {
  int sendCalls = 0, verifyCalls = 0;
  bool loading = false;
  String? failure;
  @override
  bool get isLoading => loading;
  @override
  String? get error => failure;
  @override
  Future<bool> sendOtp(String phone) async {
    sendCalls++;
    return false;
  }

  @override
  Future<bool> verifyOtp(String token) async {
    verifyCalls++;
    return false;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  Future<void> show(
    WidgetTester tester,
    Widget child,
    DesignAuth auth, {
    double width = 390,
    bool dark = false,
  }) async {
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: MaterialApp(
          theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
          home: child,
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
  }

  for (final width in [360.0, 1440.0]) {
    for (final dark in [false, true]) {
      testWidgets('auth flows fit $width and dark=$dark', (tester) async {
        final auth = DesignAuth();
        for (final page in [
          const LoginScreen(),
          const RegisterScreen(),
          const OtpScreen(phone: '+919000000001'),
          const RegisterOtpScreen(phone: '+919000000001', name: 'Synthetic'),
          CompleteProfileScreen(onCompleted: () {}),
        ]) {
          await show(tester, page, auth, width: width, dark: dark);
          expect(find.text('BlooDonor'), findsWidgets);
          expect(tester.takeException(), isNull);
        }
        await tester.pumpWidget(const SizedBox());
        auth.dispose();
      });
    }
  }
  testWidgets('invalid phone stays on login and does not call OTP provider', (
    tester,
  ) async {
    final auth = DesignAuth();
    await show(tester, const LoginScreen(), auth);
    await tester.enterText(find.byType(TextFormField), '123');
    await tester.ensureVisible(find.text('Send OTP'));
    await tester.tap(find.text('Send OTP'));
    await tester.pump();
    expect(auth.sendCalls, 0);
    expect(find.byType(OtpScreen), findsNothing);
  });
  testWidgets(
    'non-numeric six-character OTP is rejected before provider call',
    (tester) async {
      final auth = DesignAuth();
      await show(tester, const OtpScreen(phone: '+919000000001'), auth);
      await tester.enterText(find.byType(TextFormField), 'abcdef');
      await tester.ensureVisible(find.text('Verify'));
      await tester.tap(find.text('Verify'));
      await tester.pump();
      expect(find.text('OTP must be 6 digits'), findsOneWidget);
      expect(auth.verifyCalls, 0);
    },
  );
  testWidgets(
    'provider failure is visible and loading disables OTP submission',
    (tester) async {
      final auth = DesignAuth()
        ..failure = 'Unable to send code'
        ..loading = true;
      await show(tester, const LoginScreen(), auth);
      expect(find.text('Unable to send code'), findsOneWidget);
      final button = tester.widget<FilledButton>(find.byType(FilledButton));
      expect(button.onPressed, isNull);
    },
  );
  testWidgets('unconfigured startup clearly labels demo on a small viewport', (
    tester,
  ) async {
    final auth = DesignAuth();
    await show(tester, const AuthGate(), auth, width: 360);
    expect(find.text('DEMO MODE'), findsOneWidget);
    expect(find.text('Enter as Donor'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
