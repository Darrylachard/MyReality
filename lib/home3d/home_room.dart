import 'dart:async';

import 'package:flutter_scene/scene.dart' show Scene;
import 'package:material_ui/material_ui.dart';

import '../Avatar/avatar_3d_look.dart';
import '../Avatar/avatar_3d_view.dart';
import '../Avatar/avatar_model.dart';
import '../Avatar/avatar_widget.dart';
import '../prototype/graphics_info.dart';
import '../prototype/places.dart';
import 'commute.dart';
import 'home_scene.dart';
import 'home_stage.dart';
import 'home_still.dart';
import 'place_scene.dart';

/// Home's "Your space" card: the character in a 3D room that shows what
/// the Story has earned and bought. On a phone that can't run the 3D (and in
/// tests) it is a calmer version of the same room: the rendered pictures with
/// the still character, and trips that fade from place to place.
class HomeRoom extends StatefulWidget {
  const HomeRoom({
    super.key,
    required this.avatar,
    required this.owned,
    required this.activeSubscriptions,
    required this.freshFood,
    required this.onEdit,
    this.homeId = HomeScene.firstApartment,
    this.playMoveIn = false,
    this.onMoveInShown,
    this.customized = false,
    this.reaction = AvatarReaction.neutral,
    this.event = 0,
    this.caption,
    this.playDelivery = false,
    this.onDeliveryShown,
    this.dream = '',
    this.props = const [],
    this.awayLabel,
    this.headingOut,
    this.onHeadingOutShown,
    this.comingHome,
    this.onComingHomeShown,
    this.bag = 'items/gym_bag',
    this.commute = CommuteClip.walk,
    this.place = Place.gym,
    this.workingAtHome = false,
    this.arrival,
  });

  /// Shown while the arrival shot plays ("Made it. Let’s work.").
  final String? arrival;

  /// Where the clock-in moment goes (task 13). At home there's no trip.
  final Place place;

  /// Clocked in to an activity done at home: the character stays and works
  /// in the room ("Working at home · 0:42").
  final bool workingAtHome;

  /// Clocked in: "At the gym · 0:42". The room shows the character away.
  final String? awayLabel;

  /// Play heading out with this caption ("Off to the gym. Let’s go.").
  final String? headingOut;
  final VoidCallback? onHeadingOutShown;

  /// Play coming home with this caption ("Back home. 52 minutes done.").
  final String? comingHome;
  final VoidCallback? onComingHomeShown;

  /// What the character carries out (`assets/home3d/<bag>.glb`).
  final String bag;
  final CommuteClip commute;

  /// Activity props to show, most important first (see room_props.dart).
  final List<PropRequest> props;

  /// Shown on a poster on the wall (empty: no poster).
  final String dream;

  final AvatarModel avatar;
  final Set<String> owned;
  final Set<String> activeSubscriptions;
  final Set<String> freshFood;
  final VoidCallback? onEdit;
  final bool customized;
  final AvatarReaction reaction;
  final int event;

  /// A line under the room (null: none; the room speaks for itself).
  final String? caption;

  /// Play the takeout delivery once the room is ready (motion allowed).
  final bool playDelivery;

  /// Called once the delivery was played, skipped or not possible.
  final VoidCallback? onDeliveryShown;

  /// Which home to show (`assets/home3d/<homeId>/`).
  final String homeId;

  /// Play the short moving-in moment once the new room is ready.
  final bool playMoveIn;
  final VoidCallback? onMoveInShown;

  @override
  State<HomeRoom> createState() => _HomeRoomState();
}

class _HomeRoomState extends State<HomeRoom> with TickerProviderStateMixin {
  HomeScene? _home;
  HomeStage? _stage;
  bool _failed = false;
  bool _delivering = false;
  bool _movingIn = false;

  /// The caption of the clock-in / clock-out moment playing now.
  String? _moment;
  bool _momentOut = false;
  late final AnimationController _moveIn = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: (MoveInTimeline.total * 1000).round()),
  );

  /// Without 3D: the trip or delivery playing as pictures, and its clock.
  CalmTrip? _calm;
  VoidCallback? _calmDone;
  bool _homeMissing = false;
  late final AnimationController _calmClock = AnimationController(vsync: this)
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) _finishCalm();
    });

  HomeDressing get _dressing => HomeDressing.of(
    owned: widget.owned,
    activeSubscriptions: widget.activeSubscriptions,
    freshFood: widget.freshFood,
    home: _home,
    props: widget.props,
  );

  bool get _use3d => !Avatar3dView.disabled && !_failed;

  @override
  void initState() {
    super.initState();
    if (_use3d) {
      try {
        // Throws at once without Flutter GPU (old devices, tests): use 2D.
        Scene().dispose();
      } catch (e) {
        _failed = true;
        GraphicsInfo.failed(e);
      }
    }
    unawaited(_use3d ? _loadHome() : _loadStillHome());
  }

  /// Without 3D: the same room data, for the pictures.
  Future<void> _loadStillHome() async {
    final id = HomeScene.resolve(widget.homeId);
    var home = HomeScene.loaded(id);
    try {
      home ??= await HomeScene.load(id);
    } catch (e) {
      debugPrint('HomeRoom: no room data, plain picture only. $e');
    }
    if (!mounted || id != HomeScene.resolve(widget.homeId)) return;
    setState(() {
      _home = home;
      _homeMissing = home == null;
    });
    // After the frame: these can call back into Home.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _playWaiting();
    });
  }

  /// Whatever Home asked for before the room was ready.
  void _playWaiting() {
    _maybeDeliver();
    _maybeMoveIn();
    _maybeHeadOut();
    _maybeComeHome();
  }

  /// The room data is still on its way; moments start once it is here.
  bool get _notReady =>
      _use3d ? _stage == null : _home == null && !_homeMissing;

  /// The 3D gave up after the room was set up: carry on with the pictures,
  /// starting any moment that was waiting for (or stuck in) the 3D.
  void _stageFailed() {
    if (!mounted || _failed) return;
    _stage?.removeListener(_stageChanged);
    _stage?.dispose();
    _moveIn.stop();
    setState(() {
      _failed = true;
      _stage = null;
      _moment = null;
      _arriving = _delivering = _street = _movingIn = false;
    });
    unawaited(_loadStillHome());
  }

  void _playCalm(CalmTrip trip, VoidCallback done) {
    _finishCalm(); // one at a time; the earlier one still counts as shown
    setState(() => _calm = trip);
    _calmDone = done;
    _calmClock
      ..duration = Duration(milliseconds: (trip.seconds * 1000).round())
      ..forward(from: 0);
  }

  void _finishCalm() {
    if (_calm == null) return;
    final done = _calmDone;
    _calmDone = null;
    _calmClock.stop();
    if (mounted) setState(() => _calm = null);
    done?.call();
  }

  /// The place's own arrival picture; null when it can't be read.
  Future<PlaceScene?> _placeScene() async {
    try {
      return PlaceScene.loaded(widget.place) ??
          await PlaceScene.load(widget.place);
    } catch (e) {
      debugPrint('HomeRoom: no arrival picture. $e');
      return null;
    }
  }

  /// Out: the room, the street, the place. Home: the same, backwards.
  Future<void> _playCalmTrip({required bool out}) async {
    final home = _home!;
    final place = await _placeScene();
    if (!mounted || _moment == null) return;
    final way = home.route?.walkway;
    final street = CalmShot(
      home.street.backdrop,
      1.9,
      camera: home.street.camera,
      at: way == null || way.isEmpty ? null : way.first,
    );
    final there = place == null
        ? null
        : CalmShot(
            place.set.backdrop,
            2.1,
            camera: place.set.camera,
            // The path starts out of the picture; its next point is in front
            // of the door.
            at: place.path[place.path.length > 1 ? 1 : 0],
          );
    _playCalm(
      CalmTrip(
        out
            ? [const CalmShot.room(.9), street, ?there]
            : [?there, street, const CalmShot.room(1.2)],
        arrival: out && there != null,
      ),
      _momentShown,
    );
  }

  Future<void> _loadHome() async {
    try {
      final home = await HomeScene.load(HomeScene.resolve(widget.homeId));
      if (!mounted) return;
      setState(() {
        _home = home;
        _stage = HomeStage(
          home,
          _dressing,
          initialDream: widget.dream,
          momSkin: Avatar3dLook.of(widget.avatar).skin,
        )..addListener(_stageChanged);
      });
      _stage!
        ..away =
            widget.awayLabel != null &&
            widget.headingOut == null &&
            !widget.workingAtHome
        ..working = widget.workingAtHome
        ..preloadBag(widget.bag);
      // Once the room has settled, load what a trip needs (vehicle, stop,
      // the place's backdrop) so the first clock-in doesn't stutter.
      final stage = _stage!;
      Future<void>.delayed(const Duration(seconds: 2), () {
        if (!mounted || !identical(stage, _stage) || _reduced) return;
        unawaited(
          stage.preloadTrip(
            clip: widget.commute,
            bag: widget.bag,
            place: widget.place,
          ),
        );
      });
      _maybeDeliver();
      _maybeMoveIn();
      _maybeHeadOut();
      _maybeComeHome();
    } catch (e) {
      debugPrint('HomeRoom: no 3D home, showing 2D. $e');
      GraphicsInfo.failed(e);
      if (!mounted) return;
      setState(() => _failed = true);
      unawaited(_loadStillHome());
    }
  }

  bool _arriving = false;

  /// The delivery's street shot is on screen (the food isn't here yet).
  bool _street = false;

  void _stageChanged() {
    final street = (_stage?.delivering ?? false) && _stage!.showingStreet;
    if (street != _street && mounted) setState(() => _street = street);
    final arriving = _stage?.arriving ?? false;
    if (arriving != _arriving && mounted) {
      setState(() => _arriving = arriving);
    }
    final delivering = _stage?.delivering ?? false;
    if (delivering != _delivering && mounted) {
      setState(() => _delivering = delivering);
    }
  }

  @override
  void didUpdateWidget(HomeRoom old) {
    super.didUpdateWidget(old);
    _stage?.dressing = _dressing;
    _stage?.dream = widget.dream;
    if (widget.homeId != old.homeId && !_use3d) {
      _home = null;
      _homeMissing = false;
      unawaited(_loadStillHome());
    }
    if (widget.homeId != old.homeId && _use3d) {
      _stage?.removeListener(_stageChanged);
      _stage?.dispose();
      _stage = null;
      _home = null;
      unawaited(_loadHome());
    }
    if (widget.playMoveIn && !old.playMoveIn) _maybeMoveIn();
    if (widget.playDelivery && !old.playDelivery) _maybeDeliver();
    if (widget.headingOut != null && old.headingOut == null) _maybeHeadOut();
    if (widget.comingHome != null && old.comingHome == null) _maybeComeHome();
    if (_moment == null) {
      _stage?.away = widget.awayLabel != null && !widget.workingAtHome;
      _stage?.working = widget.workingAtHome;
    }
  }

  bool get _reduced => MediaQuery.disableAnimationsOf(context);

  /// Heading out (clock in). Reduced motion or no room: straight to the
  /// character being away. Without 3D the trip plays as pictures.
  void _maybeHeadOut() {
    final caption = widget.headingOut;
    if (caption == null || _moment != null) return;
    final stage = _stage;
    if (_notReady) return; // starts once the room is ready
    if (_home == null || _reduced) {
      stage?.away = true;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => widget.onHeadingOutShown?.call(),
      );
      return;
    }
    setState(() {
      _moment = caption;
      _momentOut = true;
    });
    if (stage == null) {
      unawaited(_playCalmTrip(out: true));
      return;
    }
    unawaited(
      stage.playHeadingOut(
        clip: widget.commute,
        bag: widget.bag,
        place: widget.place,
        onDone: _momentShown,
      ),
    );
  }

  /// Coming home (clock out). Reduced motion or no room: the character is
  /// simply back. Without 3D the trip plays as pictures.
  void _maybeComeHome() {
    final caption = widget.comingHome;
    if (caption == null || _moment != null) return;
    final stage = _stage;
    if (_notReady) return;
    if (_home == null || _reduced) {
      stage?.away = false;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => widget.onComingHomeShown?.call(),
      );
      return;
    }
    setState(() {
      _moment = caption;
      _momentOut = false;
    });
    if (stage == null) {
      unawaited(_playCalmTrip(out: false));
      return;
    }
    unawaited(
      stage.playComingHome(
        clip: widget.commute,
        bag: widget.bag,
        onDone: _momentShown,
      ),
    );
  }

  void _skipMoment() {
    final stage = _stage;
    if (stage == null) {
      // Skipped before the pictures were ready: still counts as shown.
      _calm == null ? _momentShown() : _finishCalm();
      return;
    }
    _momentOut ? stage.skipHeadingOut() : stage.skipComingHome();
  }

  void _momentShown() {
    final out = _momentOut;
    if (mounted) setState(() => _moment = null);
    out ? widget.onHeadingOutShown?.call() : widget.onComingHomeShown?.call();
    // Clocked out while still on the way there (or back in while on the way
    // home): that trip was waiting for this one.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) out ? _maybeComeHome() : _maybeHeadOut();
    });
  }

  void _maybeDeliver() {
    if (!widget.playDelivery) return;
    final stage = _stage;
    if (_notReady || _delivering) return;
    if (_home == null || _reduced) {
      _deliveryShown();
      return;
    }
    if (stage == null) {
      setState(() => _delivering = _street = true);
      _playCalm(
        CalmTrip([
          CalmShot(_home!.street.backdrop, 2.6),
          const CalmShot.room(1.2),
        ]),
        _deliveryShown,
      );
      return;
    }
    // Wait one frame so the room is on screen before the street cut.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(stage.playDelivery(onDone: _deliveryShown));
      setState(() => _delivering = true);
    });
  }

  void _maybeMoveIn() {
    if (!widget.playMoveIn || _movingIn) return;
    final stage = _stage;
    if (_notReady) return; // starts once the room is ready
    // Reduced motion: straight to the new room.
    if (_home == null || _reduced) {
      _moveInShown();
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _movingIn) return;
      setState(() => _movingIn = true);
      if (stage != null) {
        unawaited(stage.playMoveIn(onDone: _moveInShown));
        _moveIn.forward(from: 0);
      } else {
        // The new room fades in with its name.
        _moveIn.forward(from: 0).whenComplete(() {
          if (mounted && _movingIn) _moveInShown();
        });
      }
    });
  }

  void _skipMoveIn() {
    _moveIn.value = 1; // without 3D this also ends the moment
    if (!_movingIn) return;
    final stage = _stage;
    if (stage != null && stage.movingIn) {
      stage.skipMoveIn(); // calls _moveInShown when done
    } else {
      _moveInShown();
    }
  }

  void _moveInShown() {
    if (mounted && _movingIn) setState(() => _movingIn = false);
    widget.onMoveInShown?.call();
  }

  void _deliveryShown() {
    if (mounted && _delivering) {
      setState(() => _delivering = _street = false);
    }
    widget.onDeliveryShown?.call();
  }

  @override
  void dispose() {
    // A clock moment cut short (the room scrolled away) still counts as
    // shown, so Home moves on to the recap.
    if (_moment != null) {
      final done = _momentOut
          ? widget.onHeadingOutShown
          : widget.onComingHomeShown;
      WidgetsBinding.instance.addPostFrameCallback((_) => done?.call());
    }
    _moveIn.dispose();
    _calmClock.dispose();
    _stage?.removeListener(_stageChanged);
    _stage?.dispose();
    super.dispose();
  }

  /// The room's rendered backdrop, shown until the 3D scene is ready.
  Widget _still(String homeId) => Image.asset(
    'assets/home3d/$homeId/room.jpg',
    key: const ValueKey('roomStill'),
    fit: BoxFit.cover,
    errorBuilder: (_, _, _) => const ColoredBox(color: Color(0xff172840)),
  );

  /// The room as pictures (no 3D).
  Widget _calmRoom() {
    final home = _home;
    if (home == null) return _still(HomeScene.resolve(widget.homeId));
    return HomeStill(
      home: home,
      dressing: _dressing,
      avatar: widget.avatar,
      dream: widget.dream,
      momSkin: Avatar3dLook.of(widget.avatar).skin,
      away:
          widget.awayLabel != null &&
          !widget.workingAtHome &&
          widget.headingOut == null &&
          _moment == null,
    );
  }

  /// A delivery is about to play or is on the street shot: the line under
  /// the room must not say the food is here yet (task 17).
  bool get _waitingForFood =>
      _delivering ? _street : widget.playDelivery && !_reduced;

  String get _label {
    final d = _dressing;
    final names = <String>[
      if (widget.owned.contains('plant')) 'a plant',
      if (widget.owned.contains('workspace')) 'a desk lamp',
      if (widget.owned.contains('reward')) 'a big display',
      if (d.tvOn) 'the TV on',
      for (final p in d.items)
        if (HomeDressing.foodItem.containsValue(p.item))
          switch (p.item) {
            'takeout_bag' => 'takeout on the desk',
            'coffee' => 'a coffee',
            'snack' => 'a snack',
            _ => 'groceries',
          },
    ];
    return 'Your room${names.isEmpty ? '' : ', with ${names.join(', ')}'}';
  }

  @override
  Widget build(BuildContext context) {
    final home = _home;
    final stage = _stage;
    final Widget room;
    if (!_use3d) {
      room = Semantics(
        container: true,
        label: _label,
        image: true,
        child: ExcludeSemantics(child: _calmRoom()),
      );
    } else if (home == null || stage == null) {
      // A still of the room straight away, while the scene loads.
      room = _still(HomeScene.resolve(widget.homeId));
    } else {
      room = Semantics(
        container: true,
        label: _label,
        image: true,
        child: ExcludeSemantics(
          child: LayoutBuilder(
            builder: (context, bounds) => Avatar3dView(
              key: ValueKey(home.id),
              avatar: widget.avatar,
              width: bounds.maxWidth,
              height: bounds.maxHeight,
              maxFrameRate: 30,
              stage: stage,
              loading: _still(home.id),
              fallback: _calmRoom(),
              onFailed: _stageFailed,
            ),
          ),
        ),
      );
    }
    final away = _dressing.awayNote;
    final calm = _calm;
    final moment = _arriving && _moment != null
        ? (widget.arrival ?? _moment)
        : _moment;
    final clockLabel = widget.awayLabel;
    // Clocked in away from home, after the trip: the place's own picture,
    // not an empty bedroom (task 17). The room stays underneath, so a
    // missing picture shows the room and coming home plays as before.
    final atPlace =
        clockLabel != null &&
        !widget.workingAtHome &&
        widget.place.out &&
        moment == null;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AspectRatio(
            // The renders are square; keep the view square so they line up.
            aspectRatio: 1,
            child: Stack(
              fit: StackFit.expand,
              children: [
                room,
                if (atPlace)
                  Positioned.fill(
                    child: Image.asset(
                      'assets/home3d/places/${widget.place.name}/place.jpg',
                      key: const ValueKey('placeStill'),
                      fit: BoxFit.cover,
                      semanticLabel: 'At ${widget.place.the}',
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                  ),
                if (calm != null)
                  Positioned.fill(
                    child: ExcludeSemantics(
                      child: CalmTripView(
                        key: const ValueKey('calmTrip'),
                        trip: calm,
                        animation: _calmClock,
                        avatar: widget.avatar,
                      ),
                    ),
                  ),
                if (stage != null)
                  IgnorePointer(
                    child: ValueListenableBuilder<double>(
                      valueListenable: stage.tripVeil,
                      builder: (context, v, _) => v <= 0
                          ? const SizedBox.shrink()
                          : ColoredBox(
                              color: const Color(0xff0b1424)
                                  .withValues(alpha: v),
                            ),
                    ),
                  ),
                if (_movingIn && home != null)
                  _MoveInVeil(
                    animation: _moveIn,
                    name: home.name,
                    onSkip: _skipMoveIn,
                  ),
                if (_delivering)
                  Positioned(
                    top: 8,
                    right: 8,
                    child: FilledButton.tonal(
                      key: const ValueKey('skipDelivery'),
                      onPressed: () =>
                          stage == null ? _finishCalm() : stage.skipDelivery(),
                      child: const Text('Skip'),
                    ),
                  ),
                if (moment != null) ...[
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: 12,
                    child: IgnorePointer(
                      child: Center(
                        child: calm == null
                            ? _Bubble(
                                moment,
                                key: const ValueKey('clockMoment'),
                              )
                            : AnimatedBuilder(
                                animation: _calmClock,
                                builder: (_, _) => _Bubble(
                                  calm.arrivedAt(
                                        _calmClock.value * calm.seconds,
                                      )
                                      ? widget.arrival ?? moment
                                      : moment,
                                  key: const ValueKey('clockMoment'),
                                ),
                              ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 8,
                    right: 8,
                    child: FilledButton.tonal(
                      key: const ValueKey('skipClockMoment'),
                      onPressed: _skipMoment,
                      child: const Text('Skip'),
                    ),
                  ),
                ],
                if (clockLabel != null && moment == null)
                  Positioned(
                    left: 10,
                    top: 10,
                    right: 10,
                    child: Align(
                      alignment: Alignment.topLeft,
                      child: _Bubble(
                        clockLabel,
                        key: const ValueKey('awayChip'),
                      ),
                    ),
                  ),
                if (moment == null && !_delivering && !_movingIn && !atPlace)
                  Positioned(
                    top: 8,
                    right: 8,
                    child: FilledButton.tonalIcon(
                      key: const ValueKey('editAvatar'),
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xcc0f1b2d),
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: widget.onEdit,
                      icon: const Icon(Icons.tune, size: 16),
                      label: Text(
                        widget.customized ? 'Edit avatar' : 'Create avatar',
                      ),
                    ),
                  ),
                if (away &&
                    !_delivering &&
                    !_movingIn &&
                    clockLabel == null &&
                    moment == null)
                  Positioned(
                    left: 10,
                    top: 10,
                    right: 10,
                    child: Align(
                      alignment: Alignment.topLeft,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: const Color(0xcc0f1b2d),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          child: Text('Back home after dinner out'),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if ((_waitingForFood ? 'Dinner’s on the way.' : widget.caption)
              case final caption?)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
              child: Text(
                caption,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
        ],
      ),
    );
  }
}

/// A short caption on the room view.
class _Bubble extends StatelessWidget {
  const _Bubble(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: const Color(0xcc0f1b2d),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
    ),
  );
}

/// The moving-in overlay: the new room fades in from dark with a short
/// welcome, and a Skip button. The boxes and look-around are in 3D.
class _MoveInVeil extends StatelessWidget {
  const _MoveInVeil({
    required this.animation,
    required this.name,
    required this.onSkip,
  });

  final Animation<double> animation;
  final String name;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: animation,
    builder: (context, _) {
      final t = animation.value * MoveInTimeline.total;
      final veil = MoveInTimeline.veilAt(t);
      final caption = t < 0.3
          ? t / 0.3
          : t > MoveInTimeline.total - 0.5
          ? (MoveInTimeline.total - t) / 0.5
          : 1.0;
      return Stack(
        fit: StackFit.expand,
        children: [
          IgnorePointer(
            child: ColoredBox(
              color: const Color(0xff0b1424).withValues(alpha: veil),
            ),
          ),
          Positioned(
            left: 12,
            right: 12,
            bottom: 12,
            child: IgnorePointer(
              child: Opacity(
                opacity: caption.clamp(0.0, 1.0),
                child: Center(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: const Color(0xcc0f1b2d),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      child: Text(
                        'Moving in · $name',
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: 8,
            right: 8,
            child: FilledButton.tonal(
              key: const ValueKey('skipMoveIn'),
              onPressed: onSkip,
              child: const Text('Skip'),
            ),
          ),
        ],
      );
    },
  );
}
