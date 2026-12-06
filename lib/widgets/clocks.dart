
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../app_scope.dart';
import '../settings/settings.dart';
import '../ui/theme.dart';
import 'common.dart';

String formatTime(DateTime t, {required bool use24h}) =>
    DateFormat(use24h ? 'HH:mm' : 'h:mm').format(t);

String formatDate(DateTime t) => DateFormat('EEEE, d MMMM').format(t);

/// Large digital time with the date underneath.
class DigitalClock extends StatelessWidget {
  const DigitalClock({super.key, required this.settings, this.showDate = true});

  final Settings settings;
  final bool showDate;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final rest = RestTheme.of(context);
    final scheme = Theme.of(context).colorScheme;
    return TickBuilder(
      clock: scope.clock,
      precision: settings.showSeconds ? TickPrecision.second : TickPrecision.minute,
      builder: (context, now) {
        final secondary = rest.glass ? Colors.white60 : scheme.onSurfaceVariant;
        return FittedBox(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                RollingText(
                  formatTime(now, use24h: settings.use24h),
                  animate: settings.motion,
                  style: rest.clockFont.copyWith(
                    fontSize: 200,
                    height: 1,
                    letterSpacing: rest.glass ? -6 : -4,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                if (settings.showSeconds)
                  RollingText(
                    DateFormat(':ss').format(now),
                    animate: settings.motion,
                    style: rest.clockFont.copyWith(
                      fontSize: 72,
                      color: secondary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                if (!settings.use24h)
                  Padding(
                    padding: const EdgeInsets.only(left: 12),
                    child: Text(
                      DateFormat('a').format(now),
                      style: rest.clockFont.copyWith(fontSize: 48, color: secondary),
                    ),
                  ),
              ],
            ),
            if (showDate)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  formatDate(now),
                  style: TextStyle(fontSize: 34, color: secondary, fontWeight: FontWeight.w500),
                ),
              ),
          ]),
        );
      },
    );
  }
}

