import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../design/reality_theme.dart';
import 'homes.dart';
import 'tour_page.dart';
import 'story_state.dart';

String _dollars(int cents) =>
    NumberFormat.currency(symbol: r'$', decimalDigits: 2).format(cents / 100);
String _price(int cents) =>
    cents % 100 == 0 ? '\$${cents ~/ 100}' : _dollars(cents);
String _day(String key) =>
    key.isEmpty ? '' : DateFormat('MMM d').format(DateTime.parse(key));

const _amber = Color(0xFFF2B84B);
const _lavender = Color(0xFFB7A8FF);

/// A small square preview of a home: the room render when there is one.
class HomeThumb extends StatelessWidget {
  const HomeThumb(this.home, {super.key, this.size = 64});
  final HomeInfo home;
  final double size;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(14),
    child: SizedBox.square(
      dimension: size,
      child: Image.asset(
        'assets/home3d/${home.id}/room.jpg',
        fit: BoxFit.cover,
        cacheWidth: (size * 3).round(),
        errorBuilder: (_, _, _) => ColoredBox(
          color: RealityTheme.elevated,
          child: Icon(
            home.rung >= 4 ? Icons.house_outlined : Icons.apartment_outlined,
            color: RealityTheme.muted,
          ),
        ),
      ),
    ),
  );
}

/// Story setup, first Story only: "Where does your story start?"
class StartHomeChooser extends StatelessWidget {
  const StartHomeChooser({
    super.key,
    required this.value,
    required this.onChanged,
    this.showTitle = true,
  });
  final String value;
  final ValueChanged<String> onChanged;

  /// False when the screen already has its own heading (onboarding).
  final bool showTitle;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (showTitle) ...[
        Text(
          'Where does your story start?',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 4),
      ],
      const Text(
        'Same weekly cost. You can move up from either.',
        style: TextStyle(color: RealityTheme.muted, fontSize: 13),
      ),
      const SizedBox(height: 10),
      for (final h in Homes.all.where((h) => h.starter))
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Semantics(
            selected: value == h.id,
            button: true,
            child: InkWell(
              key: ValueKey('start:${h.id}'),
              borderRadius: BorderRadius.circular(18),
              onTap: () => onChanged(h.id),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: RealityTheme.elevated,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: value == h.id
                        ? RealityTheme.accent
                        : RealityTheme.border,
                    width: value == h.id ? 2 : 1,
                  ),
                ),
                child: Row(
                  children: [
                    HomeThumb(h, size: 56),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            h.name,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          Text(
                            h.blurb,
                            style: const TextStyle(
                              color: RealityTheme.muted,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (value == h.id)
                      const Icon(
                        Icons.check_circle,
                        color: RealityTheme.accent,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
    ],
  );
}

/// Shop → Homes: where you live, the next step up and what it needs.
class HomesSection extends StatelessWidget {
  const HomesSection({
    super.key,
    required this.data,
    required this.now,
    required this.busy,
    required this.onMove,
  });
  final StoryState data;
  final DateTime now;
  final bool busy;
  final void Function(HomeInfo) onMove;

  @override
  Widget build(BuildContext context) {
    final current = data.homeInfo;
    if (current == null) {
      return const Padding(
        padding: EdgeInsets.only(bottom: 12),
        child: Text('Start your Story to choose where you live.'),
      );
    }
    final next = Homes.nextAfter(current.id);
    final back = data.startHome != null && data.startHome != current.id
        ? Homes.byId(data.startHome)
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                HomeThumb(current),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'YOU LIVE IN',
                        style: TextStyle(
                          fontSize: 11,
                          letterSpacing: 1.5,
                          color: RealityTheme.muted,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        current.name,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        '${_price(current.weeklyRentCents)} / week · ${current.rentLabel.split(' · ').first}',
                        style: const TextStyle(color: RealityTheme.muted),
                      ),
                      if (data.rentOwed > 0)
                        Text(
                          '${_dollars(data.rentOwed)} on hold',
                          style: const TextStyle(color: _amber),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (next == null)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text('Top of the ladder. You made it home.'),
            ),
          )
        else
          _NextHomeCard(
            data: data,
            now: now,
            home: next,
            busy: busy,
            onMove: onMove,
          ),
        const SizedBox(height: 8),
        Text('The ladder', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 4),
        for (final h in Homes.all.where(
          (h) => !h.starter || h.id == data.startHome,
        ))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                Icon(
                  h.id == current.id
                      ? Icons.place
                      : data.homesLived.contains(h.id)
                      ? Icons.check_circle_outline
                      : Icons.radio_button_unchecked,
                  size: 20,
                  color: h.id == current.id
                      ? RealityTheme.accent
                      : RealityTheme.muted,
                ),
                const SizedBox(width: 10),
                Expanded(child: Text(h.name)),
                Text(
                  '${_price(h.weeklyRentCents)} / wk',
                  style: const TextStyle(color: RealityTheme.muted),
                ),
              ],
            ),
          ),
        if (back != null) ...[
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: busy ? null : () => onMove(back),
              child: Text('Move back to ${back.name}'),
            ),
          ),
        ],
      ],
    );
  }
}

class _NextHomeCard extends StatelessWidget {
  const _NextHomeCard({
    required this.data,
    required this.now,
    required this.home,
    required this.busy,
    required this.onMove,
  });
  final StoryState data;
  final DateTime now;
  final HomeInfo home;
  final bool busy;
  final void Function(HomeInfo) onMove;

  @override
  Widget build(BuildContext context) {
    final reqs = data.moveRequirements(now, home.id);
    final ready = data.canMove(now, home.id);
    final met = reqs.where((r) => r.met).length;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                HomeThumb(home),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'NEXT STEP',
                        style: TextStyle(
                          fontSize: 11,
                          letterSpacing: 1.5,
                          color: _lavender,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        home.name,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        home.blurb,
                        style: const TextStyle(color: RealityTheme.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            LinearProgressIndicator(
              value: reqs.isEmpty ? 1 : met / reqs.length,
              borderRadius: BorderRadius.circular(4),
            ),
            const SizedBox(height: 8),
            for (final r in reqs)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      r.met ? Icons.check_circle : Icons.radio_button_unchecked,
                      size: 20,
                      color: r.met ? RealityTheme.accent : RealityTheme.muted,
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: Text(r.label)),
                    if (r.progress != null && !r.met) ...[
                      const SizedBox(width: 8),
                      Flexible(
                        // Tight: the value sits at the card edge, not mid-card.
                        fit: FlexFit.tight,
                        child: Text(
                          r.progress!,
                          textAlign: TextAlign.right,
                          style: const TextStyle(color: RealityTheme.muted),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  Text(
                    '${_price(home.weeklyRentCents)} / week',
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      OutlinedButton.icon(
                        key: const ValueKey('tourNext'),
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) =>
                                TourPage(data: data, now: now, home: home),
                          ),
                        ),
                        icon: const Icon(Icons.threed_rotation, size: 18),
                        label: const Text('Tour'),
                      ),
                      FilledButton(
                        onPressed: ready && !busy ? () => onMove(home) : null,
                        child: Text(ready ? 'Move' : 'Not yet'),
                      ),
                    ],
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

/// The move confirm sheet: new rent, deposit, what changes. Returns true to
/// move.
Future<bool> confirmMove(
  BuildContext context,
  StoryState data,
  HomeInfo home,
) async {
  final current = data.homeInfo!;
  final deposit = data.homesLived.contains(home.id) ? 0 : home.depositCents;
  final up = home.rung > current.rung;
  return await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (c) => SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: Image.asset(
                    'assets/home3d/${home.id}/room.jpg',
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) =>
                        const ColoredBox(color: RealityTheme.elevated),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                up ? 'Move to ${home.name}?' : 'Move back to ${home.name}?',
                style: Theme.of(c).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              _row(
                'Rent',
                '${_price(current.weeklyRentCents)} → ${_price(home.weeklyRentCents)} / week',
              ),
              if (deposit > 0) ...[
                _row('Deposit from Savings', _dollars(deposit)),
                _row('Savings after', _dollars(data.savings - deposit)),
              ],
              const SizedBox(height: 8),
              const Text(
                'Your things and subscriptions come with you. '
                'Rent is paid on payday after essentials.',
                style: TextStyle(color: RealityTheme.muted),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: Text(deposit > 0 ? 'Pay deposit and move' : 'Move'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('Not now'),
              ),
            ],
          ),
        ),
      ) ==
      true;
}

Widget _row(String label, String value) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 4),
  child: Row(
    children: [
      Expanded(child: Text(label)),
      const SizedBox(width: 12),
      Flexible(
        // Tight: the value sits at the card edge, not mid-card.
        fit: FlexFit.tight,
        child: Text(
          value,
          textAlign: TextAlign.right,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
    ],
  ),
);

/// Account: your home, its rent and any rent on hold.
class RentPanel extends StatelessWidget {
  const RentPanel({
    super.key,
    required this.data,
    required this.busy,
    required this.onPay,
  });
  final StoryState data;
  final bool busy;
  final VoidCallback onPay;

  @override
  Widget build(BuildContext context) {
    final home = data.homeInfo;
    if (home == null) return const SizedBox.shrink();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Home · ${home.name}',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            _row(
              home.rentLabel.split(' · ').first,
              '${_price(home.weeklyRentCents)} / week',
            ),
            if (!data.rentApplies && data.started)
              const Text(
                'No rent this Story. It starts with your next one.',
                style: TextStyle(color: RealityTheme.muted),
              ),
            if (data.rentOwed > 0) ...[
              _row('On hold', _dollars(data.rentOwed)),
              const Text(
                'No rush. No fees, no interest. You keep your home.',
                style: TextStyle(color: _amber),
              ),
              const SizedBox(height: 10),
              FilledButton.tonal(
                key: const ValueKey('payRent'),
                onPressed: busy || data.available == 0 ? null : onPay,
                child: Text(
                  data.available == 0
                      ? 'Pay when Checking has money'
                      : data.available >= data.rentOwed
                      ? 'Pay ${_dollars(data.rentOwed)}'
                      : 'Pay ${_dollars(data.available)} now',
                ),
              ),
            ] else
              const Text(
                'Paid on payday after essentials. Never from Savings.',
                style: TextStyle(color: RealityTheme.muted, fontSize: 12),
              ),
          ],
        ),
      ),
    );
  }
}

/// Account: finished Stories, read-only.
class PastStoriesPanel extends StatelessWidget {
  const PastStoriesPanel({super.key, required this.data, required this.onOpen});
  final StoryState data;
  final void Function(PastStory) onOpen;

  @override
  Widget build(BuildContext context) {
    if (data.history.isEmpty) return const SizedBox.shrink();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Past Stories', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 4),
            for (final p in data.history.reversed)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  backgroundColor: RealityTheme.elevated,
                  child: Text('${p.number}'),
                ),
                title: Text(p.title),
                subtitle: Text(
                  '${_day(p.start)} · ${(p.progress * 100).round()}% · '
                  '${p.targetMet}/${p.scheduled} goals met · '
                  '${Homes.byId(p.home)?.name ?? ''}',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => onOpen(p),
              ),
          ],
        ),
      ),
    );
  }
}

/// The in-app inbox (local, not real email).
class InboxPage extends StatefulWidget {
  const InboxPage({
    super.key,
    required this.data,
    required this.onRead,
    required this.onPay,
  });

  /// Reads the latest state each build (it changes when a message is read).
  final StoryState Function() data;
  final Future<void> Function(String? id) onRead;
  final Future<void> Function() onPay;

  @override
  State<InboxPage> createState() => _InboxPageState();
}

class _InboxPageState extends State<InboxPage> {
  String? open;

  @override
  void initState() {
    super.initState();
    // Opening the inbox marks everything read; the list keeps showing which
    // ones were new for this visit.
    _newIds = {
      for (final m in widget.data().inbox)
        if (!m.read) m.id,
    };
    if (_newIds.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onRead(null);
      });
    }
  }

  late final Set<String> _newIds;

  @override
  Widget build(BuildContext context) {
    final data = widget.data();
    final messages = data.inbox.reversed.toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Inbox')),
      body: SafeArea(
        child: messages.isEmpty
            ? const Center(child: Text('No messages yet.'))
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                itemCount: messages.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, i) {
                  final m = messages[i];
                  final expanded = open == m.id || (open == null && i == 0);
                  final fresh = _newIds.contains(m.id);
                  return Card(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(24),
                      onTap: () => setState(() => open = m.id),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                if (fresh)
                                  Container(
                                    width: 8,
                                    height: 8,
                                    margin: const EdgeInsets.only(right: 8),
                                    decoration: const BoxDecoration(
                                      color: RealityTheme.accent,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                Expanded(
                                  child: Text(
                                    m.from,
                                    style: const TextStyle(
                                      color: RealityTheme.muted,
                                    ),
                                  ),
                                ),
                                Text(
                                  _day(m.day),
                                  style: const TextStyle(
                                    color: RealityTheme.muted,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              m.subject,
                              style: TextStyle(
                                fontWeight: fresh
                                    ? FontWeight.w700
                                    : FontWeight.w600,
                                fontSize: 16,
                              ),
                            ),
                            if (expanded) ...[
                              const SizedBox(height: 8),
                              Text(m.body),
                              if (m.action == 'payRent' &&
                                  data.rentOwed > 0) ...[
                                const SizedBox(height: 12),
                                FilledButton.tonal(
                                  onPressed: data.available == 0
                                      ? null
                                      : () async {
                                          await widget.onPay();
                                          if (mounted) setState(() {});
                                        },
                                  child: Text(
                                    data.available == 0
                                        ? 'Pay later (no money in Checking)'
                                        : 'Pay ${_dollars(data.available >= data.rentOwed ? data.rentOwed : data.available)}',
                                  ),
                                ),
                              ],
                            ],
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }
}
