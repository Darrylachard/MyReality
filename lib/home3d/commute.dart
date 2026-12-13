/// How the character gets somewhere in the heading-out and coming-home
/// moments. Data only, so the stage plays whatever clip it is handed.
///
/// TRANSPORT LADDER HOOK (not built, Dec 12 2026): later rungs (bike, bus
/// pass, car) add clips here: a vehicle model, a street path and a speed.
/// `commuteFor` in prototype/clock_views.dart picks the clip; today it
/// always returns [CommuteClip.walk].
library;

class CommuteClip {
  const CommuteClip({
    required this.id,
    required this.streetSeconds,
    required this.streetMetres,
    this.vehicle,
  });

  final String id;

  /// How long the street shot lasts, and how far the character travels in it.
  final double streetSeconds, streetMetres;

  /// A model under assets/home3d/ ridden or driven in the street shot (null:
  /// on foot).
  final String? vehicle;

  bool get onFoot => vehicle == null;

  static const walk = CommuteClip(
    id: 'walk',
    streetSeconds: 1.8,
    streetMetres: 2.6,
  );

  static const all = [walk];

  static CommuteClip byId(String? id) =>
      all.firstWhere((c) => c.id == id, orElse: () => walk);
}
