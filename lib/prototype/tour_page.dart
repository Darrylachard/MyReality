import 'package:material_ui/material_ui.dart';

import '../Avatar/avatar_model.dart';
import '../design/reality_theme.dart';
import '../home3d/home_room.dart';
import 'homes.dart';
import 'pace.dart';
import 'story_state.dart';

/// Homes → Tour: the next home in 3D, with your character and things,
/// before you can move in.
class TourPage extends StatelessWidget {
  const TourPage({
    super.key,
    required this.data,
    required this.now,
    required this.home,
  });

  final StoryState data;
  final DateTime now;
  final HomeInfo home;

  @override
  Widget build(BuildContext context) {
    final ready = data.canMove(now, home.id);
    final pace = Pace.of(data, now);
    return Scaffold(
      appBar: AppBar(title: Text(home.name)),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  ready
                      ? 'It’s ready when you are.'
                      : 'Not yet. Here’s what you’re working toward.',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                HomeRoom(
                  key: ValueKey('tour:${home.id}'),
                  homeId: home.id,
                  avatar: AvatarModel.fromMap(data.avatar),
                  customized: data.avatar != null,
                  owned: data.owned.toSet(),
                  activeSubscriptions: {
                    for (final s in data.subscriptions)
                      if (!s.paused) s.id,
                  },
                  freshFood: const {},
                  dream: data.dream,
                  onEdit: null,
                  caption: home.blurb,
                ),
                if (pace != null && !ready) ...[
                  const SizedBox(height: 12),
                  Text(
                    pace.text,
                    style: const TextStyle(color: RealityTheme.muted),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
