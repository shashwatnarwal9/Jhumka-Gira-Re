import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jhumka_gira_re/application/friends_controller.dart';
import 'package:jhumka_gira_re/application/lost_mode_controller.dart';
import 'package:jhumka_gira_re/application/providers.dart';
import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/core/result.dart';
import 'package:jhumka_gira_re/domain/algorithms/friends.dart';
import 'package:jhumka_gira_re/domain/entities/social.dart';
import 'package:jhumka_gira_re/presentation/screens/share_screen.dart';
import 'package:jhumka_gira_re/presentation/widgets/error_text.dart';
import 'package:jhumka_gira_re/presentation/widgets/trip_map.dart';

/// F9 (FR-9.1 to FR-9.4): your name and friend code, location sharing,
/// friends on a map, requests, and searches shared with friends.
class FriendsScreen extends ConsumerWidget {
  const FriendsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: const Text('Friends')),
    body: switch (ref.watch(friendsControllerProvider)) {
      AsyncValue(value: final overview?) =>
        overview.profile == null
            ? const _PickName()
            : _Friends(overview: overview),
      AsyncValue(:final error?) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              error is AppError
                  ? error.code.userMessage
                  : "Couldn't load your friends.",
            ),
            TextButton(
              onPressed: () => ref.invalidate(friendsControllerProvider),
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
      _ => const Center(child: CircularProgressIndicator()),
    },
  );
}

/// "Seen 4 min ago", or why there is no position.
String seenText(FriendLocation? location, DateTime now) {
  if (location == null || !isFresh(location, now)) {
    return 'Not sharing their location';
  }
  final minutes = now.difference(location.at).inMinutes;
  if (minutes < 1) return 'Seen just now';
  if (minutes < 60) return 'Seen $minutes min ago';
  return 'Seen ${minutes ~/ 60} h ago';
}

/// Runs a change and shows its error, if any.
Future<void> _run(
  BuildContext context,
  Future<Result<void>> Function() change,
) async {
  if (await change() case Err(:final error) when context.mounted) {
    showError(context, error);
  }
}

/// FR-9.1: the name friends see, picked once.
class _PickName extends ConsumerStatefulWidget {
  const _PickName();

  @override
  ConsumerState<_PickName> createState() => _PickNameState();
}

class _PickNameState extends ConsumerState<_PickName> {
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(24),
    children: [
      const Text(
        'Pick the name your friends will see. You get a friend code to give '
        'them; nobody can find you without it.',
      ),
      const SizedBox(height: 16),
      TextField(
        controller: _name,
        maxLength: 40,
        textCapitalization: TextCapitalization.words,
        decoration: const InputDecoration(labelText: 'Your name'),
        onChanged: (_) => setState(() {}),
      ),
      FilledButton(
        onPressed: _name.text.trim().isEmpty
            ? null
            : () => _run(
                context,
                () => ref
                    .read(friendsControllerProvider.notifier)
                    .setName(_name.text),
              ),
        child: const Text('Continue'),
      ),
    ],
  );
}

class _Friends extends ConsumerWidget {
  const _Friends({required this.overview});

  final SocialOverview overview;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = overview.profile!;
    final controller = ref.read(friendsControllerProvider.notifier);
    final now = ref.read(clockProvider).now();
    final onMap = friendsOnMap(overview.friends, now);
    final friends = [
      for (final f in overview.friends)
        if (f.state == FriendState.friends) f,
    ];
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 4),
      child: Text(text, style: Theme.of(context).textTheme.titleMedium),
    );
    return ListView(
      children: [
        ListTile(
          title: Text(
            profile.code,
            style: Theme.of(
              context,
            ).textTheme.headlineSmall?.copyWith(letterSpacing: 4),
          ),
          subtitle: Text(
            'Your friend code, ${profile.name}. Give it to a friend so they '
            'can add you.',
          ),
          trailing: IconButton(
            tooltip: 'Copy code',
            icon: const Icon(Icons.copy),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: profile.code));
              if (context.mounted) {
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(const SnackBar(content: Text('Code copied')));
              }
            },
          ),
        ),
        SwitchListTile(
          title: const Text('Share my location with friends'),
          subtitle: const Text(
            'Friends see roughly where you are (to about 100 m), sent at '
            'most every 5 minutes while the app is open or a trip records. '
            'Turning it off deletes it.',
          ),
          value: profile.sharing,
          onChanged: (on) => _run(context, () => controller.setSharing(on: on)),
        ),
        if (onMap.isNotEmpty)
          SizedBox(
            height: 220,
            child: ref.watch(lostMapBuilderProvider)(const [], const [], [
              for (final f in onMap)
                (
                  id: f.id,
                  lat: f.location!.lat,
                  lng: f.location!.lng,
                  kind: PinKind.friend,
                ),
            ]),
          ),
        const _AddFriend(),
        for (final f in overview.friends)
          if (f.state == FriendState.incoming)
            ListTile(
              leading: const Icon(Icons.person_add_alt),
              title: Text(f.name),
              subtitle: const Text('Wants to be your friend'),
              trailing: Wrap(
                spacing: 8,
                children: [
                  TextButton(
                    onPressed: () =>
                        _run(context, () => controller.remove(f.id)),
                    child: const Text('Decline'),
                  ),
                  FilledButton(
                    onPressed: () =>
                        _run(context, () => controller.accept(f.id)),
                    child: const Text('Accept'),
                  ),
                ],
              ),
            )
          else if (f.state == FriendState.requested)
            ListTile(
              leading: const Icon(Icons.schedule),
              title: Text(f.name),
              subtitle: const Text('Request sent'),
              trailing: TextButton(
                onPressed: () => _run(context, () => controller.remove(f.id)),
                child: const Text('Cancel'),
              ),
            ),
        heading('Friends'),
        if (friends.isEmpty)
          const ListTile(
            title: Text('No friends yet. Add one with their friend code.'),
          ),
        for (final f in friends)
          ListTile(
            leading: Icon(
              f.location == null
                  ? Icons.person_outline
                  : Icons.person_pin_circle_outlined,
            ),
            title: Text(f.name),
            subtitle: Text(seenText(f.location, now)),
            trailing: PopupMenuButton<void>(
              tooltip: 'More',
              itemBuilder: (_) => [
                PopupMenuItem(
                  onTap: () => _run(context, () => controller.remove(f.id)),
                  child: const Text('Remove friend'),
                ),
              ],
            ),
          ),
        if (overview.shares.isNotEmpty) heading('Searches'),
        for (final s in overview.shares)
          ListTile(
            leading: Icon(s.mine ? Icons.search : Icons.travel_explore),
            title: Text(s.itemName),
            subtitle: Text(
              s.mine
                  ? 'Shared with ${s.withName}'
                  : '${s.withName} asked for your help',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => ShareScreen(shareId: s.id),
              ),
            ),
          ),
        const SizedBox(height: 24),
      ],
    );
  }
}

/// FR-9.2: add a friend by their code.
class _AddFriend extends ConsumerStatefulWidget {
  const _AddFriend();

  @override
  ConsumerState<_AddFriend> createState() => _AddFriendState();
}

class _AddFriendState extends ConsumerState<_AddFriend> {
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final result = await ref
        .read(friendsControllerProvider.notifier)
        .add(_code.text);
    if (!mounted) return;
    switch (result) {
      case Ok():
        _code.clear();
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Request sent')));
      case Err(:final error):
        showError(context, error);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
    child: Row(
      children: [
        Expanded(
          child: TextField(
            controller: _code,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(labelText: "A friend's code"),
            onSubmitted: (_) => _add(),
          ),
        ),
        const SizedBox(width: 12),
        FilledButton(onPressed: _add, child: const Text('Add')),
      ],
    ),
  );
}

/// FR-9.5: Lost Mode's "Ask a friend": accepted friends, nearest to the
/// likeliest place first; picking one shares the search and opens it.
class AskFriendSheet extends ConsumerWidget {
  const AskFriendSheet({required this.args, super.key});

  final LostModeArgs args;

  Future<void> _ask(BuildContext context, WidgetRef ref, Friend friend) async {
    final navigator = Navigator.of(context);
    final result = await ref
        .read(friendsControllerProvider.notifier)
        .askFriend(args, friend.id);
    if (!context.mounted) return;
    switch (result) {
      case Ok(:final value):
        navigator.pop();
        unawaited(
          navigator.push(
            MaterialPageRoute<void>(
              builder: (_) => ShareScreen(shareId: value),
            ),
          ),
        );
      case Err(:final error):
        showError(context, error);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.read(clockProvider).now();
    return switch (ref.watch(friendsToAskProvider(args))) {
      AsyncData(value: final friends) when friends.isEmpty => const ListTile(
        leading: Icon(Icons.group_outlined),
        title: Text('No friends to ask yet'),
        subtitle: Text(
          'Add friends with their code on the Friends screen (Home, top '
          'right).',
        ),
      ),
      AsyncData(value: final friends) => ListView(
        shrinkWrap: true,
        children: [
          const ListTile(
            title: Text('Ask a friend to look'),
            subtitle: Text(
              'They see this part of your path and the places on it, and '
              'can chat with you. Nearest first.',
            ),
          ),
          for (final f in friends)
            ListTile(
              leading: const Icon(Icons.person_outline),
              title: Text(f.name),
              subtitle: Text(seenText(f.location, now)),
              onTap: () => _ask(context, ref, f),
            ),
        ],
      ),
      AsyncError(:final error) => ListTile(
        leading: const Icon(Icons.cloud_off),
        title: Text(
          error is AppError
              ? error.code.userMessage
              : "Couldn't load your friends.",
        ),
      ),
      _ => const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      ),
    };
  }
}
