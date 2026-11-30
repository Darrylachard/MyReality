import 'package:material_ui/material_ui.dart';

import '../design/reality_theme.dart';

/// One credited asset. [license] is shown as written; [source] is where the
/// licence is listed.
class Credit {
  const Credit(
    this.title,
    this.author,
    this.usedFor,
    this.license,
    this.source,
  );
  final String title;
  final String author;
  final String usedFor;
  final String license;
  final String source;
}

/// CC BY hairstyles: attribution required (approved by Darryl, Nov 30 2026).
const hairCredits = [
  Credit(
    'Grump hair',
    'Elvaerwyn',
    'Side swept',
    'CC BY',
    'static.makehumancommunity.org/assets/assetpacks/hair02.html',
  ),
  Credit(
    'Hazel hair',
    'Elvaerwyn',
    'Long',
    'CC BY',
    'static.makehumancommunity.org/assets/assetpacks/hair02.html',
  ),
  Credit(
    'Braided rows',
    'Elvaerwyn',
    'Locs',
    'CC BY',
    'static.makehumancommunity.org/assets/assetpacks/hair02.html',
  ),
  Credit(
    'Lara hair',
    'Elvaerwyn',
    'Ponytail',
    'CC BY',
    'static.makehumancommunity.org/assets/assetpacks/hair02.html',
  ),
  Credit(
    'Alpha 7 curly',
    'punkduck',
    'Curls',
    'CC BY',
    'static.makehumancommunity.org/assets/assetpacks/hair03.html',
  ),
];

/// Who made the art and code behind the 3D character.
class CreditsPage extends StatelessWidget {
  const CreditsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).textTheme.bodyMedium
        ?.copyWith(color: RealityTheme.muted);
    Widget section(String title, List<Widget> children) => Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      ),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Credits')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          section('Hairstyles', [
            for (final c in hairCredits)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${c.title} by ${c.author}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    Text('${c.usedFor} · ${c.license}', style: muted),
                    SelectableText(c.source, style: muted),
                  ],
                ),
              ),
            Text(
              'Recoloured, fitted to our characters and resized. '
              'CC BY: Creative Commons Attribution, creativecommons.org/licenses/by',
              style: muted,
            ),
          ]),
          section('Characters', [
            const Text(
              'Bodies, skins, eyes, clothes and the buzz cut: '
              'MakeHuman Community, CC0.',
            ),
            const SizedBox(height: 4),
            SelectableText('static.makehumancommunity.org', style: muted),
          ]),
          section('3D engine', [
            const Text('flutter_scene by Brandon DeRosier, MIT License.'),
            const SizedBox(height: 4),
            Text(
              'Includes Draco and Basis Universal, Apache License 2.0.',
              style: muted,
            ),
          ]),
        ],
      ),
    );
  }
}
