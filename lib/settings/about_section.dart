import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../app_scope.dart';
import '../ui/expressive.dart';
import '../ui/surfaces.dart';
import '../ui/theme.dart';
import 'controls.dart';

const developerUrl = 'https://github.com/ChoiceZero';
const issuesUrl = '$repoUrl/issues';
const photoCreditsUrl = '$repoUrl/blob/main/assets/scenery/CREDITS.md';

Future<String?> _version() => PackageInfo.fromPlatform().then((i) => i.version, onError: (_) => null);

/// The last group in Settings: a card that opens [AboutScreen], and setup.
class AboutSection extends StatelessWidget {
  const AboutSection({super.key, required this.onRunSetup});

  final VoidCallback onRunSetup;

  @override
  Widget build(BuildContext context) {
    final glass = RestTheme.of(context).glass;
    final scheme = Theme.of(context).colorScheme;
    return SettingsSection(title: 'About', icon: Icons.info_outline_rounded, children: [
      FutureBuilder(
        future: _version(),
        builder: (context, v) => ListTile(
          leading: ShapeBadge(
            shape: WavyShape.sunny(),
            color: glass ? Colors.white.withValues(alpha: 0.2) : scheme.primaryContainer,
            size: 48,
            child: Icon(Icons.nightlight_round, color: glass ? Colors.white : scheme.onPrimaryContainer),
          ),
          title: Text(v.data == null ? 'Rest UI' : 'Rest UI ${v.data}', style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: const Text('Developer, source code, donate and legal'),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AboutScreen())),
        ),
      ),
      ListTile(
        leading: const TileIcon(Icons.restart_alt_rounded),
        title: const Text('Run setup again'),
        onTap: onRunSetup,
      ),
    ]);
  }
}

/// What the app is, who makes it, where it lives, how to support it, and
/// what it sends where.
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final glass = RestTheme.of(context).glass;
    final scheme = Theme.of(context).colorScheme;
    final ink = glass ? Colors.white : scheme.onSurface;
    Widget link(IconData icon, String title, String url, {String? subtitle}) => ListTile(
          leading: TileIcon(icon),
          title: Text(title),
          subtitle: Text(subtitle ?? url.replaceFirst('https://', '')),
          trailing: const Icon(Icons.open_in_new_rounded, size: 20),
          onTap: () => openUrl(url),
        );

    return Scaffold(
      backgroundColor: Colors.black,
      body: SettingsBackdrop(
        child: FutureBuilder(
          future: _version(),
          builder: (context, version) => CustomScrollView(slivers: [
            SliverAppBar.large(
              title: const Text('About'),
              backgroundColor: settingsBarColor(context),
              surfaceTintColor: Colors.transparent,
            ),
            SliverSafeArea(
              top: false,
              sliver: SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                sliver: SliverToBoxAdapter(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 720),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Padding(
                          padding: const EdgeInsets.only(bottom: 28),
                          child: RestPanel(
                            radius: 40,
                            padding: const EdgeInsets.all(28),
                            child: Column(children: [
                              ShapeBadge(
                                shape: WavyShape.cookie(),
                                color: glass ? Colors.white.withValues(alpha: 0.2) : scheme.primaryContainer,
                                size: 120,
                                child: Icon(Icons.nightlight_round,
                                    size: 56, color: glass ? Colors.white : scheme.onPrimaryContainer),
                              ),
                              const SizedBox(height: 16),
                              Text('Rest UI', style: displayFont(weight: 800, size: 44, color: ink)),
                              Text(
                                version.data == null ? 'A StandBy-style always-on display' : 'Version ${version.data}',
                                style: TextStyle(color: glass ? Colors.white70 : scheme.onSurfaceVariant),
                              ),
                              const SizedBox(height: 20),
                              Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
                                FilledButton.icon(
                                  onPressed: () => openUrl(repoUrl),
                                  icon: const Icon(Icons.code_rounded),
                                  label: const Text('Source code'),
                                ),
                                FilledButton.tonalIcon(
                                  onPressed: () => openUrl(coffeeUrl),
                                  icon: const Icon(Icons.favorite_rounded),
                                  label: const Text('Donate'),
                                ),
                              ]),
                            ]),
                          ),
                        ),
                        SettingsSection(title: 'Developer', icon: Icons.person_rounded, children: [
                          ListTile(
                            leading: CircleAvatar(
                              backgroundColor: glass ? Colors.white24 : scheme.tertiaryContainer,
                              foregroundColor: glass ? Colors.white : scheme.onTertiaryContainer,
                              child: const Text('C', style: TextStyle(fontWeight: FontWeight.w800)),
                            ),
                            title: const Text('ChoiceZero'),
                            subtitle: const Text('Designs and builds Rest UI'),
                            trailing: const Icon(Icons.open_in_new_rounded, size: 20),
                            onTap: () => openUrl(developerUrl),
                          ),
                        ]),
                        SettingsSection(title: 'Project', icon: Icons.code_rounded, children: [
                          link(Icons.code_rounded, 'Source code', repoUrl),
                          link(Icons.public_rounded, 'Website', websiteUrl),
                          link(Icons.download_rounded, 'Latest release', releasesUrl),
                          link(Icons.bug_report_outlined, 'Report a problem', issuesUrl,
                              subtitle: 'Or ask for a feature'),
                        ]),
                        SettingsSection(title: 'Support', icon: Icons.favorite_rounded, children: [
                          link(Icons.coffee_rounded, 'Buy me a coffee', coffeeUrl,
                              subtitle: 'Donate to keep Rest UI free and growing'),
                          link(Icons.star_outline_rounded, 'Star on GitHub', repoUrl,
                              subtitle: 'Helps others find it'),
                        ]),
                        SettingsSection(title: 'Legal', icon: Icons.gavel_rounded, children: [
                          ListTile(
                            leading: const TileIcon(Icons.privacy_tip_outlined),
                            title: const Text('Privacy'),
                            subtitle: const Text('No account, ads or tracking'),
                            onTap: () => _showPrivacy(context),
                          ),
                          link(Icons.photo_outlined, 'Photo credits', photoCreditsUrl,
                              subtitle: 'Scenery photos, CC0 from Wikimedia Commons'),
                          ListTile(
                            leading: const TileIcon(Icons.description_outlined),
                            title: const Text('Open-source licenses'),
                            onTap: () => showLicensePage(
                              context: context,
                              applicationName: 'Rest UI',
                              applicationVersion: version.data,
                            ),
                          ),
                        ]),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

void _showPrivacy(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Privacy', style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 12),
          const Text(
            'Rest UI has no account, ads or analytics. Your settings, links and photos stay on this device.\n\n'
            'It only goes online for these:\n\n'
            '• Weather: the town you search for, or your location if you allow it, goes to Open-Meteo. '
            'With your location, BigDataCloud turns it into a town name.\n\n'
            '• Album covers: when a player shares no cover, the song’s title and artist go to the '
            'iTunes Search API and Deezer to find one.\n\n'
            '• Calendars: the app downloads the calendar links you add straight from their provider, '
            'or on the web through the calendar proxy you set. '
            'Your tasks stay on this device.\n\n'
            'Links and buttons open in your browser, under that site’s own terms.',
          ),
        ]),
      ),
    ),
  );
}
