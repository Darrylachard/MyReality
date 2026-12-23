import 'dart:async';

import 'package:flutter_scene/scene.dart' show Scene;
import 'package:material_ui/material_ui.dart';

import '../Avatar/avatar_3d_look.dart';
import '../Avatar/avatar_3d_view.dart';
import '../Avatar/avatar_model.dart';
import '../Avatar/avatar_widget.dart';
import '../prototype/life_scene.dart';
import '../prototype/places.dart';
import 'commute.dart';
import 'home_scene.dart';
import 'home_stage.dart';

/// Home's "Your space" card: the character in a 3D room that shows what
/// the Story has earned and bought. Falls back to the 2D room and 2D
/// character on any 3D failure (and in tests).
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

class _HomeRoomState extends State<HomeRoom>
    with SingleTickerProviderStateMixin {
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
      }
    }
    if (!_use3d) {
      // 2D has no moving-in moment: the new home is simply there.
      if (widget.playMoveIn) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _moveInShown());
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _maybeHeadOut();
        _maybeComeHome();
      });
      return;
    }
    unawaited(_loadHome());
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
        )
          ..addListener(_stageChanged);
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
      if (mounted) setState(() => _failed = true);
      if (widget.playMoveIn) _moveInShown();
      if (widget.headingOut != null) widget.onHeadingOutShown?.call();
      if (widget.comingHome != null) widget.onComingHomeShown?.call();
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

  /// Heading out (clock in). Reduced motion, 2D or no room: straight to
  /// the room showing the character away.
  void _maybeHeadOut() {
    final caption = widget.headingOut;
    if (caption == null || _moment != null) return;
    final stage = _stage;
    if (stage == null && _use3d) return; // starts once the room is ready
    if (stage == null || _reduced) {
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
    unawaited(
      stage.playHeadingOut(
        clip: widget.commute,
        bag: widget.bag,
        place: widget.place,
        onDone: _momentShown,
      ),
    );
  }

  /// Coming home (clock out). Reduced motion, 2D or no room: the character
  /// is simply back.
  void _maybeComeHome() {
    final caption = widget.comingHome;
    if (caption == null || _moment != null) return;
    final stage = _stage;
    if (stage == null && _use3d) return;
    if (stage == null || _reduced) {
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
    if (stage == null) return;
    _momentOut ? stage.skipHeadingOut() : stage.skipComingHome();
  }

  void _momentShown() {
    final out = _momentOut;
    if (mounted) setState(() => _moment = null);
    out ? widget.onHeadingOutShown?.call() : widget.onComingHomeShown?.call();
  }

  void _maybeDeliver() {
    if (!widget.playDelivery) return;
    final stage = _stage;
    if (stage == null) {
      // 2D: the bag is simply there; nothing to play.
      if (!_use3d) _deliveryShown();
      return;
    }
    if (MediaQuery.disableAnimationsOf(context)) {
      _deliveryShown();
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
    if (stage == null) {
      // Still loading (it starts once the room is ready) or 2D.
      if (!_use3d) _moveInShown();
      return;
    }
    // Reduced motion: straight to the new room.
    if (MediaQuery.disableAnimationsOf(context)) {
      _moveInShown();
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(stage.playMoveIn(onDone: _moveInShown));
      _moveIn.forward(from: 0);
      setState(() => _movingIn = true);
    });
  }

  void _skipMoveIn() {
    _moveIn.value = 1;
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
    if (mounted && _delivering) setState(() => _delivering = false);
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

  Widget _room2d() => LifeRoom2d(
    avatar: widget.avatar,
    owned: widget.owned,
    reaction: widget.reaction,
    event: widget.event,
  );

  /// A delivery is about to play or is on the street shot: the line under
  /// the room must not say the food is here yet (task 17).
  bool get _waitingForFood =>
      _delivering ? _street : widget.playDelivery && _use3d && !_reduced;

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
      room = _room2d();
    } else if (home == null || stage == null) {
      // A still of the room straight away, while the scene loads.
      room = _still(HomeScene.resolve(widget.homeId));
    } else {
      room = Semantics(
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
              fallback: _room2d(),
            ),
          ),
        ),
      );
    }
    final away = _dressing.awayNote;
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
            aspectRatio: _use3d ? 1.0 : 1.4,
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
                      onPressed: () => stage?.skipDelivery(),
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
                        child: _Bubble(
                          moment,
                          key: const ValueKey('clockMoment'),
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
