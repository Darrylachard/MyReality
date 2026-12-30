import 'dart:ui' as ui;

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_scene/scene.dart';

import 'avatar_3d_look.dart';

/// The 3D character's finished skin: the tone, with beard shadow and makeup
/// painted on. Shared by every view.
abstract final class AvatarSkins {
  /// A skin is about 12 MB on the GPU, so only the last few are kept.
  static const _keep = 4;
  static final _cache = <String, Future<Texture2D>>{}; // insertion ordered

  static Future<Texture2D> load(Avatar3dLook look) {
    final key = look.skinKey;
    final skin = _cache.remove(key) ?? _paint(look);
    _cache[key] = skin;
    // Dropped, not disposed: a character on screen may still be wearing it.
    while (_cache.length > _keep) {
      _cache.remove(_cache.keys.first);
    }
    // A failed load is tried again next time.
    skin.then<void>(
      (_) {},
      onError: (Object _) {
        _cache.remove(key);
      },
    );
    return skin;
  }

  static Future<Texture2D> _paint(Avatar3dLook look) async {
    final over = look.skinOverlays;
    if (over.isEmpty) return Texture2D.fromAsset(look.skinAsset);
    final images = await Future.wait([
      _decode(look.skinAsset),
      for (final (asset, _) in over) _decode(asset),
    ]);
    final base = images.first;
    final size = ui.Rect.fromLTWH(
      0,
      0,
      base.width.toDouble(),
      base.height.toDouble(),
    );
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    for (final (i, image) in images.indexed) {
      canvas.drawImageRect(
        image,
        ui.Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        size,
        ui.Paint()
          ..filterQuality = ui.FilterQuality.medium
          ..color = ui.Color.fromRGBO(0, 0, 0, i == 0 ? 1 : over[i - 1].$2),
      );
    }
    final picture = recorder.endRecording();
    final painted = await picture.toImage(base.width, base.height);
    picture.dispose();
    for (final image in images) {
      image.dispose();
    }
    try {
      return await Texture2D.fromImage(painted);
    } finally {
      painted.dispose();
    }
  }

  static Future<ui.Image> _decode(String asset) async {
    final data = await rootBundle.load(asset);
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    final frame = await codec.getNextFrame();
    codec.dispose();
    return frame.image;
  }
}
