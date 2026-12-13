/// Where a timed activity happens (task 13, Part B): out at a place, or at
/// home. Pure data, no Flutter imports. Every name and sign is made up.
library;

enum Place {
  gym('Gym', 'the gym', 'Ironleaf Gym'),
  park('Park', 'the park', 'Willow Park'),
  office('Office', 'the office', 'Harborview Offices'),
  jobSite('Job site', 'work', 'Kestrel Supply Co.'),
  campus('Campus', 'campus', 'Westbrook College'),
  library('Library', 'the library', 'Elm Street Library'),
  cafe('Café', 'the café', 'Little Lantern Café'),
  studio('Studio', 'the studio', 'Loft Nine Studio'),
  home('At home', 'home', '');

  const Place(this.label, this.the, this.sign);

  /// Picker label ("Job site"), the place in a sentence ("Off to the
  /// library."), and its made-up sign for the arrival scene.
  final String label, the, sign;

  bool get out => this != home;

  /// The places out, in picker order (At home is offered separately).
  static const outside = [
    gym,
    park,
    office,
    jobSite,
    campus,
    library,
    cafe,
    studio,
  ];

  static Place? byName(String? name) {
    for (final p in values) {
      if (p.name == name) return p;
    }
    return null;
  }
}

/// How the user usually gets there (life state). The car comes later with
/// the transport ladder; it is not offered here.
enum Commute {
  walk('Walk'),
  bus('Bus'),
  bike('Bike');

  const Commute(this.label);
  final String label;

  static Commute byName(String? name) =>
      values.firstWhere((c) => c.name == name, orElse: () => walk);
}
