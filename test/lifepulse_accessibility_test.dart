import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bloodonor/config/theme/app_theme.dart';
import 'package:bloodonor/shared/widgets/request_card.dart';
import 'package:bloodonor/shared/widgets/lifepulse.dart';
import 'package:bloodonor/shared/models/blood_request.dart';
import 'package:bloodonor/shared/models/enums.dart';

double contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return ((x > y ? x : y) + .05) / ((x > y ? y : x) + .05);
}

void main() {
  for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
    test(
      '${theme.brightness.name} scheme text and primary controls meet 4.5:1',
      () {
        final s = theme.colorScheme;
        for (final pair in [
          (s.onSurface, s.surface),
          (s.onSurfaceVariant, s.surface),
          (s.onPrimary, s.primary),
          (s.onPrimaryContainer, s.primaryContainer),
        ]) {
          expect(contrast(pair.$1, pair.$2), greaterThanOrEqualTo(4.5));
        }
      },
    );
  }
  testWidgets('request information remains readable at large text scale', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 1000),
            textScaler: TextScaler.linear(2),
            disableAnimations: true,
          ),
          child: Scaffold(
            body: LifePulsePage(
              padding: EdgeInsets.zero,
              child: RequestCard(
                request: BloodRequest(
                  id: 'qa',
                  hospitalId: 'qa',
                  bloodGroup: BloodGroup.ab,
                  rhFactor: RhFactor.negative,
                  units: 2,
                  urgency: Urgency.critical,
                  createdAt: DateTime(2026),
                ),
                onTap: () {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('View request'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
