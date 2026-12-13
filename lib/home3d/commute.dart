/// How the character gets somewhere in the heading-out and coming-home
/// moments. Data only, so the stage plays whatever clip it is handed.
///
/// TRANSPORT LADDER HOOK: later rungs (used car, dream car) add clips here:
/// a vehicle model, a street path and timings. `commuteFor` in
/// prototype/clock_views.dart picks the clip from the life state.
library;

enum CommuteMode { walk, bus, bike }

class CommuteClip {
  const CommuteClip({
    required this.id,
    required this.mode,
    required this.streetSeconds,
    required this.streetMetres,
    this.vehicle,
    this.waitSeconds = 0,
  });

  final String id;
  final CommuteMode mode;

  /// How long the street shot lasts, and how far the character (or the
  /// vehicle) travels in it.
  final double streetSeconds, streetMetres;

  /// A model under assets/home3d/ ridden or driven in the street shot (null:
  /// on foot).
  final String? vehicle;

  /// Bus: seconds at the stop before the bus pulls up.
  final double waitSeconds;

  bool get onFoot => vehicle == null;

  static const walk = CommuteClip(
    id: 'walk',
    mode: CommuteMode.walk,
    streetSeconds: 2.4,
    streetMetres: 3.4,
  );

  static const bus = CommuteClip(
    id: 'bus',
    mode: CommuteMode.bus,
    streetSeconds: 4.2,
    streetMetres: 14,
    vehicle: 'vehicles/bus',
    waitSeconds: 0.6,
  );

  static const bike = CommuteClip(
    id: 'bike',
    mode: CommuteMode.bike,
    streetSeconds: 2.8,
    streetMetres: 9,
    vehicle: 'vehicles/bike',
  );

  static const all = [walk, bus, bike];

  static CommuteClip byId(String? id) =>
      all.firstWhere((c) => c.id == id, orElse: () => walk);
}
