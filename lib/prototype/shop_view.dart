import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../design/reality_theme.dart';
import 'homes.dart';
import 'housing_view.dart';
import 'shop_catalog.dart';
import 'story_state.dart';

String _dollars(int cents) =>
    NumberFormat.currency(symbol: r'$', decimalDigits: 2).format(cents / 100);
String _price(int cents) =>
    cents % 100 == 0 ? '\$${cents ~/ 100}' : _dollars(cents);
String _day(DateTime d) => DateFormat('MMM d').format(d);

const warning = Color(0xFFF2B84B);

/// An original, made-up logo mark: a simple shape in the item's colour with
/// the brand initial, or an icon for unbranded items.
class LogoMark extends StatelessWidget {
  const LogoMark(this.item, {super.key, this.size = 44, this.dimmed = false});
  final ShopItem item;
  final double size;
  final bool dimmed;

  static const _icons = <String, IconData>{
    'coffee': Icons.coffee_outlined,
    'snack': Icons.cookie_outlined,
    'groceries': Icons.shopping_basket_outlined,
    'dinner_out': Icons.restaurant_outlined,
    'plant': Icons.local_florist_outlined,
    'workspace': Icons.desktop_windows_outlined,
    'reward': Icons.emoji_events_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final color = Color(item.markColor).withValues(alpha: dimmed ? .35 : 1);
    final icon = _icons[item.id];
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(
          painter: _MarkPainter(item.mark, color),
          child: Center(
            child: icon != null
                ? Icon(icon, size: size * .5, color: RealityTheme.background)
                : Text(
                    (item.brand ?? item.name).substring(0, 1),
                    textScaler: TextScaler.noScaling,
                    style: TextStyle(
                      color: RealityTheme.background,
                      fontWeight: FontWeight.w800,
                      fontSize: size * .44,
                      height: 1,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.shape, this.color);
  final MarkShape shape;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    final r = Offset.zero & size;
    switch (shape) {
      case MarkShape.circle:
        canvas.drawOval(r, paint);
      case MarkShape.roundedSquare:
        canvas.drawRRect(
          RRect.fromRectAndRadius(r, Radius.circular(size.width * .28)),
          paint,
        );
      case MarkShape.diamond:
        final c = r.center;
        final path = Path()
          ..moveTo(c.dx, 0)
          ..quadraticBezierTo(size.width * .1, size.height * .1, 0, c.dy)
          ..quadraticBezierTo(
            size.width * .1,
            size.height * .9,
            c.dx,
            size.height,
          )
          ..quadraticBezierTo(
            size.width * .9,
            size.height * .9,
            size.width,
            c.dy,
          )
          ..quadraticBezierTo(size.width * .9, size.height * .1, c.dx, 0);
        canvas.drawPath(path, paint);
      case MarkShape.ring:
        canvas.drawOval(r, paint);
        canvas.drawOval(
          r.deflate(size.width * .07),
          Paint()
            ..color = RealityTheme.background.withValues(alpha: .25)
            ..style = PaintingStyle.stroke
            ..strokeWidth = size.width * .05,
        );
      case MarkShape.bars:
        canvas.drawRRect(
          RRect.fromRectAndRadius(r, Radius.circular(size.width * .5)),
          paint,
        );
    }
  }

  @override
  bool shouldRepaint(_MarkPainter old) =>
      old.shape != shape || old.color != color;
}

/// Short status for a subscription, shared by Shop and Account.
String subscriptionStatus(StoryState data, Subscription sub) {
  final next = data.nextSubscriptionCharge;
  if (sub.paused) {
    return next == null
        ? 'Paused: not enough money on payday'
        : 'Paused: not enough money on payday · retry ${_day(next)}';
  }
  return next == null
      ? 'Active · no more charges this Story'
      : 'Active · next charge ${_day(next)}';
}

class ShopView extends StatefulWidget {
  const ShopView({
    super.key,
    required this.data,
    required this.busy,
    required this.now,
    required this.onBuyFood,
    required this.onSubscribe,
    required this.onCancel,
    required this.onBuyHome,
    required this.onMove,
    this.initialSection = ShopSection.food,
  });
  final StoryState data;
  final bool busy;
  final DateTime now;
  final void Function(ShopItem) onBuyFood;
  final void Function(ShopItem) onSubscribe;
  final void Function(ShopItem) onCancel;
  final void Function(String id) onBuyHome;
  final void Function(HomeInfo) onMove;
  final ShopSection initialSection;

  @override
  State<ShopView> createState() => _ShopViewState();
}

enum ShopSection { food, subscription, home, homes }

class _ShopViewState extends State<ShopView> {
  late ShopSection section = widget.initialSection;

  StoryState get data => widget.data;

  Widget _card(
    ShopItem item, {
    String? status,
    bool warn = false,
    IconData? statusIcon,
    required Widget action,
  }) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LogoMark(item, dimmed: warn),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.brand ?? item.name,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(
                      item.brand == null
                          ? item.blurb
                          : '${item.name} · ${item.blurb}',
                      style: const TextStyle(color: RealityTheme.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (status != null) ...[
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  statusIcon ??
                      (warn
                          ? Icons.pause_circle_outline
                          : Icons.check_circle_outline),
                  size: 18,
                  color: statusIcon != null
                      ? RealityTheme.muted
                      : warn
                      ? warning
                      : RealityTheme.accent,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    status,
                    style: TextStyle(
                      color: statusIcon != null
                          ? RealityTheme.muted
                          : warn
                          ? warning
                          : RealityTheme.accent,
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                Padding(
                  padding: const EdgeInsets.only(left: 58),
                  child: Text(
                    item.kind == ShopKind.subscription
                        ? '${_price(item.cents)} / week'
                        : _price(item.cents),
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                action,
              ],
            ),
          ),
        ],
      ),
    ),
  );

  bool get _canSpend => data.started && !widget.busy;

  List<Widget> _food() => [
    for (final item in ShopCatalog.food)
      _card(
        item,
        action: FilledButton.tonal(
          onPressed: _canSpend ? () => widget.onBuyFood(item) : null,
          child: const Text('Buy'),
        ),
      ),
  ];

  List<Widget> _subs() => [
    if (data.started && data.ended(widget.now))
      const Padding(
        padding: EdgeInsets.only(bottom: 12),
        child: Text('Your Story has finished. No new subscriptions.'),
      ),
    for (final item in ShopCatalog.subscriptions)
      () {
        final sub = data.subscription(item.id);
        return _card(
          item,
          status: sub == null ? null : subscriptionStatus(data, sub),
          warn: sub?.paused ?? false,
          action: sub == null
              ? FilledButton.tonal(
                  onPressed: _canSpend && !data.ended(widget.now)
                      ? () => widget.onSubscribe(item)
                      : null,
                  child: const Text('Subscribe'),
                )
              : OutlinedButton(
                  onPressed: widget.busy ? null : () => widget.onCancel(item),
                  child: const Text('Cancel'),
                ),
        );
      }(),
  ];

  List<Widget> _home() => [
    for (final item in ShopCatalog.home)
      _card(
        item,
        status: item.id == 'reward' && !data.owned.contains('reward')
            ? r'Unlock: Story over · you finished what you set out to do · 80% progress · $400 saved'
            : null,
        statusIcon: Icons.lock_outline,
        action: FilledButton.tonal(
          onPressed: !_canSpend || data.owned.contains(item.id)
              ? null
              : () => widget.onBuyHome(item.id),
          child: Text(
            data.owned.contains(item.id) ? 'Owned' : 'Review purchase',
          ),
        ),
      ),
  ];

  @override
  Widget build(BuildContext context) => ListView(
    key: const ValueKey('shop'),
    padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
    children: [
      Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Shop',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              Flexible(
                // Tight: the value sits at the card edge, not mid-card.
                fit: FlexFit.tight,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const Text(
                      'Available',
                      style: TextStyle(color: RealityTheme.muted),
                    ),
                    Text(
                      _dollars(data.available),
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (kind, label) in [
            (ShopSection.food, 'Food & treats'),
            (ShopSection.subscription, 'Subscriptions'),
            (ShopSection.home, 'Home items'),
            (ShopSection.homes, 'Homes'),
          ])
            ChoiceChip(
              label: Text(label),
              selected: section == kind,
              onSelected: (_) => setState(() => section = kind),
            ),
        ],
      ),
      const SizedBox(height: 16),
      if (!data.started && section != ShopSection.homes)
        const Padding(
          padding: EdgeInsets.only(bottom: 12),
          child: Text('Start your Story to shop.'),
        ),
      ...switch (section) {
        ShopSection.food => _food(),
        ShopSection.subscription => _subs(),
        ShopSection.home => _home(),
        ShopSection.homes => [
          HomesSection(
            data: data,
            now: widget.now,
            busy: widget.busy,
            onMove: widget.onMove,
          ),
        ],
      },
    ],
  );
}

/// Account: the subscriptions you have, with status and cancel.
class SubscriptionsPanel extends StatelessWidget {
  const SubscriptionsPanel({
    super.key,
    required this.data,
    required this.busy,
    required this.onCancel,
  });
  final StoryState data;
  final bool busy;
  final void Function(ShopItem) onCancel;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Subscriptions', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          if (data.subscriptions.isEmpty)
            const Text('None yet. Find them in the Shop.'),
          for (final sub in data.subscriptions)
            if (ShopCatalog.subscriptionById(sub.id) case final item?)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    LogoMark(item, size: 36, dimmed: sub.paused),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${item.brand} · ${_price(item.cents)} / week',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          Text(
                            subscriptionStatus(data, sub),
                            style: TextStyle(
                              color: sub.paused ? warning : RealityTheme.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: busy ? null : () => onCancel(item),
                      child: const Text('Cancel'),
                    ),
                  ],
                ),
              ),
          if (data.subscriptions.isNotEmpty)
            const Text(
              'Charged each payday after essentials. Never from Savings.',
              style: TextStyle(color: RealityTheme.muted, fontSize: 12),
            ),
        ],
      ),
    ),
  );
}

/// Account: money out, bank-statement style, newest first.
class SpendingPanel extends StatelessWidget {
  const SpendingPanel({super.key, required this.data, this.limit = 40});
  final StoryState data;
  final int limit;

  static const _spending = {
    'food',
    'subscription',
    'expense',
    'notice',
    'rent',
    'housing',
  };

  @override
  Widget build(BuildContext context) {
    final entries = [
      for (final e in data.ledger.reversed)
        if (_spending.contains(e.category)) e,
    ].take(limit).toList();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Spending', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            if (entries.isEmpty) const Text('Nothing spent yet.'),
            for (final e in entries)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: const BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: RealityTheme.border, width: .5),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 3,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            e.title,
                            style: TextStyle(
                              color:
                                  e.id.startsWith('pause:') ||
                                      e.id.startsWith('renthold:')
                                  ? warning
                                  : null,
                            ),
                          ),
                          if (e.day.isNotEmpty)
                            Text(
                              _day(DateTime.parse(e.day)),
                              style: const TextStyle(
                                color: RealityTheme.muted,
                                fontSize: 13,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: Text(
                        e.cents == 0 ? '—' : '−${_dollars(e.cents.abs())}',
                        textAlign: TextAlign.right,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
