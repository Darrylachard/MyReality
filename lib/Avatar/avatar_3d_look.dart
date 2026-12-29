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
  });

  /// 'male' or 'female': the folder under assets/avatar3d/.
  final String character;

  /// One of [hairStyles], or null for no hair.
  final String? hair;

  /// 'light', 'tan', 'brown' or 'deep': `assets/avatar3d/<character>/skin_<skin>.jpg`.
  final String skin;

  /// Linear RGBA multipliers for the hair and top colour textures.
  final List<double> hairColor;
  final List<double> topColor;

  /// One of [outfits]: `assets/avatar3d/<character>/<character>_top_<outfit>.glb`.
  final String outfit;

  /// Round glasses (`<character>_glasses.glb`).
  final bool glasses;

  /// Short beard shadow, painted into the skin texture.
  final bool stubble;

  /// Weight of the body's `jaw_defined` shape key: 0 soft oval, 1 defined jaw.
  final double jaw;

  /// 3D outfits; the ids match the editor's saved outfit ids.
  static const outfits = ['sweater', 'hoodie', 'jacket'];

  /// The strands every ribbon hairstyle shares, so each model doesn't carry
  /// its own copy. The buzz cut has its own texture inside the model.
  static const hairTexture = 'assets/avatar3d/hair_strands.png';
  static bool sharesHairTexture(String part) =>
      part.startsWith('hair_') && part != 'hair_buzz';

  /// Name of the face-shape morph target on the body, brows and lashes.
  static const jawMorph = 'jaw_defined';

  /// 3D hairstyles; the ids match the editor's saved hairstyle ids.
  static const hairStyles = [
    'buzz',
    'short',
    'curly',
    'locs',
    'long',
    'ponytail',
  ];

  /// Saved hairstyle id -> 3D hair. Unknown ids fall back to short.
  static const hairFor = <String, String?>{
    'buzz': 'buzz',
    'short': 'short',
    'curly': 'curly',
    'dreads': 'locs',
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
    jaw: a.faceShape == 'defined' ? 1 : 0,
  );

  /// Saved options that have no 3D version yet (shown as the nearest look).
  static List<String> missingIn3d(AvatarModel a) => [
    if (!outfits.contains(a.outfit)) 'Outfit "${a.outfit}" (shows the sweater)',
  ];

  String asset(String part) =>
      'assets/avatar3d/$character/${character}_$part.glb';
  String get skinAsset =>
      'assets/avatar3d/$character/skin_$skin${stubble ? '_stubble' : ''}.jpg';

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
    Object.hashAll(hairColor),
    Object.hashAll(topColor),
  );
}
