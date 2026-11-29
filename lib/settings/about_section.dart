import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../app_scope.dart';
import '../ui/theme.dart';
import 'controls.dart';

/// What the app is, which version is running, and where it lives.
class AboutSection extends StatefulWidget {
  const AboutSection({super.key, required this.onRunSetup});

  final VoidCallback onRunSetup;

  @override
  State<AboutSection> createState() => _AboutSectionState();
}

class _AboutSectionState extends State<AboutSection> {
  String? _version;

  @override
  void initState() {
    super.initState();
    PackageInfo.fromPlatform().then((info) {
      if (mounted) setState(() => _version = info.version);
    }, onError: (_) {});
  }

  @override
  Widget build(BuildContext context) {
    final glass = RestTheme.of(context).glass;
    final accent = glass ? Colors.white : Theme.of(context).colorScheme.primary;
    Widget link(IconData icon, String title, String url) => ListTile(
          leading: Icon(icon),
          title: Text(title),
          subtitle: Text(url.replaceFirst('https://', '')),
          trailing: const Icon(Icons.open_in_new_rounded, size: 20),
          onTap: () => openUrl(url),
        );

    return SettingsSection(title: 'About', children: [
      ListTile(
        leading: Icon(Icons.nightlight_round, color: accent, size: 32),
        title: Text(
          _version == null ? 'Rest UI' : 'Rest UI $_version',
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
        ),
        subtitle: const Text('A StandBy-style always-on display.'),
      ),
      link(Icons.code_rounded, 'Source code', repoUrl),
      link(Icons.public_rounded, 'Website', websiteUrl),
      link(Icons.download_rounded, 'Latest release', releasesUrl),
      link(Icons.coffee_rounded, 'Buy me a coffee', coffeeUrl),
      ListTile(
        leading: const Icon(Icons.description_outlined),
        title: const Text('Open-source licenses'),
        onTap: () => showLicensePage(
          context: context,
          applicationName: 'Rest UI',
          applicationVersion: _version,
        ),
      ),
      ListTile(
        leading: const Icon(Icons.restart_alt_rounded),
        title: const Text('Run setup again'),
        onTap: widget.onRunSetup,
      ),
    ]);
  }
}
