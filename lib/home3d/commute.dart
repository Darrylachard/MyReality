/// How the character gets somewhere in the heading-out and coming-home
/// moments. Data only, so the stage plays whatever clip it is handed.
///
/// TRANSPORT LADDER HOOK: later rungs (used car, dream car) add a clip here
/// (a mode and a vehicle model under assets/home3d/vehicles/) and a branch
/// in `TripPlan.headingOut` / `comingHome` (home3d/trip.dart) for how it
/// moves. `commuteFor` in prototype/clock_views.dart picks the clip from
/// the life state.
library;

enum CommuteMode { walk, bus, bike }

class CommuteClip {
  const CommuteClip({
    required this.id,
    required this.mode,
    required this.streetMetres,
    this.vehicle,
  });

  final String id;
  final CommuteMode mode;

  /// How far the character walks or rides off along the street (the bus
  /// drives right out of the shot).
  final double streetMetres;

  /// A model under assets/home3d/ ridden or driven in the street shot (null:
  /// on foot).
  final String? vehicle;

  bool get onFoot => vehicle == null;

  static const walk = CommuteClip(
    id: 'walk',
    mode: CommuteMode.walk,
    streetMetres: 3.4,
  );

  static const bus = CommuteClip(
    id: 'bus',
    mode: CommuteMode.bus,
    streetMetres: 14,
    vehicle: 'vehicles/bus',
  );

  static const bike = CommuteClip(
    id: 'bike',
    mode: CommuteMode.bike,
    streetMetres: 9,
    vehicle: 'vehicles/bike',
  );

  static const all = [walk, bus, bike];

  static CommuteClip byId(String? id) =>
      all.firstWhere((c) => c.id == id, orElse: () => walk);
}
