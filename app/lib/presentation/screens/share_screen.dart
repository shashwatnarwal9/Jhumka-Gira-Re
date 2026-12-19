import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:jhumka_gira_re/application/friends_controller.dart';
import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/core/result.dart';
import 'package:jhumka_gira_re/domain/entities/path_point.dart';
import 'package:jhumka_gira_re/domain/entities/social.dart';
import 'package:jhumka_gira_re/presentation/screens/lost_mode_screen.dart';
import 'package:jhumka_gira_re/presentation/widgets/error_text.dart';
import 'package:jhumka_gira_re/presentation/widgets/trip_map.dart';

/// FR-9.5, FR-9.6: a search shared between two friends: the lost window's
/// path, its places with Call, and a chat refreshed every 5 s.
class ShareScreen extends ConsumerStatefulWidget {
  const ShareScreen({required this.shareId, super.key});

  final String shareId;

  @override
  ConsumerState<ShareScreen> createState() => _ShareScreenState();
}

class _ShareScreenState extends ConsumerState<ShareScreen> {
  final _text = TextEditingController();
  var _sending = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  /// FR-9.6: the text stays in the box until it is sent.
  Future<void> _send() async {
    if (_text.text.trim().isEmpty) return;
    setState(() => _sending = true);
    final result = await ref
        .read(shareControllerProvider(widget.shareId).notifier)
        .send(_text.text);
    if (!mounted) return;
    setState(() => _sending = false);
    switch (result) {
      case Ok():
        _text.clear();
      case Err(:final error):
        showError(context, error);
    }
  }

  Future<void> _end() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('End this search?'),
        content: const Text(
          'It closes for both of you and the chat is deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep it'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('End search'),
          ),
        ],
      ),
    );
    if (!(sure ?? false) || !mounted) return;
    final result = await ref
        .read(shareControllerProvider(widget.shareId).notifier)
        .end();
    if (!mounted) return;
    switch (result) {
      case Ok():
        Navigator.of(context).pop();
      case Err(:final error):
        showError(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final share = ref.watch(shareControllerProvider(widget.shareId));
    final ended = share.error;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          switch (share.value) {
            final s? when ended == null => 'Looking for ${s.snapshot.itemName}',
            _ => 'Shared search',
          },
        ),
        actions: [
          if (share.hasValue && ended == null)
            IconButton(
              tooltip: 'End search',
              icon: const Icon(Icons.stop_circle_outlined),
              onPressed: _end,
            ),
        ],
      ),
      body: switch (share) {
        AsyncValue(:final error?) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              switch (error) {
                AppError(code: ErrorCode.forbidden) => 'This search has ended.',
                AppError(:final code) => code.userMessage,
                _ => "Couldn't open this search.",
              },
              textAlign: TextAlign.center,
            ),
          ),
        ),
        AsyncValue(value: final s?) => _body(s),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }

  Widget _body(LostShare s) {
    final snapshot = s.snapshot;
    final places = snapshot.places;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 200,
          child: ref.watch(lostMapBuilderProvider)(
            const [],
            [
              for (final p in snapshot.path)
                PathPoint(
                  lat: p.lat,
                  lng: p.lng,
                  t: snapshot.windowStart,
                  accuracy: 0,
                ),
            ],
            [
              for (final c in places)
                (
                  id: c.place.placeId,
                  lat: c.place.lat,
                  lng: c.place.lng,
                  kind: PinKind.place,
                ),
            ],
          ),
        ),
        // Newest message at the bottom; the places are above the chat.
        Expanded(
          child: ListView(
            reverse: true,
            children: [
              for (final m in s.messages.reversed) _Bubble(message: m),
              if (s.messages.isEmpty)
                const ListTile(
                  title: Text('No messages yet. Say where you will look.'),
                ),
              ListTile(
                dense: true,
                title: Text(
                  'Chat with ${s.otherName}',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              for (final c in places.reversed)
                PlaceTile(
                  candidate: c,
                  showEstimate: c.estimate > 0,
                  whose: s.mine ? 'your' : "${s.ownerName}'s",
                ),
              if (places.isEmpty)
                const ListTile(
                  title: Text('No places were found near this path.'),
                ),
              ListTile(
                title: Text(
                  s.mine
                      ? 'You asked ${s.friendName} to look'
                      : '${s.ownerName} asked for your help',
                ),
                subtitle: Text(
                  'Lost between ${_hm(snapshot.windowStart)} and '
                  '${_hm(snapshot.windowEnd)}',
                ),
              ),
            ],
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _text,
                    maxLength: 500,
                    minLines: 1,
                    maxLines: 4,
                    decoration: InputDecoration(
                      hintText: 'Message ${s.otherName}',
                      counterText: '',
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Send',
                  icon: const Icon(Icons.send),
                  onPressed: _sending ? null : _send,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.message});

  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Align(
      alignment: message.mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        constraints: const BoxConstraints(maxWidth: 300),
        decoration: BoxDecoration(
          color: message.mine
              ? colors.primaryContainer
              : colors.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${message.name} · ${_hm(message.at)}',
              style: Theme.of(context).textTheme.labelSmall,
            ),
            Text(message.text),
          ],
        ),
      ),
    );
  }
}

String _hm(DateTime utc) => DateFormat('h:mm a').format(utc.toLocal());
