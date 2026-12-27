import 'dart:convert';

import 'package:flutter/services.dart' show AssetBundle, rootBundle;
import 'package:vector_math/vector_math.dart' as vm;

import '../prototype/places.dart';
import 'home_scene.dart';

/// The arrival shot outside a place (`assets/home3d/places/<place>/place.json`,
/// written by the pipeline's `build_places_s13.py`): a pre-rendered still,
/// its light, and the walk in.
class PlaceScene {
  const PlaceScene({
    required this.place,
    required this.set,
    required this.path,
    required this.throughDoor,
  });

  final Place place;
  final HomeSet set;

  /// From the pavement to the door (or along the park path), in order.
  final List<vm.Vector3> path;

  /// True when the walk ends at a door (the character goes in); false for
  /// the park, where they walk off along the path.
  final bool throughDoor;

  factory PlaceScene.fromJson(Place place, Map<String, dynamic> m) =>
      PlaceScene(
        place: place,
        set: HomeSet.fromJson(m),
        path: [for (final p in m['path'] as List) homeVector(p)],
        throughDoor: m['kind'] != 'path',
      );

  static String assetFor(Place p) =>
      'assets/home3d/places/${p.name}/place.json';

  static final _cache = <Place, Future<PlaceScene>>{};
  static final _ready = <Place, PlaceScene>{};

  /// The place if it has been loaded before, without waiting a frame.
  static PlaceScene? loaded(Place place) => _ready[place];

  /// Null for at-home activities (no trip).
  static Future<PlaceScene>? load(Place place, {AssetBundle? bundle}) {
    if (!place.out) return null;
    return _cache[place] ??= (bundle ?? rootBundle)
        .loadString(assetFor(place))
        .then(
          (s) => _ready[place] = PlaceScene.fromJson(
            place,
            jsonDecode(s) as Map<String, dynamic>,
          ),
        )
        .catchError((Object e) {
          _cache.remove(place);
          throw e;
        });
  }
}
