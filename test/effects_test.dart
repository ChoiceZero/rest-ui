import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rest_ui/ui/effects.dart';

void main() {
  testWidgets('FxTime requests no frames between its capped ticks', (tester) async {
    var builds = 0;
    await tester.pumpWidget(FxTime(
      fps: 10,
      builder: (context, seconds) => ValueListenableBuilder<double>(
        valueListenable: seconds,
        builder: (context, _, _) {
          builds++;
          return const SizedBox();
        },
      ),
    ));
    await tester.pump(const Duration(milliseconds: 16)); // first tick
    final afterTick = builds;

    // Until the 100 ms interval is nearly up, nothing asks for a frame, so
    // the scene is not composited again on every vsync.
    await tester.pump(const Duration(milliseconds: 50));
    expect(SchedulerBinding.instance.hasScheduledFrame, isFalse);
    expect(builds, afterTick);

    // Then it ticks again.
    await tester.pump(const Duration(milliseconds: 60));
    expect(builds, afterTick + 1);
  });
}
