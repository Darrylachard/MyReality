import '../Avatar/avatar_widget.dart';
import 'daily_progress.dart';
import 'homes.dart';
import 'shop_catalog.dart';
import 'story_state.dart';

/// Derived only after a repository commit. Never persisted or replayed on load.
class LifeFeedback {
  final AvatarReaction reaction;
  final String caption;
  const LifeFeedback(this.reaction, this.caption);

  static LifeFeedback? between(
    StoryState before,
    StoryState after,
    String day,
  ) {
    if (after.home != before.home && before.home != null) {
      return LifeFeedback(
        AvatarReaction.purchase,
        (Homes.byId(after.home)?.rung ?? 0) >
                (Homes.byId(before.home)?.rung ?? 0)
            ? 'Welcome home. You earned this place.'
            : 'Back at ${Homes.byId(after.home)?.name}.',
      );
    }
    if (after.owned.length > before.owned.length) {
      return const LifeFeedback(
        AvatarReaction.purchase,
        'Earned through your effort. Now part of your space.',
      );
    }
    final newFood = after.ledger
        .skip(before.ledger.length)
        .where((e) => e.category == 'food');
    if (newFood.isNotEmpty) {
      final item = ShopCatalog.foodById(newFood.last.id.split(':')[1]);
      return LifeFeedback(AvatarReaction.purchase, switch (item?.arrival) {
        FoodArrival.delivery => 'Dinner’s here. You earned it.',
        FoodArrival.away => 'Back home after a good night out.',
        _ => 'A small treat, paid by your effort.',
      });
    }
    if (after.subscriptions.length > before.subscriptions.length) {
      final item = ShopCatalog.subscriptionById(after.subscriptions.last.id);
      return LifeFeedback(
        AvatarReaction.purchase,
        '${item?.brand ?? 'Subscription'} is on. Enjoy it.',
      );
    }
    if (after.stubs.length > before.stubs.length) {
      return const LifeFeedback(
        AvatarReaction.payday,
        'Payday has arrived. Your statement is in Account.',
      );
    }
    // First effort after a break: a warm moment, never a guilt screen.
    if (!before.welcomeBack(day) && after.welcomeBack(day)) {
      return const LifeFeedback(
        AvatarReaction.targetMet,
        'Welcome back. Good to see you.',
      );
    }
    final date = DateTime.parse(day);
    if (after.streakState(date).shieldEarnedOn.length >
        before.streakState(date).shieldEarnedOn.length) {
      return const LifeFeedback(
        AvatarReaction.targetMet,
        'Streak shield earned. One missed day is covered.',
      );
    }
    final previous = before.progressFor(before.entry(day)).state;
    final current = after.progressFor(after.entry(day)).state;
    if (current.index <= previous.index) return null;
    return switch (current) {
      DailyState.showedUp => const LifeFeedback(
        AvatarReaction.showedUp,
        'You showed up. That counts.',
      ),
      DailyState.solidProgress => const LifeFeedback(
        AvatarReaction.solidProgress,
        'Solid progress. Your effort is adding up.',
      ),
      DailyState.targetMet => const LifeFeedback(
        AvatarReaction.targetMet,
        'Target met. Take a moment to enjoy it.',
      ),
      _ => null,
    };
  }
}
