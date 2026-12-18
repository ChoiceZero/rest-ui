import 'dart:async';

import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../burnin/burn_in.dart';
import '../services/calendar.dart';
import '../services/weather.dart';
import '../standby/standby_screen.dart';
import '../standby/tool_pages.dart';
import '../ui/effects.dart';
import '../ui/expressive.dart';
import '../ui/photos.dart';
import '../ui/surfaces.dart';
import '../ui/theme.dart';
import 'settings.dart';

/// Building blocks shared by the setup flow and the settings screen.

/// The backdrop of Settings and About: a tonal surface in Material, as
/// Android's own settings use, and the drifting glass backdrop in glass.
class SettingsBackdrop extends StatelessWidget {
  const SettingsBackdrop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => RestTheme.of(context).glass
      ? RestBackground(child: child)
      : ColoredBox(color: Theme.of(context).colorScheme.surfaceContainerLowest, child: child);
}

/// The pinned title bar's colour: it tints once rows scroll under it.
Color settingsBarColor(BuildContext context) {
  if (RestTheme.of(context).glass) return Colors.black.withValues(alpha: 0.9);
  final scheme = Theme.of(context).colorScheme;
  return WidgetStateColor.resolveWith(
      (s) => s.contains(WidgetState.scrolledUnder) ? scheme.surfaceContainer : scheme.surfaceContainerLowest);
}

/// A row's icon, on a tonal circle in Material as Android's settings draw
/// it, and bare in glass.
class TileIcon extends StatelessWidget {
  const TileIcon(this.icon, {super.key});

  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    if (RestTheme.of(context).glass) return Icon(icon);
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(color: scheme.secondaryContainer, shape: BoxShape.circle),
      child: Icon(icon, size: 22, color: scheme.onSecondaryContainer),
    );
  }
}

/// A titled group of rows. In Material each row is its own card, rounder at
/// the group's ends, as in Material 3 Expressive lists; glass keeps one pane.
class SettingsSection extends StatelessWidget {
  const SettingsSection({super.key, required this.title, required this.children, this.icon});

  final String title;
  final IconData? icon;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final glass = RestTheme.of(context).glass;
    final scheme = Theme.of(context).colorScheme;
    final accent = glass ? Colors.white70 : scheme.primary;
    Widget body;
    if (glass) {
      body = RestPanel(radius: 28, padding: const EdgeInsets.symmetric(vertical: 8), child: Column(children: children));
    } else {
      var color = scheme.surfaceContainer;
      if (RestTheme.of(context).translucent) color = color.withValues(alpha: 0.78);
      body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (var i = 0; i < children.length; i++)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 3),
            child: Material(
              color: color,
              clipBehavior: Clip.antiAlias,
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(i == 0 ? 28 : 8),
                bottom: Radius.circular(i == children.length - 1 ? 28 : 8),
              ),
              child: Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: children[i]),
            ),
          ),
      ]);
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 28),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 20, 10),
          child: Row(children: [
            if (icon != null) ...[
              ShapeBadge(
                shape: WavyShape.cookie(),
                color: glass ? Colors.white.withValues(alpha: 0.16) : scheme.secondaryContainer,
                size: 34,
                child: Icon(icon, size: 18, color: glass ? Colors.white : scheme.onSecondaryContainer),
              ),
              const SizedBox(width: 10),
            ],
            Flexible(child: Text(title, style: displayFont(weight: 700, size: 18, color: accent))),
          ]),
        ),
        body,
      ]),
    );
  }
}

/// A list row whose trailing control sits under the text on narrow screens.
class ControlTile extends StatelessWidget {
  const ControlTile({super.key, required this.title, this.subtitle, this.icon, required this.control});

  final String title;
  final String? subtitle;
  final IconData? icon;
  final Widget control;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final narrow = c.maxWidth < 520;
      final text = ListTile(
        leading: icon == null ? null : TileIcon(icon),
        title: Text(title),
        subtitle: subtitle == null ? null : Text(subtitle!),
        trailing: narrow ? null : control,
      );
      if (!narrow) return text;
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        text,
        Padding(
          padding: EdgeInsets.fromLTRB(icon == null ? 16 : 56, 0, 16, 12),
          child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: control),
        ),
      ]);
    });
  }
}

class Choice<T> extends StatelessWidget {
  const Choice({super.key, required this.value, required this.options, required this.onChanged});

  final T value;
  final Map<T, String> options;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return SegmentedButton<T>(
      showSelectedIcon: false,
      segments: [
        for (final e in options.entries) ButtonSegment(value: e.key, label: Text(e.value)),
      ],
      selected: {value},
      onSelectionChanged: (s) => onChanged(s.first),
    );
  }
}

// ------------------------------------------------------------------ Look

/// Two live previews to pick between Material and liquid glass.
class StylePicker extends StatelessWidget {
  const StylePicker({super.key, required this.controller});

  final SettingsController controller;

  @override
  Widget build(BuildContext context) {
    final s = controller.value;
    final scheme = Theme.of(context).colorScheme;
    Widget option(UiStyle style, String label, IconData icon) {
      final selected = s.uiStyle == style;
      return Expanded(
        child: GestureDetector(
          onTap: () => controller.update((s) => s.copyWith(uiStyle: style)),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(30),
              border: Border.all(
                width: 3,
                color: selected ? (RestTheme.of(context).glass ? Colors.white : scheme.primary) : Colors.transparent,
              ),
            ),
            child: Column(children: [
              AspectRatio(
                aspectRatio: 4 / 3,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: Theme(
                    data: buildTheme(scheme: scheme, style: style),
                    child: const _MiniStandby(),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(icon, size: 18),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ]),
              const SizedBox(height: 6),
            ]),
          ),
        ),
      );
    }

    return Row(children: [
      option(UiStyle.material, 'Material', Icons.palette_outlined),
      const SizedBox(width: 12),
      option(UiStyle.glass, 'Liquid glass', Icons.blur_on_rounded),
    ]);
  }
}

class _MiniStandby extends StatelessWidget {
  const _MiniStandby();

  @override
  Widget build(BuildContext context) {
    final rest = RestTheme.of(context);
    final scheme = Theme.of(context).colorScheme;
    return RestBackground(
      effects: false,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Row(children: [
          Expanded(
            child: RestPanel(
              radius: 18,
              padding: const EdgeInsets.all(8),
              child: Center(
                child: FittedBox(
                  child: Text('9:41', style: rest.clockFont.copyWith(fontSize: 60)),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: RestPanel(
              radius: 18,
              padding: const EdgeInsets.all(8),
              child: FittedBox(
                child: Column(children: [
                  Icon(Icons.sunny, size: 30, color: rest.glass ? Colors.white : scheme.primary),
                  Text('21°', style: rest.clockFont.copyWith(fontSize: 34, color: scheme.onSurface)),
                ]),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

class AccentControls extends StatelessWidget {
  const AccentControls({super.key, required this.controller, required this.dynamicAvailable});

  final SettingsController controller;
  final bool dynamicAvailable;

  @override
  Widget build(BuildContext context) {
    final s = controller.value;
    final useDynamic = dynamicAvailable && s.useDynamicColor;
    final media = AppScope.of(context).media;
    return Column(children: [
      ControlTile(
        icon: Icons.palette_rounded,
        title: 'Colours from',
        control: Choice<ColorSource>(
          value: s.colorSource,
          options: {
            ColorSource.accent: 'Accent',
            if (media.supported && !media.controlsOnly || s.colorSource == ColorSource.albumArt)
              ColorSource.albumArt: 'Album art',
            ColorSource.photo: 'Photo',
          },
          onChanged: (v) => controller.update((s) => s.copyWith(colorSource: v)),
        ),
      ),
      if (dynamicAvailable && s.colorSource == ColorSource.accent)
        SwitchListTile(
          secondary: const TileIcon(Icons.wallpaper_rounded),
          title: const Text('Wallpaper colours'),
          subtitle: const Text('Match your Android theme'),
          value: s.useDynamicColor,
          onChanged: (v) => controller.update((s) => s.copyWith(useDynamicColor: v)),
        ),
      if (!useDynamic && s.colorSource == ColorSource.accent)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: Wrap(spacing: 12, runSpacing: 12, children: [
            for (final seed in accentSeeds)
              _Swatch(
                color: ColorScheme.fromSeed(seedColor: Color(seed), brightness: Brightness.dark).primary,
                selected: s.accentSeed == seed,
                onTap: () => controller.update((s) => s.copyWith(accentSeed: seed)),
              ),
          ]),
        ),
    ]);
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({required this.color, required this.selected, required this.onTap});

  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkResponse(
      onTap: onTap,
      radius: 28,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: selected ? 3 : 0),
        ),
        child: selected ? const Icon(Icons.check_rounded, color: Colors.black87) : null,
      ),
    );
  }
}

// ------------------------------------------------------------------ Burn-in

class BurnInControls extends StatelessWidget {
  const BurnInControls({super.key, required this.controller});

  final SettingsController controller;

  @override
  Widget build(BuildContext context) {
    final s = controller.value;
    return Column(children: [
      SwitchListTile(
        secondary: const TileIcon(Icons.grid_on_rounded),
        title: const Text('Pixel checker mask'),
        subtitle: const Text('Turns off every other pixel and swaps them over time'),
        value: s.checkerEnabled,
        onChanged: (v) => controller.update((s) => s.copyWith(checkerEnabled: v)),
      ),
      if (s.checkerEnabled) ...[
        ControlTile(
          title: 'Checker size',
          subtitle: 'Physical pixels per square',
          control: Choice<int>(
            value: s.checkerCell,
            options: const {1: '1 px', 2: '2 px', 3: '3 px'},
            onChanged: (v) => controller.update((s) => s.copyWith(checkerCell: v)),
          ),
        ),
        ControlTile(
          title: 'Invert every',
          control: Choice<int>(
            value: s.invertMinutes,
            options: const {1: '1 min', 5: '5 min', 15: '15 min', 30: '30 min'},
            onChanged: (v) => controller.update((s) => s.copyWith(invertMinutes: v)),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: CheckerPreview(cell: s.checkerCell),
        ),
      ],
      SwitchListTile(
        secondary: const TileIcon(Icons.open_with_rounded),
        title: const Text('Pixel shift'),
        subtitle: const Text('Slowly moves everything by a few pixels'),
        value: s.pixelShift,
        onChanged: (v) => controller.update((s) => s.copyWith(pixelShift: v)),
      ),
    ]);
  }
}

/// Real-size sample of the checker mask, inverting every 2 s so the swap is
/// visible.
class CheckerPreview extends StatefulWidget {
  const CheckerPreview({super.key, required this.cell});

  final int cell;

  @override
  State<CheckerPreview> createState() => _CheckerPreviewState();
}

class _CheckerPreviewState extends State<CheckerPreview> {
  late final Timer _timer;
  bool _inverted = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 2), (_) => setState(() => _inverted = !_inverted));
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: SizedBox(
        height: 110,
        child: Stack(fit: StackFit.expand, children: [
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: [scheme.primary, scheme.tertiary]),
            ),
            child: Center(
              child: Text('12:00',
                  style: RestTheme.of(context).clockFont.copyWith(fontSize: 64, color: Colors.white)),
            ),
          ),
          CheckerMask(cell: widget.cell, inverted: _inverted),
          Positioned(
            left: 12,
            bottom: 8,
            child: Text(
              _inverted ? 'Pattern B' : 'Pattern A',
              style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
        ]),
      ),
    );
  }
}

// ------------------------------------------------------------------ Calendar

/// Calendar links (.ics) whose events and to-dos show on the Calendar,
/// Info and Tasks pages, with each link's sync state.
class CalendarControls extends StatelessWidget {
  const CalendarControls({super.key, required this.controller});

  final SettingsController controller;

  @override
  Widget build(BuildContext context) {
    final calendar = AppScope.of(context).calendar;
    return ListenableBuilder(
      listenable: calendar,
      builder: (context, _) {
        final feeds = controller.value.calendarFeeds;
        return Column(children: [
          for (final (i, url) in feeds.indexed)
            ListTile(
              leading: const TileIcon(Icons.event_rounded),
              title: Text(Uri.parse(url).host, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text(
                calendar.errors[url] ??
                    (calendar.counts[url] == null ? 'Syncing…' : '${calendar.counts[url]} events · synced'),
                style: calendar.errors.containsKey(url) ? TextStyle(color: Theme.of(context).colorScheme.error) : null,
              ),
              trailing: IconButton(
                tooltip: 'Remove calendar',
                icon: const Icon(Icons.close_rounded),
                onPressed: () => controller.update((s) => s.copyWith(calendarFeeds: [...s.calendarFeeds]..removeAt(i))),
              ),
            ),
          ListTile(
            leading: const TileIcon(Icons.add_rounded),
            title: const Text('Add a calendar'),
            subtitle: const Text('Paste its iCal (.ics) link: Google, Outlook, iCloud and others share one'),
            onTap: () => showDialog<void>(context: context, builder: (_) => _FeedEditor(controller: controller)),
          ),
          if (calendar.web)
            ListTile(
              leading: const TileIcon(Icons.swap_horiz_rounded),
              title: const Text('Calendar proxy'),
              subtitle: Text(controller.value.calendarProxy == null
                  ? 'Browsers can’t read most calendar links. A proxy you host fetches them'
                  : Uri.parse(controller.value.calendarProxy!).host),
              onTap: () => showDialog<void>(context: context, builder: (_) => _ProxyEditor(controller: controller)),
            ),
          if (feeds.isNotEmpty)
            ListTile(
              leading: const TileIcon(Icons.sync_rounded),
              title: const Text('Sync now'),
              subtitle: const Text('Calendars also sync every 15 minutes'),
              onTap: calendar.syncing ? null : calendar.refresh,
            ),
        ]);
      },
    );
  }
}

class _FeedEditor extends StatefulWidget {
  const _FeedEditor({required this.controller});

  final SettingsController controller;

  @override
  State<_FeedEditor> createState() => _FeedEditorState();
}

class _FeedEditorState extends State<_FeedEditor> {
  final _url = TextEditingController();
  String? _error;

  void _save() {
    final url = normalizeFeedUrl(_url.text);
    if (url == null) {
      setState(() => _error = 'Paste a link that starts with https:// or webcal://');
      return;
    }
    widget.controller.update((s) => s.copyWith(calendarFeeds: [...s.calendarFeeds.where((f) => f != url), url]));
    Navigator.pop(context);
  }

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Add a calendar'),
        content: SizedBox(
          width: 420,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text(
              'In Google Calendar: Settings → your calendar → Secret address in iCal format. '
              'The link is private: anyone who has it can read the calendar.',
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _url,
              autofocus: true,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(labelText: 'Calendar link', hintText: 'https://…/basic.ics', errorText: _error),
              onSubmitted: (_) => _save(),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: _save, child: const Text('Add')),
        ],
      );
}

class _ProxyEditor extends StatefulWidget {
  const _ProxyEditor({required this.controller});

  final SettingsController controller;

  @override
  State<_ProxyEditor> createState() => _ProxyEditorState();
}

class _ProxyEditorState extends State<_ProxyEditor> {
  late final _url = TextEditingController(text: widget.controller.value.calendarProxy ?? '');
  String? _error;

  void _save() {
    final text = _url.text.trim();
    final url = text.isEmpty ? null : normalizeUrl(text);
    if (text.isNotEmpty && url == null) {
      setState(() => _error = 'Enter the proxy’s web address');
      return;
    }
    widget.controller.update((s) => s.copyWith(calendarProxy: () => url));
    Navigator.pop(context);
  }

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Calendar proxy'),
        content: SizedBox(
          width: 420,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text(
              'Your calendar links pass through this proxy, so use one you run yourself. '
              'The repo’s tool/calendar-proxy folder has one to put on Cloudflare Workers for free. '
              'Leave it empty for none.',
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _url,
              autofocus: true,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(
                labelText: 'Proxy address',
                hintText: 'https://calendar-proxy.you.workers.dev',
                errorText: _error,
              ),
              onSubmitted: (_) => _save(),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: _save, child: const Text('Save')),
        ],
      );
}

// ------------------------------------------------------------------ Location

class LocationTile extends StatelessWidget {
  const LocationTile({super.key, required this.controller});

  final SettingsController controller;

  @override
  Widget build(BuildContext context) {
    final place = controller.value.place;
    return ListTile(
      leading: TileIcon(place == null ? Icons.my_location_rounded : Icons.place_rounded),
      title: const Text('Weather location'),
      subtitle: Text(place?.name ?? 'Device location'),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: () => showLocationPicker(context, controller),
    );
  }
}

Future<void> showLocationPicker(BuildContext context, SettingsController controller) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: Theme.of(context).colorScheme.surfaceContainerLow,
    builder: (_) => _LocationPicker(controller: controller, weather: AppScope.of(context).weather),
  );
}

class _LocationPicker extends StatefulWidget {
  const _LocationPicker({required this.controller, required this.weather});

  final SettingsController controller;
  final WeatherService weather;

  @override
  State<_LocationPicker> createState() => _LocationPickerState();
}

class _LocationPickerState extends State<_LocationPicker> {
  final _query = TextEditingController();
  Timer? _debounce;
  List<Place> _results = const [];
  bool _searching = false;
  String? _message;

  void _onQuery(String q) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      setState(() => _searching = true);
      List<Place> results = const [];
      try {
        results = await WeatherService.searchPlaces(q);
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _results = results;
        _searching = false;
      });
    });
  }

  Future<void> _useDevice() async {
    final ok = await WeatherService.requestLocation();
    if (!mounted) return;
    if (!ok) {
      setState(() => _message = 'Location permission was not granted. Search for a city instead.');
      return;
    }
    widget.controller.update((s) => s.copyWith(place: () => null));
    widget.weather.refresh();
    Navigator.pop(context);
  }

  void _pick(Place p) {
    widget.controller.update((s) => s.copyWith(place: () => p));
    Navigator.pop(context);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.8),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              controller: _query,
              autofocus: true,
              onChanged: _onQuery,
              decoration: InputDecoration(
                hintText: 'Search city',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _searching
                    ? const Padding(
                        padding: EdgeInsets.all(14),
                        child: SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                      )
                    : null,
                filled: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(28), borderSide: BorderSide.none),
              ),
            ),
          ),
          const SizedBox(height: 8),
          ListTile(
            leading: const TileIcon(Icons.my_location_rounded),
            title: const Text('Use device location'),
            subtitle: _message == null ? null : Text(_message!),
            onTap: _useDevice,
          ),
          const Divider(height: 1),
          Flexible(
            child: ListView(shrinkWrap: true, children: [
              for (final p in _results)
                ListTile(leading: const TileIcon(Icons.place_outlined), title: Text(p.name), onTap: () => _pick(p)),
            ]),
          ),
          const SizedBox(height: 16),
        ]),
      ),
    );
  }
}

// ------------------------------------------------------------------ Music

class MusicAccessTile extends StatelessWidget {
  const MusicAccessTile({super.key});

  @override
  Widget build(BuildContext context) {
    final media = AppScope.of(context).media;
    if (!media.supported) return const SizedBox.shrink();
    if (media.controlsOnly) {
      return const ListTile(
        leading: TileIcon(Icons.music_note_rounded),
        title: Text('Now playing'),
        subtitle: Text('Plays, pauses and skips whatever app is playing. Titles come from players '
            'that broadcast them (in Spotify, turn on Device broadcast status); artwork is found online.'),
      );
    }
    return ListenableBuilder(
      listenable: media,
      builder: (context, _) => ListTile(
        leading: const TileIcon(Icons.music_note_rounded),
        title: const Text('Now playing'),
        subtitle: Text(media.hasAccess
            ? 'Notification access granted'
            : 'Needs notification access to read the active media session'),
        trailing: media.hasAccess
            ? const Icon(Icons.check_circle_rounded)
            : FilledButton.tonal(onPressed: media.openAccessSettings, child: const Text('Grant')),
        onTap: media.hasAccess ? media.openAccessSettings : null,
      ),
    );
  }
}

// ------------------------------------------------------------------ Effects

class BackgroundControls extends StatelessWidget {
  const BackgroundControls({super.key, required this.controller});

  final SettingsController controller;

  @override
  Widget build(BuildContext context) {
    final s = controller.value;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: Wrap(spacing: 8, runSpacing: 8, children: [
          for (final fx in BackgroundFx.values)
            ChoiceChip(
              avatar: Icon(fx.icon, size: 18),
              label: Text(fx.label),
              selected: s.backgroundFx == fx,
              showCheckmark: false,
              onSelected: (_) => controller.update((s) => s.copyWith(backgroundFx: fx)),
            ),
        ]),
      ),
      if (s.backgroundFx != BackgroundFx.off)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: FxPreview(settings: s),
        ),
      if (s.backgroundFx == BackgroundFx.photo || controller.value.pages.contains(StandbyPage.scenery))
        ListTile(
          leading: const TileIcon(Icons.photo_library_rounded),
          title: const Text('Landscape photo'),
          subtitle: Text(
            findPhoto(s.scenePhoto, AppScope.of(context).photos.photos)?.title ??
                'Auto — changes with the time of day',
          ),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => showPhotoPicker(context, controller),
        ),
      ControlTile(
        icon: Icons.swipe_rounded,
        title: 'Page transition',
        control: Choice<PageTransition>(
          value: s.pageTransition,
          options: {for (final t in PageTransition.values) t: t.label},
          onChanged: (v) => controller.update((s) => s.copyWith(pageTransition: v)),
        ),
      ),
      SwitchListTile(
        secondary: const TileIcon(Icons.animation_rounded),
        title: const Text('Motion effects'),
        subtitle: const Text('Rolling digits and photo drift'),
        value: s.motion,
        onChanged: (v) => controller.update((s) => s.copyWith(motion: v)),
      ),
    ]);
  }
}

// ------------------------------------------------------------------ Pages

class PagesControls extends StatelessWidget {
  const PagesControls({super.key, required this.controller});

  final SettingsController controller;

  @override
  Widget build(BuildContext context) {
    final enabled = controller.value.pages;
    final media = AppScope.of(context).media;
    return Column(children: [
      for (final page in StandbyPage.values)
        if (page != StandbyPage.nowPlaying || media.supported)
        SwitchListTile(
          secondary: TileIcon(page.icon),
          title: Text(page.label),
          subtitle: page == StandbyPage.nowPlaying && media.playsFiles
              ? const Text('Plays audio files from this device')
              : null,
          value: enabled.contains(page),
          // Keep at least one page.
          onChanged: enabled.length == 1 && enabled.contains(page)
              ? null
              : (on) => controller.update(
                    (s) => s.copyWith(pages: on ? [...s.pages, page] : s.pages.where((p) => p != page).toList()),
                  ),
        ),
    ]);
  }
}

// ------------------------------------------------------------------ Timers

class TimerControls extends StatelessWidget {
  const TimerControls({super.key, required this.controller});

  final SettingsController controller;

  @override
  Widget build(BuildContext context) {
    final s = controller.value;
    Widget stepper(int value, String unit, int min, int max, Settings Function(Settings, int) apply) {
      return Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton(
          onPressed: value > min ? () => controller.update((s) => apply(s, value - 1)) : null,
          icon: const Icon(Icons.remove_rounded),
        ),
        SizedBox(width: 64, child: Text('$value $unit', textAlign: TextAlign.center)),
        IconButton(
          onPressed: value < max ? () => controller.update((s) => apply(s, value + 1)) : null,
          icon: const Icon(Icons.add_rounded),
        ),
      ]);
    }

    return Column(children: [
      SwitchListTile(
        secondary: const TileIcon(Icons.notifications_active_rounded),
        title: const Text('Chime'),
        subtitle: const Text('Play a sound when a timer or Pomodoro phase ends'),
        value: s.sounds,
        onChanged: (v) => controller.update((s) => s.copyWith(sounds: v)),
      ),
      ControlTile(
        icon: Icons.psychology_rounded,
        title: 'Focus',
        control: stepper(s.pomodoroFocus, 'min', 1, 120, (s, v) => s.copyWith(pomodoroFocus: v)),
      ),
      ControlTile(
        icon: Icons.local_cafe_rounded,
        title: 'Short break',
        control: stepper(s.pomodoroShort, 'min', 1, 60, (s, v) => s.copyWith(pomodoroShort: v)),
      ),
      ControlTile(
        icon: Icons.weekend_rounded,
        title: 'Long break',
        control: stepper(s.pomodoroLong, 'min', 1, 60, (s, v) => s.copyWith(pomodoroLong: v)),
      ),
      ControlTile(
        icon: Icons.repeat_rounded,
        title: 'Sessions before long break',
        control: stepper(s.pomodoroRounds, '', 1, 12, (s, v) => s.copyWith(pomodoroRounds: v)),
      ),
      SwitchListTile(
        secondary: const TileIcon(Icons.fast_forward_rounded),
        title: const Text('Auto-start next phase'),
        value: s.pomodoroAutoStart,
        onChanged: (v) => controller.update((s) => s.copyWith(pomodoroAutoStart: v)),
      ),
    ]);
  }
}
