/// The housing ladder, in one place. Pure data (no Flutter imports), so the
/// Story rules, screens and tests all read the same numbers.
///
/// Rent is weekly, charged on payday after essentials and before
/// subscriptions, only while a Story is running. It is the same for every
/// goal length, because the weekly pay is the same for everyone.
///
/// Moving up (Dec 12 2026, "your goal sets the pace") needs three things,
/// see journey.dart: the journey milestone for the step, the home's
/// consistency bar, and the money (a deposit scaled to the goal length, and
/// no rent on hold). Numbers are tuned to the real wage, tax and
/// $60/workday essentials math in story_state.dart and proven in
/// test/goal_pace_test.dart for goals of 1 to 12 months.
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
    this.consistencyNeeded = 0,
    this.starter = false,
  });

  final String id, name, blurb;

  /// 0 for both start homes, then 1–4 up the ladder.
  final int rung;
  final int weeklyRentCents;

  /// Paid once from Savings on moving in (0 for start homes), for a
  /// 3-month goal. Other lengths scale it: see [depositFor].
  final int depositCents;

  /// Ledger title of the weekly charge.
  final String rentLabel;

  /// Who sends inbox messages about this home.
  final String sender;

  /// The journey's consistency (average weighted completion of its plan
  /// days so far, paused days left out) needed to move in.
  final double consistencyNeeded;
  final bool starter;

  /// The deposit for a goal of [months]: the 3-month deposit scaled by
  /// months / 3, rounded to $5 (at least $5). A shorter climb has fewer
  /// paydays between steps, so each step costs less; a longer one costs more.
  int depositFor(int months) {
    if (depositCents == 0) return 0;
    final scaled = depositCents * months / 3;
    return (scaled / 500).round().clamp(1, 1 << 30) * 500;
  }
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
      consistencyNeeded: .25,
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
      consistencyNeeded: .5,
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
      consistencyNeeded: .7,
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
      consistencyNeeded: .8,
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

  static const topRung = 4;

  /// The next home up from [id], or null at the top.
  static HomeInfo? nextAfter(String id) {
    final rung = byId(id)?.rung ?? 0;
    return rung >= 4 ? null : atRung(rung + 1);
  }
}
