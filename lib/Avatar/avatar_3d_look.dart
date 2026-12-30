import 'dart:math' as math;
import 'dart:ui' show Color;

import 'avatar_model.dart';
import 'avatar_widget.dart';
import 'portrait_painter.dart';

/// What the 3D character shows for a saved [AvatarModel].
///
/// Pure mapping, no engine code, so old saves can be checked in tests. Every
/// saved option keeps working: options without a 3D version yet show the
/// nearest 3D look (see [missingIn3d]). The saved map is never changed here.
class Avatar3dLook {
  const Avatar3dLook({
    required this.character,
    required this.hair,
    required this.skin,
    required this.hairColor,
    required this.topColor,
    this.outfit = 'sweater',
    this.glasses = false,
    this.stubble = false,
    this.jaw = 0,
    this.face = 1,
    this.brows = 0,
    this.earrings,
    this.makeup,
  });

  /// 'male' or 'female': the folder under assets/avatar3d/.
  final String character;

  /// One of [hairStyles], or null for no hair.
  final String? hair;

  /// 'light', 'tan', 'brown' or 'deep': [skinAsset].
  final String skin;

  /// Linear RGBA multipliers for the hair and top colour textures.
  final List<double> hairColor;
  final List<double> topColor;

  /// One of [outfits]: `assets/avatar3d/<character>/<character>_top_<outfit>.glb`.
  final String outfit;

  /// Round glasses (`<character>_glasses.glb`).
  final bool glasses;

  /// Short beard shadow, painted onto the skin ([skinOverlays]).
  final bool stubble;

  /// Weight of the body's `jaw_defined` shape key: 0 soft oval, else
  /// [definedJaw].
  final double jaw;

  /// Ready-made face: 1 is the body as modelled, others a [faceMorph].
  final int face;

  /// Weight of the brows' [browMorph]: -1 thin, 0 natural, 1 thick.
  final double brows;

  /// One of [earringStyles], or null.
  final String? earrings;

  /// 'natural' or 'evening', painted onto the skin, or null.
  final String? makeup;

  /// 3D outfits; the ids match the editor's saved outfit ids.
  static const outfits = ['sweater', 'hoodie', 'jacket'];

  /// The two hair pictures every model shares, so none carries its own copy:
  /// strands for the ribbon styles, stubs for the clipped ones.
  static const hairStrands = 'assets/avatar3d/hair_strands.webp';
  static const hairClipped = 'assets/avatar3d/hair_clipped.webp';
  static String hairTextureFor(String part) =>
      part == 'hair_buzz' || part == 'hair_fade' ? hairClipped : hairStrands;

  /// Name of the face-shape morph target on the body, brows and lashes.
  static const jawMorph = 'jaw_defined';

  /// The whole shape key is a caricature. The stills use the same strength
  /// (render_layers.py).
  static const definedJaw = {'male': .5, 'female': .35};
  static const browMorph = 'brow_thick';
  static String faceMorph(int face) => 'face_$face';

  /// How strongly the beard shadow shows on each skin.
  static const _stubble = {'light': .42, 'tan': .44, 'brown': .48, 'deep': .55};

  static const earringStyles = ['studs', 'hoops'];
  static const makeups = ['natural', 'evening'];

  /// 3D hairstyles; the ids match the editor's saved hairstyle ids.
  static const hairStyles = [
    'buzz',
    'fade',
    'short',
    'curly',
    'locs',
    'bob',
    'shoulder',
    'long',
    'ponytail',
  ];

  /// Saved hairstyle id -> 3D hair. Unknown ids fall back to short.
  static const hairFor = <String, String?>{
    'buzz': 'buzz',
    'fade': 'fade',
    'short': 'short',
    'curly': 'curly',
    'dreads': 'locs',
    'bob': 'bob',
    'shoulder': 'shoulder',
    'long': 'long',
    'ponytail': 'ponytail',
    'no_hair': null,
  };

  static const skinFor = {
    'light': 'light',
    'tan': 'tan',
    'brown': 'brown',
    'dark': 'deep',
  };

  factory Avatar3dLook.of(AvatarModel a) => Avatar3dLook(
    character: a.bodyType == 'F' ? 'female' : 'male',
    hair: hairFor.containsKey(a.hairStyle) ? hairFor[a.hairStyle] : 'short',
    skin: skinFor[a.skinTone] ?? 'light',
    // The neutral hair texture averages ~0.34 linear, so double the colour
    // (capped at 1) to land near the swatch the editor shows.
    hairColor: _linear(
      AvatarWidget.hairColors[a.hairColor] ??
          AvatarWidget.hairColors['natural']!,
      gain: 2,
    ),
    topColor: _linear(
      PortraitPainter.clothes[a.outfitColor] ??
          PortraitPainter.clothes['sage']!,
      gain: 1.25,
    ),
    outfit: outfits.contains(a.outfit) ? a.outfit : 'sweater',
    glasses: a.glasses != 'none',
    stubble: a.facialHair != 'none',
    jaw: a.faceShape == 'defined'
        ? definedJaw[a.bodyType == 'F' ? 'female' : 'male']!
        : 0,
    face: a.face,
    brows: switch (a.brows) {
      'thin' => -1,
      'thick' => 1,
      _ => 0,
    },
    earrings: earringStyles.contains(a.earrings) ? a.earrings : null,
    makeup: makeups.contains(a.makeup) ? a.makeup : null,
  );

  /// Saved options that have no 3D version yet (shown as the nearest look).
  static List<String> missingIn3d(AvatarModel a) => [
    if (!outfits.contains(a.outfit)) 'Outfit "${a.outfit}" (shows the sweater)',
  ];

  String asset(String part) =>
      'assets/avatar3d/$character/${character}_$part.glb';
  String get skinAsset => 'assets/avatar3d/$character/skin_$skin.jpg';

  /// See-through pictures laid over [skinAsset], and how strongly.
  List<(String, double)> get skinOverlays => [
    if (stubble)
      ('assets/avatar3d/$character/skin_over_stubble.webp', _stubble[skin]!),
    if (makeup case final m?)
      ('assets/avatar3d/$character/skin_over_$m.webp', 1),
  ];

  /// Names the finished skin, for caching.
  String get skinKey => '$skinAsset|$stubble|$makeup';

  /// sRGB colour -> linear multipliers, brightened by up to [gain] but never
  /// past 1 on any channel (scaling all channels together keeps the hue).
  static List<double> _linear(Color c, {double gain = 1}) {
    double ch(double v) => v <= 0.04045
        ? v / 12.92
        : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
    final rgb = [ch(c.r), ch(c.g), ch(c.b)];
    final top = rgb.reduce(math.max);
    final k = top <= 0 ? gain : math.min(gain, 1 / top);
    return [for (final v in rgb) v * k, 1];
  }

  @override
  bool operator ==(Object other) =>
      other is Avatar3dLook &&
      other.character == character &&
      other.hair == hair &&
      other.skin == skin &&
      other.outfit == outfit &&
      other.glasses == glasses &&
      other.stubble == stubble &&
      other.jaw == jaw &&
      other.face == face &&
      other.brows == brows &&
      other.earrings == earrings &&
      other.makeup == makeup &&
      _same(other.hairColor, hairColor) &&
      _same(other.topColor, topColor);

  static bool _same(List<double> a, List<double> b) {
    for (var i = 0; i < 4; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
    character,
    hair,
    skin,
    outfit,
    glasses,
    stubble,
    jaw,
    face,
    brows,
    earrings,
    makeup,
    Object.hashAll(hairColor),
    Object.hashAll(topColor),
  );
}
