import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grabitt/app.dart';
import 'package:grabitt/pages/splash_page.dart';

void main() {
  for (final width in [320.0, 350.0]) {
    testWidgets('GraBiTT starts with large text at ${width}dp', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 640);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await tester.pumpWidget(const MyApp());
      final splash = find.byType(SplashPage);
      expect(splash, findsOneWidget);
      final scale = MediaQuery.textScalerOf(tester.element(splash));
      expect(scale.scale(1), width < 350 ? 1.05 : 1.15);

      // Dispose before the delayed sign-in check and drain its timer.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1200));
    });
  }
}
