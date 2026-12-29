import '../design/reality_theme.dart';

import 'package:material_ui/material_ui.dart';

import 'avatar_3d_view.dart';
import 'avatar_model.dart';
import 'avatar_still.dart';
import 'avatar_still_layers.dart';
import 'avatar_widget.dart';
import 'portrait_painter.dart';

class AvatarCreatorPage extends StatefulWidget {
  const AvatarCreatorPage({super.key, this.initial});
  final AvatarModel? initial;
  @override
  State<AvatarCreatorPage> createState() => _AvatarCreatorPageState();
}

class _AvatarCreatorPageState extends State<AvatarCreatorPage> {
  int category = 0;

  /// Head and shoulders, or head to feet. Clothing opens on the full body,
  /// every other tab on the face; the switch in the preview overrides it.
  bool face = true;

  /// A hairstyle picked here is a choice; the starting one is only a default.
  bool pickedHair = false;
  late final AvatarModel avatar = AvatarModel.fromMap(widget.initial?.toMap());
  static const ink = RealityTheme.text;
  static const skins = <String, (String, Color)>{
    'light': ('Light', Color(0xffefd4c2)),
    'tan': ('Tan', Color(0xffc69b72)),
    'brown': ('Brown', Color(0xff966543)),
    'dark': ('Deep', Color(0xff593b2d)),
  };
  static const hairNames = {
    'natural': 'Brown',
    'black': 'Midnight',
    'copper': 'Copper',
    'honey': 'Honey',
    'silver': 'Silver',
  };
  static const fabricNames = {
    'sage': 'Sage',
    'navy': 'Navy',
    'clay': 'Clay',
    'cream': 'Cream',
  };
  static const hairStyles = {
    'buzz': 'Buzz cut',
    'short': 'Side swept',
    'curly': 'Curls',
    'dreads': 'Locs',
    'long': 'Long',
    'ponytail': 'Ponytail',
    'no_hair': 'Shaved',
  };
  static const _hairLabelStyle = TextStyle(
    fontWeight: FontWeight.w600,
    color: ink,
  );

  /// One width for every hairstyle tile: 96 by default, wider when the
  /// longest single word (plus the check icon and padding) would not fit at
  /// the current text size, so labels only ever wrap between words. Capped
  /// at the available width.
  double _hairTileWidth(BuildContext context, double maxWidth) {
    final style = Theme.of(context).textTheme.bodyMedium!
        .merge(_hairLabelStyle);
    final scaler = MediaQuery.textScalerOf(context);
    var widest = 0.0;
    for (final word in hairStyles.values.expand((l) => l.split(' '))) {
      final painter = TextPainter(
        text: TextSpan(text: word, style: style),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      if (painter.width > widest) widest = painter.width;
      painter.dispose();
    }
    // 16 label padding + 20 check icon and gap + 4 for the border.
    final needed = (widest + 40).ceilToDouble();
    return needed.clamp(96.0, maxWidth < 96 ? 96.0 : maxWidth);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: RealityTheme.background,
    appBar: AppBar(
      title: Text(
        widget.initial == null ? 'Create your character' : 'Your character',
      ),
      backgroundColor: RealityTheme.background,
    ),
    body: LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 760;
        if (!wide && constraints.maxHeight > 450) {
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 10),
                child: _preview(constraints.maxHeight * .42),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
                child: _bodySwitch(),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                  child: _options(),
                ),
              ),
            ],
          );
        }
        return SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1000),
              child: wide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            children: [
                              _preview(440),
                              const SizedBox(height: 12),
                              _bodySwitch(),
                            ],
                          ),
                        ),
                        const SizedBox(width: 28),
                        Expanded(child: _options()),
                      ],
                    )
                  : Column(
                      children: [
                        _preview(290),
                        const SizedBox(height: 12),
                        _bodySwitch(),
                        const SizedBox(height: 20),
                        _options(),
                      ],
                    ),
            ),
          ),
        );
      },
    ),
    bottomNavigationBar: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
        child: FilledButton.icon(
          // Teal like every other main button.
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          onPressed: () => Navigator.pop(context, avatar),
          icon: const Icon(Icons.check),
          label: const Text('Save appearance'),
        ),
      ),
    ),
  );

  Widget _preview(double height) => Container(
    height: height,
    width: double.infinity,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(28),
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [RealityTheme.elevated, RealityTheme.surface],
      ),
    ),
    child: Stack(
      alignment: Alignment.center,
      children: [
        Positioned.fill(
          child: LayoutBuilder(
            builder: (context, box) => Avatar3dView(
              avatar: avatar,
              width: box.maxWidth,
              height: box.maxHeight,
              draggable: true,
              framing: face ? Avatar3dFraming.bust : Avatar3dFraming.fullBody,
              fallback: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: AvatarStill(
                  avatar: avatar,
                  framing: face ? StillFraming.bust : StillFraming.full,
                  crop: face ? null : StillFraming.person(avatar),
                  breathe: true,
                ),
              ),
            ),
          ),
        ),
        Positioned(right: 12, bottom: 12, child: _viewSwitch()),
      ],
    ),
  );

  /// Face or full body, in the corner of the preview.
  Widget _viewSwitch() => DecoratedBox(
    decoration: BoxDecoration(
      color: RealityTheme.background.withValues(alpha: .72),
      borderRadius: BorderRadius.circular(24),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (toFace, icon, label) in const [
          (true, Icons.face, 'Face'),
          (false, Icons.accessibility_new, 'Full body'),
        ])
          IconButton(
            tooltip: label,
            isSelected: face == toFace,
            color: RealityTheme.muted,
            selectedIcon: Icon(icon, color: RealityTheme.accent),
            icon: Icon(icon),
            onPressed: () => setState(() => face = toFace),
          ),
      ],
    ),
  );

  /// Male / female, always visible under the preview. The only body control:
  /// switching keeps every other choice (hair, colours, skin, outfit).
  /// Changes the body and nothing else, except hair still on the old body's
  /// default, which becomes the new body's.
  void _setBody(String body) => setState(() {
    if (!pickedHair &&
        avatar.hairStyle == AvatarModel.startHairFor(avatar.bodyType)) {
      avatar.hairStyle = AvatarModel.startHairFor(body);
    }
    avatar.bodyType = body;
  });

  Widget _bodySwitch() => SizedBox(
    width: double.infinity,
    child: SegmentedButton<String>(
      showSelectedIcon: false,
      style: SegmentedButton.styleFrom(
        backgroundColor: RealityTheme.surface,
        foregroundColor: RealityTheme.muted,
        selectedBackgroundColor: RealityTheme.accent.withValues(alpha: .18),
        selectedForegroundColor: RealityTheme.accent,
        side: const BorderSide(color: RealityTheme.border),
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
        minimumSize: const Size(0, 46),
      ),
      segments: const [
        ButtonSegment(value: 'M', icon: Icon(Icons.male), label: Text('Male')),
        ButtonSegment(
          value: 'F',
          icon: Icon(Icons.female),
          label: Text('Female'),
        ),
      ],
      selected: {avatar.bodyType == 'F' ? 'F' : 'M'},
      onSelectionChanged: (v) => _setBody(v.first),
    ),
  );

  Widget _options() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final entry in [
              'Hair',
              'Skin & shape',
              'Clothing',
              'Details',
            ].asMap().entries)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(entry.value),
                  selected: category == entry.key,
                  onSelected: (_) => setState(() {
                    category = entry.key;
                    face = entry.key != 2;
                  }),
                ),
              ),
          ],
        ),
      ),
      const SizedBox(height: 20),
      if (category == 0) ...[
        _heading('Hair color', ''),
        Wrap(
          spacing: 12,
          runSpacing: 10,
          children: [
            for (final h in AvatarWidget.hairColors.entries)
              _swatch(
                hairNames[h.key]!,
                h.value,
                avatar.hairColor == h.key,
                () => setState(() => avatar.hairColor = h.key),
              ),
          ],
        ),
        _heading('Hairstyle', ''),
        LayoutBuilder(
          builder: (context, constraints) {
            final width = _hairTileWidth(context, constraints.maxWidth);
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final h in hairStyles.entries)
                  _hairTile(h.key, h.value, width),
              ],
            );
          },
        ),
      ],
      if (category == 1) ...[
        _heading('Skin tone', ''),
        Wrap(
          spacing: 12,
          runSpacing: 10,
          children: [
            for (final s in skins.entries)
              _swatch(
                s.value.$1,
                s.value.$2,
                avatar.skinTone == s.key,
                () => setState(() => avatar.skinTone = s.key),
              ),
          ],
        ),
        _heading('Face shape', ''),
        Wrap(
          spacing: 8,
          children: [
            for (final f in ['oval', 'defined'])
              ChoiceChip(
                label: Text(f == 'oval' ? 'Soft oval' : 'Defined jaw'),
                selected: avatar.faceShape == f,
                onSelected: (_) => setState(() => avatar.faceShape = f),
              ),
          ],
        ),
      ],
      if (category == 2) ...[
        _heading('Wardrobe', ''),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final o in const {
              'sweater': 'Sweater',
              'hoodie': 'Hoodie',
              'jacket': 'Jacket',
            }.entries)
              ChoiceChip(
                label: Text(o.value),
                selected: avatar.outfit == o.key,
                onSelected: (_) => setState(() => avatar.outfit = o.key),
              ),
          ],
        ),
        _heading('Fabric color', ''),
        Wrap(
          spacing: 12,
          runSpacing: 10,
          children: [
            for (final c in PortraitPainter.clothes.entries)
              _swatch(
                // Display name only; the stored key stays lowercase.
                fabricNames[c.key] ?? c.key,
                c.value,
                avatar.outfitColor == c.key,
                () => setState(() => avatar.outfitColor = c.key),
              ),
          ],
        ),
      ],
      if (category == 3) ...[
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Round glasses'),
          value: avatar.glasses == 'round',
          onChanged: (v) =>
              setState(() => avatar.glasses = v ? 'round' : 'none'),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Stubble'),
          value: avatar.facialHair == 'stubble',
          onChanged: (v) =>
              setState(() => avatar.facialHair = v ? 'stubble' : 'none'),
        ),
      ],
    ],
  );

  Widget _heading(String title, String subtitle) => Padding(
    padding: const EdgeInsets.only(top: 26, bottom: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 17,
            color: ink,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          subtitle,
          style: const TextStyle(fontSize: 12, color: RealityTheme.muted),
        ),
      ],
    ),
  );

  Widget _swatch(
    String label,
    Color color,
    bool selected,
    VoidCallback? onTap,
  ) => Semantics(
    label: label,
    button: true,
    selected: selected,
    enabled: onTap != null,
    child: SizedBox(
      width: 56,
      child: Column(
        children: [
          Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(30),
              onTap: onTap,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                width: 52,
                height: 52,
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected ? ink : Colors.transparent,
                    width: 2,
                  ),
                ),
                child: Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: color,
                  ),
                  child: selected
                      ? Icon(
                          Icons.check,
                          size: 19,
                          color: color.computeLuminance() > .45
                              ? RealityTheme.background
                              : RealityTheme.text,
                        )
                      : null,
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          // One line always; shrinks at large text instead of breaking.
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              softWrap: false,
              style: TextStyle(
                fontSize: 11,
                color: ink,
                fontWeight: selected ? FontWeight.w700 : FontWeight.normal,
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _hairTile(String style, String label, double width) {
    final selected = avatar.hairStyle == style;
    final preview = AvatarModel(
      bodyType: avatar.bodyType,
      skinTone: avatar.skinTone,
      hairStyle: style,
      hairColor: avatar.hairColor,
      outfit: avatar.outfit,
      outfitColor: avatar.outfitColor,
      glasses: avatar.glasses,
      facialHair: avatar.facialHair,
      faceShape: avatar.faceShape,
    );
    return Semantics(
      button: true,
      selected: selected,
      label: '$label hairstyle',
      child: SizedBox(
        width: width,
        child: Material(
          color: selected ? RealityTheme.elevated : RealityTheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(
              color: selected ? ink : RealityTheme.border,
              width: selected ? 2 : 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => setState(() {
              avatar.hairStyle = style;
              pickedHair = true;
            }),
            child: Column(
              children: [
                SizedBox(
                  height: 94,
                  child: AvatarStill(
                    avatar: preview,
                    framing: StillFraming.bust,
                    crop: StillFraming.face,
                    semantics: false,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (selected) ...[
                        const Icon(Icons.check_circle, size: 15, color: ink),
                        const SizedBox(width: 5),
                      ],
                      Flexible(child: Text(label, style: _hairLabelStyle)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
