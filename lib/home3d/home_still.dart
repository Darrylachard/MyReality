import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:vector_math/vector_math.dart' as vm;

import '../Avatar/avatar_model.dart';
import '../Avatar/avatar_still.dart';
import '../Avatar/avatar_still_layers.dart';
import 'dream_poster.dart';
import 'home_scene.dart';
import 'home_still_index.g.dart';

/// Where a point in a rendered room lands on its (square) picture.
class StillProjection {
  StillProjection(HomeCamera c)
    : _eye = c.position,
      _forward = (c.target - c.position).normalized(),
      _tan = math.tan(c.fovYDegrees * vm.degrees2Radians / 2) {
    // Screen right in flutter_scene's mirrored space (see HomeStage).
    _right = vm.Vector3(0, 1, 0).cross(_forward).normalized();
    _up = _forward.cross(_right).normalized();
  }

  final vm.Vector3 _eye, _forward;
  final double _tan;
  late final vm.Vector3 _right, _up;

  double depthOf(vm.Vector3 p) => (p - _eye).dot(_forward);

  /// 0..1 from the picture's top left; outside that range is off screen.
  Offset call(vm.Vector3 p) {
    final v = p - _eye;
    final d = math.max(v.dot(_forward), 1e-3) * _tan;
    return Offset(.5 + v.dot(_right) / d / 2, .5 - v.dot(_up) / d / 2);
  }
}

/// Where the still character stands: feet and head as fractions of the
/// picture. Kept inside it, so nobody's shoes are cut off.
class StillStand {
  const StillStand(this.feet, this.metre);
  final Offset feet;

  /// One metre of height, as a fraction of the picture.
  final double metre;

  static StillStand at(HomeCamera camera, vm.Vector3 position) {
    final project = StillProjection(camera);
    final away = camera.target - camera.position
      ..y = 0
      ..normalize();
    var p = position.clone();
    // Step back from the camera until the shoes are in the picture.
    for (var i = 0; i < 20 && project(p).dy > .955; i++) {
      p += away * .06;
    }
    final feet = project(p);
    final head = project(p + vm.Vector3(0, 1.7, 0));
    return StillStand(feet, (feet.dy - head.dy) / 1.7);
  }
}

/// The room as one picture: the same render the 3D uses, with the user's
/// things, their poster, the TV and the still character standing in it.
class HomeStill extends StatelessWidget {
  const HomeStill({
    super.key,
    required this.home,
    required this.dressing,
    required this.avatar,
    this.dream = '',
    this.away = false,
    this.momSkin,
  });

  final HomeScene home;
  final HomeDressing dressing;
  final AvatarModel avatar;
  final String dream;

  /// Out of the house: the room without the character.
  final bool away;
  final String? momSkin;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final side = math.max(box.maxWidth, box.maxHeight);
      return ClipRect(
        child: OverflowBox(
          maxWidth: side,
          maxHeight: side,
          child: SizedBox.square(dimension: side, child: _room(side)),
        ),
      );
    },
  );

  Widget _room(double side) {
    final project = StillProjection(home.room.camera);
    final stand = StillStand.at(home.room.camera, home.avatarPosition);
    // Far things first, so near ones cover them.
    final things = [
      for (final p in dressing.items) ?_thing(p, project),
      if (home.momPosition case final at?)
        ?_picture('mom_${momSkin ?? 'deep'}', project.depthOf(at)) ??
            _picture('mom', project.depthOf(at)),
    ]..sort((a, b) => b.$1.compareTo(a.$1));
    return Stack(
      fit: StackFit.expand,
      children: [
        Image.asset(
          home.room.backdrop,
          fit: BoxFit.cover,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => const ColoredBox(color: Color(0xff172840)),
        ),
        if (dream.trim().isNotEmpty && home.posterCenter != null)
          _wall(
            project,
            home.posterCenter!,
            home.posterWidth,
            home.posterHeight,
            side,
            _Poster(dream.trim(), home.posterWidth / home.posterHeight),
          ),
        if (dressing.tvOn)
          _wall(
            project,
            home.tvCenter,
            home.tvWidth,
            home.tvHeight,
            side,
            Image.asset('assets/home3d/tv/tv_reelnest_0.jpg', fit: BoxFit.fill),
          ),
        for (final (_, rect, asset) in things)
          Positioned(
            left: rect.left * side,
            top: rect.top * side,
            width: rect.width * side,
            height: rect.height * side,
            child: Image.asset(
              asset,
              fit: BoxFit.fill,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          ),
        if (!away) StillFigure(avatar: avatar, stand: stand, side: side),
      ],
    );
  }

  (double, Rect, String)? _thing(HomePlacement p, StillProjection project) {
    final slot = home.slots[p.slot];
    if (slot == null) return null;
    return _picture(
      '${p.slot}__${p.item.split('/').last}',
      project.depthOf(slot.position),
    );
  }

  (double, Rect, String)? _picture(String name, double depth) {
    final r = homeStillIndex['${home.id}/$name'];
    if (r == null) return null;
    return (
      depth,
      Rect.fromLTWH(r.$1 / 1080, r.$2 / 1080, r.$3 / 1080, r.$4 / 1080),
      'assets/home3d/${home.id}/things/$name.webp',
    );
  }

  /// Something flat on the back wall, drawn in the room's perspective.
  static Widget _wall(
    StillProjection project,
    vm.Vector3 c,
    double w,
    double h,
    double side,
    Widget child,
  ) {
    // Bigger x is to the right in the picture; the wall faces the camera.
    final a = project(c + vm.Vector3(-w / 2, h / 2, 0));
    final b = project(c + vm.Vector3(w / 2, h / 2, 0));
    final d = project(c + vm.Vector3(-w / 2, -h / 2, 0));
    final e = project(c + vm.Vector3(w / 2, -h / 2, 0));
    final left = math.min(a.dx, b.dx), right = math.max(a.dx, b.dx);
    // The cameras look almost straight at the wall: a box is within a pixel.
    return Positioned(
      left: left * side,
      top: (a.dy + b.dy) / 2 * side,
      width: (right - left) * side,
      height: ((d.dy + e.dy) - (a.dy + b.dy)) / 2 * side,
      child: child,
    );
  }
}

/// The still character on a rendered picture, with a soft floor shadow.
class StillFigure extends StatelessWidget {
  const StillFigure({
    super.key,
    required this.avatar,
    required this.stand,
    required this.side,
  });
  final AvatarModel avatar;
  final StillStand stand;
  final double side;

  @override
  Widget build(BuildContext context) {
    const framing = StillFraming.full;
    final scale = stand.metre * side / StillFraming.pixelsPerMetre;
    final w = framing.size.width * scale, h = framing.size.height * scale;
    final left = stand.feet.dx * side - StillFraming.feet.dx * scale;
    final top = stand.feet.dy * side - StillFraming.feet.dy * scale;
    final metre = stand.metre * side;
    return Stack(
      children: [
        Positioned(
          left: stand.feet.dx * side - metre * .42,
          top: stand.feet.dy * side - metre * .11,
          width: metre * .84,
          height: metre * .20,
          // A round gradient stretched flat, so it reaches past both feet.
          child: const FittedBox(
            fit: BoxFit.fill,
            child: SizedBox.square(
              dimension: 100,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    colors: [
                      Color(0x80000000),
                      Color(0x4d000000),
                      Color(0x00000000),
                    ],
                    stops: [0, .5, 1],
                  ),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: left,
          top: top,
          width: w,
          height: h,
          // The room lamps are warm and lower than the studio's.
          child: ColorFiltered(
            colorFilter: const ColorFilter.mode(
              Color(0xfff4e6d6),
              BlendMode.modulate,
            ),
            child: AvatarStill(avatar: avatar, breathe: true),
          ),
        ),
      ],
    );
  }
}

class _Poster extends StatefulWidget {
  const _Poster(this.dream, this.aspect);
  final String dream;
  final double aspect;
  @override
  State<_Poster> createState() => _PosterState();
}

class _PosterState extends State<_Poster> {
  ui.Image? _image;

  @override
  void initState() {
    super.initState();
    _paint();
  }

  @override
  void didUpdateWidget(_Poster old) {
    super.didUpdateWidget(old);
    if (old.dream != widget.dream || old.aspect != widget.aspect) _paint();
  }

  Future<void> _paint() async {
    final dream = widget.dream;
    try {
      final image = await paintDreamPoster(
        dream,
        aspect: widget.aspect,
        width: 512,
      );
      if (!mounted || dream != widget.dream) return image.dispose();
      setState(() {
        _image?.dispose();
        _image = image;
      });
    } catch (e) {
      debugPrint('HomeStill: dream poster unavailable. $e');
    }
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      RawImage(image: _image, fit: BoxFit.fill);
}

/// One picture in a calm trip, delivery or move: which still, and whether
/// the character is standing in it.
class CalmShot {
  const CalmShot(this.asset, this.seconds, {this.camera, this.at});

  /// Home itself: nothing drawn, so the room underneath shows.
  const CalmShot.room(this.seconds) : asset = null, camera = null, at = null;

  final String? asset;
  final double seconds;
  final HomeCamera? camera;
  final vm.Vector3? at;
}

/// Phones without 3D see a trip as a few pictures that fade into each
/// other with a slow push in, instead of the walk.
class CalmTrip {
  CalmTrip(this.shots, {this.arrival = false});
  final List<CalmShot> shots;

  /// The last shot is the place itself: the caption changes there.
  final bool arrival;

  static const fade = .55;

  double get seconds => shots.fold(0, (s, e) => s + e.seconds);

  /// Shot index at [t] seconds, with how far it has faded in (0..1) and
  /// how far through it is (0..1).
  (int, double, double) at(double t) {
    var start = 0.0;
    for (var i = 0; i < shots.length; i++) {
      final s = shots[i].seconds;
      if (t < start + s || i == shots.length - 1) {
        return (
          i,
          ((t - start) / fade).clamp(0.0, 1.0),
          ((t - start) / s).clamp(0.0, 1.0),
        );
      }
      start += s;
    }
    return (0, 1, 0);
  }

  /// Once the place has fully faded in.
  bool arrivedAt(double t) {
    final (i, fade, _) = at(t);
    return arrival && i == shots.length - 1 && fade == 1;
  }
}

/// Draws a [CalmTrip] at the [animation]'s time, over the room.
class CalmTripView extends StatelessWidget {
  const CalmTripView({
    super.key,
    required this.trip,
    required this.animation,
    required this.avatar,
  });
  final CalmTrip trip;
  final Animation<double> animation;
  final AvatarModel avatar;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: animation,
    builder: (context, _) {
      final t = animation.value * trip.seconds;
      final (i, fade, through) = trip.at(t);
      return Stack(
        fit: StackFit.expand,
        children: [
          // Keyed by shot, so a picture that moves to the back keeps its
          // loaded character instead of blinking.
          if (i > 0)
            Opacity(
              key: ValueKey(i - 1),
              // Over the room the last picture fades away instead.
              opacity: trip.shots[i].asset == null
                  ? 1 - Curves.easeInOut.transform(fade)
                  : 1,
              child: _shot(i - 1, 1),
            ),
          Opacity(
            key: ValueKey(i),
            opacity: Curves.easeInOut.transform(fade),
            child: _shot(i, through),
          ),
        ],
      );
    },
  );

  Widget _shot(int i, double through) {
    final s = trip.shots[i];
    final asset = s.asset;
    if (asset == null) return const SizedBox.shrink();
    return ClipRect(
      child: Transform.scale(
        scale: 1 + .05 * through,
        child: LayoutBuilder(
          builder: (context, box) {
            final side = box.maxWidth;
            return Stack(
              fit: StackFit.expand,
              children: [
                Image.asset(
                  asset,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) =>
                      const ColoredBox(color: Color(0xff172840)),
                ),
                if (s.camera != null && s.at != null)
                  StillFigure(
                    avatar: avatar,
                    stand: StillStand.at(s.camera!, s.at!),
                    side: side,
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
