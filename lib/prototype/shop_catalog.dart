/// Everything the Shop sells, in one place. Pure data (no Flutter imports),
/// so Story rules and tests can use it.
///
/// Brand names are invented for MyReality. Each was web-searched on
/// Dec 9, 2026 and no existing product of that name turned up (that is not
/// a legal trademark clearance). No real brands or logos.
library;

enum ShopKind { food, subscription, home }

/// How a food purchase reaches the room.
enum FoodArrival {
  /// Delivered: a car pulls up, then the bag is on the desk.
  delivery,

  /// Just appears in the room (carried home).
  carried,

  /// Eaten out: nothing to show, a short "back home" note.
  away,
}

/// Simple original logo mark: a shape plus a colour.
enum MarkShape { circle, roundedSquare, diamond, ring, bars }

class ShopItem {
  const ShopItem({
    required this.id,
    required this.name,
    required this.kind,
    required this.cents,
    required this.blurb,
    this.brand,
    this.mark = MarkShape.circle,
    this.markColor = 0xFF2CC7B5,
    this.arrival = FoodArrival.carried,
  });

  final String id;
  final String name;
  final ShopKind kind;

  /// One-time price, or the weekly price of a subscription.
  final int cents;
  final String blurb;
  final String? brand;
  final MarkShape mark;
  final int markColor;
  final FoodArrival arrival;

  String get title => brand == null ? name : '$brand · $name';
}

class ShopCatalog {
  ShopCatalog._();

  static const food = <ShopItem>[
    ShopItem(
      id: 'coffee',
      name: 'Coffee',
      kind: ShopKind.food,
      cents: 500,
      blurb: 'A good cup for the desk.',
      mark: MarkShape.circle,
      markColor: 0xFFB9875A,
    ),
    ShopItem(
      id: 'snack',
      name: 'Snack run',
      kind: ShopKind.food,
      cents: 800,
      blurb: 'Chips, fruit, something sweet.',
      mark: MarkShape.diamond,
      markColor: 0xFFF2B84B,
    ),
    ShopItem(
      id: 'takeout',
      name: 'Takeout dinner',
      brand: 'Bitewagon',
      kind: ShopKind.food,
      cents: 2400,
      blurb: 'Delivered to your door.',
      mark: MarkShape.roundedSquare,
      markColor: 0xFFFF7A59,
      arrival: FoodArrival.delivery,
    ),
    ShopItem(
      id: 'groceries',
      name: 'Grocery run',
      kind: ShopKind.food,
      cents: 4000,
      blurb: 'Fresh food for the week.',
      mark: MarkShape.bars,
      markColor: 0xFF7BD389,
    ),
    ShopItem(
      id: 'dinner_out',
      name: 'Dinner out',
      kind: ShopKind.food,
      cents: 3500,
      blurb: 'A night out. Back home after.',
      mark: MarkShape.ring,
      markColor: 0xFFE58FB0,
      arrival: FoodArrival.away,
    ),
  ];

  static const subscriptions = <ShopItem>[
    ShopItem(
      id: 'streaming',
      name: 'Streaming',
      brand: 'Reelnest',
      kind: ShopKind.subscription,
      cents: 500,
      blurb: 'Shows and films on your TV.',
      mark: MarkShape.roundedSquare,
      markColor: 0xFFE5484D,
    ),
    ShopItem(
      id: 'music',
      name: 'Music',
      brand: 'Humlark',
      kind: ShopKind.subscription,
      cents: 300,
      blurb: 'A speaker on your desk.',
      mark: MarkShape.circle,
      markColor: 0xFF9B8CFF,
    ),
    ShopItem(
      id: 'gym',
      name: 'Gym',
      brand: 'Ironloft',
      kind: ShopKind.subscription,
      cents: 1000,
      blurb: 'Your gym bag waits by the door.',
      mark: MarkShape.bars,
      markColor: 0xFFF2B84B,
    ),
    ShopItem(
      id: 'gaming',
      name: 'Cloud gaming',
      brand: 'Arcadrift',
      kind: ShopKind.subscription,
      cents: 600,
      blurb: 'A controller by the TV.',
      mark: MarkShape.diamond,
      markColor: 0xFF2CC7B5,
    ),
  ];

  /// Unchanged from the original prototype: same IDs, prices, unlock rule.
  static const home = <ShopItem>[
    ShopItem(
      id: 'plant',
      name: 'Desk plant',
      kind: ShopKind.home,
      cents: 3000,
      blurb: 'A bit of green on the desk.',
    ),
    ShopItem(
      id: 'workspace',
      name: 'Workspace upgrade',
      kind: ShopKind.home,
      cents: 10000,
      blurb: 'A better desk setup.',
    ),
    ShopItem(
      id: 'reward',
      name: 'Final workspace reward',
      kind: ShopKind.home,
      cents: 40000,
      blurb: 'Paid from Savings at Story end.',
    ),
  ];

  static ShopItem? byId(String id) {
    for (final item in [...food, ...subscriptions, ...home]) {
      if (item.id == id) return item;
    }
    return null;
  }

  static ShopItem? foodById(String id) {
    for (final item in food) {
      if (item.id == id) return item;
    }
    return null;
  }

  static ShopItem? subscriptionById(String id) {
    for (final item in subscriptions) {
      if (item.id == id) return item;
    }
    return null;
  }
}
