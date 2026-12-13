import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vt_design/vt_design.dart';

/// Pumps [child] inside a themed `MaterialApp` and `Scaffold`, aligned to
/// the top of the screen at full width.
///
/// [size] sets the screen size in logical pixels; [textScale] the system
/// text size (2 is 200%).
Future<void> pumpVt(
  WidgetTester tester,
  Widget child, {
  Brightness brightness = Brightness.light,
  double textScale = 1,
  Size? size,
}) async {
  if (size != null) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
  }
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildVtTheme(brightness),
      builder: (context, app) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: app!,
      ),
      home: Scaffold(
        body: SafeArea(
          child: Align(alignment: Alignment.topCenter, child: child),
        ),
      ),
    ),
  );
}
