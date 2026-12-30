import 'dart:ui';

import 'avatar_model.dart';
import 'avatar_still_index.g.dart';
import 'avatar_widget.dart';
import 'portrait_painter.dart';

/// How much of the character a still shows.
enum StillFraming {
  /// Head to feet.
  full(Size(580, 1300)),

  /// Head and shoulders.
  bust(Size(760, 860));

  const StillFraming(this.size);

  /// The picture's size in pixels (same for every layer).
  final Size size;

  /// In [full]: where the soles are, and how many pixels make a metre.
  static const feet = Offset(290, 1261);
  static const pixelsPerMetre = 620.0;

  /// In [full]: the picture without the empty space above this body.
  static Rect person(AvatarModel a) =>
      Rect.fromLTRB(0, a.bodyType == 'F' ? 185 : 55, 580, 1300);

  /// In [bust]: hair and face only (the hairstyle tiles).
  static const face = Rect.fromLTWH(170, 95, 420, 420);

  /// In [bust]: closer, for choices on the face itself.
  static const close = Rect.fromLTWH(220, 160, 320, 362);
}

/// One picture of the stack: where it goes and how it is coloured.
class StillLayer {
  const StillLayer(this.asset, this.rect, [this.dark, this.light]);
  final String asset;
  final Rect rect;

  /// Grey layers (hair, tops) run from [dark] in the folds to [light] in
  /// the highlights; null keeps the picture's own colours.
  final Color? dark, light;

  ColorFilter? get filter {
    final d = dark, l = light;
    if (d == null || l == null) return null;
    // Layers are stored grey, so one channel is enough to read the shade.
    List<double> row(double a, double b) => [b - a, 0, 0, 0, a * 255];
    return ColorFilter.matrix([
      ...row(d.r, l.r),
      ...row(d.g, l.g),
      ...row(d.b, l.b),
      0, 0, 0, 1, 0, //
    ]);
  }

  @override
  bool operator ==(Object other) =>
      other is StillLayer &&
      other.asset == asset &&
      other.dark == dark &&
      other.light == light;
  @override
  int get hashCode => Object.hash(asset, dark, light);
}

/// Which pictures make up a saved [AvatarModel]. Pure, so it is tested
/// without decoding anything.
abstract final class StillLayers {
  /// Hair colours from the roots' shade to the shine.
  static const hairShades = <String, (Color, Color)>{
    'natural': (Color(0xff140a06), Color(0xffa07248)),
    'black': (Color(0xff050608), Color(0xff60656e)),
    'copper': (Color(0xff3a170a), Color(0xffe89a62)),
    'honey': (Color(0xff5a3f1c), Color(0xfff6dfa6)),
    'silver': (Color(0xff4a525a), Color(0xfff1f5f8)),
  };

  /// Saved hairstyle -> the stills to try, nearest look first.
  static const hairFor = <String, List<String>>{
    'buzz': ['buzz'],
    'fade': ['fade'],
    'short': ['short'],
    'curly': ['curly'],
    'dreads': ['locs'],
    'bob': ['bob'],
    'shoulder': ['shoulder'],
    'long': ['long'],
    'ponytail': ['ponytail'],
    'no_hair': [],
  };

  static const skinFor = {
    'light': 'light',
    'tan': 'tan',
    'brown': 'brown',
    'dark': 'deep',
  };

  static List<StillLayer> of(AvatarModel a, StillFraming framing) {
    final person = a.bodyType == 'F' ? 'female' : 'male';
    final dir = 'assets/avatar3d/stills/$person';
    StillLayer? find(String name, [(Color, Color)? shade]) {
      final id = '${framing.name}_$name';
      final r = stillIndex['$person/$id'];
      if (r == null) return null;
      return StillLayer(
        '$dir/$id.webp',
        Rect.fromLTWH(
          r.$1.toDouble(),
          r.$2.toDouble(),
          r.$3.toDouble(),
          r.$4.toDouble(),
        ),
        shade?.$1,
        shade?.$2,
      );
    }

    StillLayer? first(List<String> names, [(Color, Color)? shade]) {
      for (final n in names) {
        if (find(n, shade) case final l?) return l;
      }
      return null;
    }

    final cloth =
        PortraitPainter.clothes[a.outfitColor] ??
        PortraitPainter.clothes['sage']!;
    final hair = hairShades[a.hairColor] ?? hairShades['natural']!;
    final skin = skinFor[a.skinTone] ?? 'light';
    final jaw = a.faceShape == 'defined' ? 'd' : '';
    final styles = hairFor[a.hairStyle] ?? hairFor['short']!;
    List<String> hairParts(String part) => [
      for (final h in styles) '${part}_$h',
    ];
    return [
      // A thin rim of the hair behind the head, so no background shows
      // through where the soft edges of face and hair meet.
      ?first(hairParts('hairback'), hair),
      ?find('body_$skin'),
      ?find('head${a.face}${jaw}_$skin'),
      ?first(['brows${a.face}_${a.brows}', 'brows${a.face}_natural']),
      if (a.makeup != 'none') ?find('makeup${a.face}_${a.makeup}'),
      if (a.facialHair != 'none') ?find('stubble${a.face}', hair),
      ?find('shoes'),
      ?find('pants'),
      ?first(['top_${a.outfit}', 'top_sweater'], clothShade(cloth)),
      // The shirt in the opening of a hoodie or jacket, cut to fit it.
      ?find('under_${a.outfit}'),
      // The shade the hair throws keeps its own warm colour on every hair
      // colour, so it is a picture of its own.
      ?first(hairParts('hairshade')),
      // Under the hair: long styles cover the ears.
      if (a.earrings != 'none') ?find('earrings_${a.earrings}'),
      ?first(hairParts('hair'), hair),
      if (a.glasses != 'none') ?find('glasses'),
    ];
  }

  /// A fabric colour's fold and highlight shades.
  static (Color, Color) clothShade(Color c) => (
    Color.from(alpha: 1, red: c.r * .10, green: c.g * .10, blue: c.b * .10),
    Color.from(
      alpha: 1,
      red: (c.r * 1.35).clamp(0, 1),
      green: (c.g * 1.35).clamp(0, 1),
      blue: (c.b * 1.35).clamp(0, 1),
    ),
  );

  /// The editor's swatches: every one has a shade here.
  static bool get complete =>
      AvatarWidget.hairColors.keys.every(hairShades.containsKey);
}
