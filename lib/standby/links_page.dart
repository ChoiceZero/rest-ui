import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_scope.dart';
import '../settings/settings.dart';
import '../ui/expressive.dart';
import '../ui/surfaces.dart';
import '../ui/theme.dart';

/// Shortcuts to favorite websites. Tap one to open it, long-press to edit it.
class LinksPage extends StatelessWidget {
  const LinksPage({super.key, required this.settings});

  final Settings settings;

  @override
  Widget build(BuildContext context) {
    final links = settings.links;
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(32, 24, 32, 64),
        child: Center(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Favorite links', style: Theme.of(context).textTheme.displaySmall),
                const SizedBox(height: 6),
                Text(
                  links.isEmpty ? 'Add the sites you open most.' : 'Tap to open · long-press to edit',
                  style: TextStyle(fontSize: 16, color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 24),
                Wrap(
                  spacing: 16,
                  runSpacing: 16,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final (i, link) in links.indexed)
                      _LinkTile(
                        link: link,
                        index: i,
                        onTap: () => launchUrl(Uri.parse(link.url), mode: LaunchMode.externalApplication),
                        onLongPress: () => showLinkEditor(context, index: i),
                      ),
                    _AddTile(onTap: () => showLinkEditor(context)),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

const _tileSize = Size(236, 196);

/// Shapes and colours the link badges cycle through.
const _badgeShapes = [WavyShape.cookie(), WavyShape.clover(), WavyShape.sunny(), StadiumBorder()];

class _LinkTile extends StatelessWidget {
  const _LinkTile({required this.link, required this.index, required this.onTap, required this.onLongPress});

  final FavoriteLink link;
  final int index;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final glass = RestTheme.of(context).glass;
    final host = Uri.parse(link.url).host.replaceFirst(RegExp(r'^www\.'), '');
    final initial = (link.name.trim().isEmpty ? host : link.name.trim()).characters.first.toUpperCase();
    return _Tile(
      tooltip: link.url,
      onTap: onTap,
      onLongPress: onLongPress,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ShapeBadge(
            shape: _badgeShapes[index % _badgeShapes.length],
            size: 72,
            color: glass ? Colors.white24 : [scheme.primaryContainer, scheme.tertiaryContainer, scheme.secondaryContainer][index % 3],
            child: Text(
              initial,
              style: displayFont(
                weight: 800,
                size: 32,
                color: glass
                    ? Colors.white
                    : [scheme.onPrimaryContainer, scheme.onTertiaryContainer, scheme.onSecondaryContainer][index % 3],
              ),
            ),
          ),
          const Spacer(),
          Text(
            link.name.trim().isEmpty ? host : link.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: displayFont(weight: 700, size: 22, color: scheme.onSurface),
          ),
          Text(
            host,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _AddTile extends StatelessWidget {
  const _AddTile({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return _Tile(
      tooltip: 'Add link',
      onTap: onTap,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.add_rounded, size: 44, color: color),
            const SizedBox(height: 6),
            Text(
              'Add link',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: color),
            ),
          ],
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.tooltip, required this.onTap, this.onLongPress, required this.child});

  final String tooltip;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SizedBox.fromSize(
      size: _tileSize,
      child: RestPanel(
        radius: 36,
        padding: EdgeInsets.zero,
        child: Material(
          type: MaterialType.transparency,
          child: Tooltip(
            message: tooltip,
            child: InkWell(
              onTap: onTap,
              onLongPress: onLongPress,
              child: Padding(padding: const EdgeInsets.all(22), child: child),
            ),
          ),
        ),
      ),
    );
  }
}

/// Adds a link, or edits (and can remove) the one at [index].
Future<void> showLinkEditor(BuildContext context, {int? index}) {
  final controller = AppScope.of(context).settings;
  return showDialog(
    context: context,
    builder: (_) => _LinkEditor(controller: controller, index: index),
  );
}

class _LinkEditor extends StatefulWidget {
  const _LinkEditor({required this.controller, this.index});

  final SettingsController controller;
  final int? index;

  @override
  State<_LinkEditor> createState() => _LinkEditorState();
}

class _LinkEditorState extends State<_LinkEditor> {
  late final FavoriteLink? _original = widget.index == null ? null : widget.controller.value.links[widget.index!];
  late final _name = TextEditingController(text: _original?.name ?? '');
  late final _url = TextEditingController(text: _original?.url ?? '');
  String? _error;

  void _save() {
    final url = normalizeUrl(_url.text);
    if (url == null) {
      setState(() => _error = 'Enter a web address, like example.com');
      return;
    }
    final host = Uri.parse(url).host.replaceFirst(RegExp(r'^www\.'), '');
    final link = FavoriteLink(name: _name.text.trim().isEmpty ? host : _name.text.trim(), url: url);
    final i = widget.index;
    widget.controller.update(
      (s) => s.copyWith(
        links: i == null ? [...s.links, link] : [for (final (j, l) in s.links.indexed) j == i ? link : l],
      ),
    );
    Navigator.pop(context);
  }

  void _remove() {
    final i = widget.index!;
    widget.controller.update((s) => s.copyWith(links: [...s.links]..removeAt(i)));
    Navigator.pop(context);
  }

  @override
  void dispose() {
    _name.dispose();
    _url.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.index == null ? 'Add link' : 'Edit link'),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _url,
              autofocus: true,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(labelText: 'Web address', hintText: 'example.com', errorText: _error),
              onSubmitted: (_) => _save(),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Name (optional)'),
              onSubmitted: (_) => _save(),
            ),
          ],
        ),
      ),
      actions: [
        if (widget.index != null) TextButton(onPressed: _remove, child: const Text('Remove')),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}
