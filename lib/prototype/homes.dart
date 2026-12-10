/// The housing ladder, in one place. Pure data (no Flutter imports), so the
/// Story rules, screens and tests all read the same numbers.
///
/// Rent is weekly, charged on payday after essentials and before
/// subscriptions, only while a Story is running. Numbers are tuned to the
/// real wage, tax and $64/workday essentials math in story_state.dart and
/// proven in test/housing_test.dart: someone meeting most targets climbs a
/// step each Story; someone who only shows up can stay but not climb.
library;

class HomeInfo {
  const HomeInfo({
    required this.id,
    required this.name,
    required this.rung,
    required this.weeklyRentCents,
    required this.depositCents,
    required this.blurb,
    required this.rentLabel,
    required this.sender,
    this.storiesNeeded = 0,
    this.progressNeeded = 0,
    this.needsRaise = false,
    this.starter = false,
  });

  final String id, name, blurb;

  /// 0 for both start homes, then 1–4 up the ladder.
  final int rung;
  final int weeklyRentCents;

  /// Paid once from Savings on moving in (0 for start homes).
  final int depositCents;

  /// Ledger title of the weekly charge.
  final String rentLabel;

  /// Who sends inbox messages about this home.
  final String sender;

  /// Finished Stories needed before moving in.
  final int storiesNeeded;

  /// Weighted progress the last finished Story must reach (0 = none).
  final double progressNeeded;
  final bool needsRaise;
  final bool starter;
}

class Homes {
  Homes._();

  static const momsPlace = 'moms_place';
  static const firstApartment = 'first_apartment';

  static const all = <HomeInfo>[
    HomeInfo(
      id: momsPlace,
      name: 'Mom’s place',
      rung: 0,
      weeklyRentCents: 2000,
      depositCents: 0,
      starter: true,
      blurb: 'Your old room. You chip in each week.',
      rentLabel: 'Contribution to Mom',
      sender: 'Mom’s place',
    ),
    HomeInfo(
      id: firstApartment,
      name: 'First apartment',
      rung: 0,
      weeklyRentCents: 2000,
      depositCents: 0,
      starter: true,
      blurb: 'A small worn studio. All yours.',
      rentLabel: 'Rent · First apartment',
      sender: 'Your landlord',
    ),
    HomeInfo(
      id: 'motel',
      name: 'Motel room',
      rung: 1,
      weeklyRentCents: 3500,
      depositCents: 3500,
      storiesNeeded: 1,
      blurb: 'More room, a real bed and a kitchenette.',
      rentLabel: 'Rent · Motel room',
      sender: 'Motel front desk',
    ),
    HomeInfo(
      id: 'studio',
      name: 'Studio apartment',
      rung: 2,
      weeklyRentCents: 5000,
      depositCents: 10000,
      storiesNeeded: 2,
      progressNeeded: .7,
      blurb: 'Bright, clean and properly furnished.',
      rentLabel: 'Rent · Studio apartment',
      sender: 'Your landlord',
    ),
    HomeInfo(
      id: 'one_bedroom',
      name: '1-bedroom apartment',
      rung: 3,
      weeklyRentCents: 7000,
      depositCents: 14000,
      storiesNeeded: 3,
      needsRaise: true,
      blurb: 'A separate bedroom and a real living room.',
      rentLabel: 'Rent · 1-bedroom',
      sender: 'Your landlord',
    ),
    HomeInfo(
      id: 'house',
      name: 'House',
      rung: 4,
      weeklyRentCents: 9500,
      depositCents: 38000,
      storiesNeeded: 4,
      progressNeeded: .7,
      blurb: 'Your own front door, a big living room and a yard.',
      rentLabel: 'Rent · House',
      sender: 'Your landlord',
    ),
  ];

  static HomeInfo? byId(String? id) {
    for (final h in all) {
      if (h.id == id) return h;
    }
    return null;
  }

  static HomeInfo atRung(int rung) => all.firstWhere((h) => h.rung == rung);

  /// The next home up from [id], or null at the top.
  static HomeInfo? nextAfter(String id) {
    final rung = byId(id)?.rung ?? 0;
    return rung >= 4 ? null : atRung(rung + 1);
  }
}
