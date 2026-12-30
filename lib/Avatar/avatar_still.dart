import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';

import 'avatar_model.dart';
import 'avatar_still_layers.dart';

/// The character as a picture: the 3D people rendered ahead of time in
/// layers (skin, shoes, trousers, top, hair, glasses), stacked and coloured
/// to match [avatar]. Shown on phones that can't run the 3D, while the 3D
/// loads, and on the editor's hairstyle tiles.
class AvatarStill extends StatefulWidget {
  const AvatarStill({
    super.key,
    required this.avatar,
    this.framing = StillFraming.full,
    this.crop,
    this.breathe = false,
    this.alignment = Alignment.center,
    this.semantics = true,
  });

  final AvatarModel avatar;
  final StillFraming framing;

  /// The part of the picture to show, in picture pixels (null: all of it).
  final Rect? crop;

  /// A slow, small breath. Off with reduced motion.
  final bool breathe;
  final Alignment alignment;
  final bool semantics;

  @override
  State<AvatarStill> createState() => _AvatarStillState();
}

class _AvatarStillState extends State<AvatarStill>
    with SingleTickerProviderStateMixin {
  late final AnimationController _breath = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3800),
  );
  Timer? _next;
  List<StillLayer> _wanted = const [];
  List<(StillLayer, ui.Image)> _shown = const [];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _schedule();
    _load();
  }

  @override
  void didUpdateWidget(AvatarStill old) {
    super.didUpdateWidget(old);
    _schedule();
    _load();
  }

  /// One breath, a short rest, the next breath.
  void _schedule() {
    final move =
        widget.breathe &&
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled;
    if (!move) {
      _next?.cancel();
      _next = null;
      _breath.stop();
      _breath.value = 0;
      return;
    }
    _next ??= Timer.periodic(const Duration(milliseconds: 4300), (_) {
      _breath.forward(from: 0);
    });
  }

  Future<void> _load() async {
    final layers = StillLayers.of(widget.avatar, widget.framing);
    if (_same(layers, _wanted)) return;
    _wanted = layers;
    final images = await Future.wait([
      for (final l in layers) StillImages.load(l.asset),
    ]);
    if (!mounted || !identical(layers, _wanted)) return;
    // The old picture stays up until every new layer is ready, so changing
    // hair never flashes a bald head.
    setState(() {
      _shown = [
        for (var i = 0; i < layers.length; i++)
          if (images[i] case final image?) (layers[i], image),
      ];
    });
  }

  static bool _same(List<StillLayer> a, List<StillLayer> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  void dispose() {
    _next?.cancel();
    _breath.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final picture = CustomPaint(
      size: Size.infinite,
      painter: StillPainter(
        _shown,
        source: widget.crop ?? Offset.zero & widget.framing.size,
        alignment: widget.alignment,
        breath: _breath,
      ),
    );
    if (!widget.semantics) return ExcludeSemantics(child: picture);
    return Semantics(label: 'Your character', image: true, child: picture);
  }
}

/// Draws the layers into one box, all with the same transform.
class StillPainter extends CustomPainter {
  StillPainter(
    this.layers, {
    required this.source,
    required this.alignment,
    required this.breath,
  }) : super(repaint: breath);

  final List<(StillLayer, ui.Image)> layers;
  final Rect source;
  final Alignment alignment;
  final Animation<double> breath;

  @override
  void paint(Canvas canvas, Size size) {
    if (layers.isEmpty || size.isEmpty) return;
    final scale = math.min(
      size.width / source.width,
      size.height / source.height,
    );
    final box = alignment.inscribe(source.size * scale, Offset.zero & size);
    canvas
      ..save()
      ..clipRect(box)
      ..translate(box.left, box.bottom)
      // The chest rises a little; the feet stay on the floor.
      ..scale(1, 1 + .0045 * math.sin(breath.value * math.pi))
      ..translate(0, -box.height)
      ..scale(scale)
      ..translate(-source.left, -source.top);
    for (final (layer, image) in layers) {
      // Layers are stored cut to their visible part.
      canvas.drawImageRect(
        image,
        Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
        layer.rect,
        Paint()
          ..filterQuality = FilterQuality.medium
          ..colorFilter = layer.filter,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(StillPainter old) =>
      !identical(old.layers, layers) ||
      old.source != source ||
      old.alignment != alignment;
}

/// Decoded layers, shared by every picture on screen; the least recently
/// used ones are let go.
abstract final class StillImages {
  static const _keep = 64;
  static final _cache = <String, Future<ui.Image?>>{}; // insertion ordered

  /// Null when the picture can't be read: that layer is left out.
  static Future<ui.Image?> load(String asset) {
    final hit = _cache.remove(asset);
    if (hit != null) return _cache[asset] = hit;
    final f = _decode(asset);
    _cache[asset] = f;
    // Dropped, not disposed: a picture on screen may still be using it.
    while (_cache.length > _keep) {
      _cache.remove(_cache.keys.first);
    }
    return f;
  }

  static Future<ui.Image?> _decode(String asset) async {
    try {
      final data = await rootBundle.load(asset);
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
      final frame = await codec.getNextFrame();
      codec.dispose();
      return frame.image;
    } catch (e) {
      debugPrint('AvatarStill: no $asset. $e');
      unawaited(_cache.remove(asset));
      return null;
    }
  }
}
