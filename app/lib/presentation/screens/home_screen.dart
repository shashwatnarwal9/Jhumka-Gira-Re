import 'dart:async';

import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:jhumka_gira_re/application/friends_controller.dart';
import 'package:jhumka_gira_re/application/session_controller.dart';
import 'package:jhumka_gira_re/application/settings_controller.dart';
import 'package:jhumka_gira_re/application/trip_controller.dart';
import 'package:jhumka_gira_re/core/result.dart';
import 'package:jhumka_gira_re/domain/entities/check.dart';
import 'package:jhumka_gira_re/domain/entities/trip.dart';
import 'package:jhumka_gira_re/presentation/screens/fitcheck_screen.dart';
import 'package:jhumka_gira_re/presentation/screens/friends_screen.dart';
import 'package:jhumka_gira_re/presentation/screens/settings_screen.dart';
import 'package:jhumka_gira_re/presentation/screens/trip_screen.dart';
import 'package:jhumka_gira_re/presentation/theme.dart';
import 'package:jhumka_gira_re/presentation/widgets/item_thumbnail.dart';
import 'package:jhumka_gira_re/presentation/widgets/motion.dart';
import 'package:jhumka_gira_re/presentation/widgets/trip_items_sheet.dart';

enum _Filter { all, active, past }

/// Shown once signed in (Stitch "1. Home"): opening it refreshes friends and,
/// while sharing is on, sends a position (FR-9.3).
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  var _profile = false;
  _Filter _filter = _Filter.all;
  var _query = '';
  var _sway = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => unawaited(ref.read(presenceControllerProvider).refresh()),
    );
  }

  Future<void> _refresh() async {
    setState(() => _sway++);
    await ref.read(presenceControllerProvider).refresh();
  }

  @override
  Widget build(BuildContext context) {
    final trips = ref.watch(tripControllerProvider);
    final active = trips.value?.active;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: RefreshIndicator(
          onRefresh: _refresh,
          // ponytail: builds every past trip (a Column, not a lazy list); a
          // sliver list if histories grow into the hundreds.
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Header(
                  sway: _sway,
                  onQuery: (q) => setState(() => _query = q.trim()),
                ),
                if (_profile)
                  _Profile(onSignOut: () => _signOut(context))
                else
                  ...trips.when(
                    loading: () => const [
                      Padding(
                        padding: EdgeInsets.all(32),
                        child: Center(child: CircularProgressIndicator()),
                      ),
                    ],
                    error: (e, _) => [
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text('Could not load trips: $e'),
                      ),
                    ],
                    data: _content,
                  ),
                const SizedBox(height: 96),
              ],
            ),
          ),
        ),
        floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
        floatingActionButton: trips.hasValue
            ? _SpringFab(
                tooltip: active == null ? 'New trip' : 'Open trip',
                icon: active == null ? Icons.add : Icons.navigation_outlined,
                onPressed: () =>
                    active == null ? _startTrip(context) : _openTrip(context),
              )
            : null,
        bottomNavigationBar: _NavBar(
          profile: _profile,
          onTab: (profile) => setState(() => _profile = profile),
        ),
      ),
    );
  }

  List<Widget> _content(TripState state) {
    final latest =
        state.active ?? state.history.sortedBy((t) => t.startedAt).lastOrNull;
    Widget pad(Widget w) =>
        Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: w);
    return [
      pad(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Wrap(
            spacing: 8,
            children: [
              for (final (f, label) in [
                (_Filter.all, 'All'),
                (_Filter.active, 'Active'),
                (_Filter.past, 'Past'),
              ])
                ChoiceChip(
                  label: Text(label),
                  selected: _filter == f,
                  onSelected: (_) => setState(() => _filter = f),
                ),
              ChoiceChip(
                label: const Text('Friends'),
                selected: false,
                onSelected: (_) => _push(const FriendsScreen()),
              ),
            ],
          ),
        ),
      ),
      if (_filter != _Filter.past) ...[
        pad(
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: PopIn(
                    child: state.active == null
                        ? _HeroCard(
                            title: 'Start trip',
                            subtitle: 'Take your fitcheck',
                            color: AppColors.primary,
                            onColor: Colors.white,
                            onTap: () => _startTrip(context),
                          )
                        : _HeroCard(
                            title: 'Active Trip',
                            subtitle:
                                'Started ${_time(state.active!.startedAt)}',
                            color: AppColors.primary,
                            onColor: Colors.white,
                            onTap: () => _openTrip(context),
                          ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: PopIn(
                    delay: const Duration(milliseconds: 80),
                    child: _HeroCard(
                      title: 'Lost Mode',
                      subtitle: 'Retrace missing items',
                      color: AppColors.coral,
                      onColor: AppColors.onCoral,
                      onTap: () => latest == null
                          ? ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Lost Mode works on a trip. Start one first.',
                                ),
                              ),
                            )
                          : _openItems(latest),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (latest != null)
          pad(_Latest(trip: latest, onOpen: () => _openItems(latest))),
      ],
      if (_filter != _Filter.active && state.history.isNotEmpty) ...[
        pad(
          Padding(
            padding: const EdgeInsets.only(top: 24, bottom: 4),
            child: Row(
              children: [
                Text(
                  'Past trips',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const Spacer(),
                Text(
                  state.history.length == 1
                      ? '1 trip'
                      : '${state.history.length} trips',
                  style: monoSm.copyWith(color: AppColors.inkMuted),
                ),
              ],
            ),
          ),
        ),
        for (final trip in state.history)
          pad(_PastTripTile(trip: trip, query: _query)),
      ],
    ];
  }

  Future<void> _push(Widget screen) => Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => screen));

  /// FR-2.1: a trip starts with its fitcheck (F4).
  Future<void> _startTrip(BuildContext context) =>
      _push(const FitcheckScreen());

  Future<void> _openTrip(BuildContext context) => _push(const TripScreen());

  /// UC-06: a trip's items, where "I lost this" opens Lost Mode.
  Future<void> _openItems(Trip trip) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (_) => TripItemsSheet(tripId: trip.id, deletable: trip.canDelete),
  );

  Future<void> _signOut(BuildContext context) async {
    final session = ref.read(sessionControllerProvider);
    var result = await session.signOut();
    if (result is Err<void> && context.mounted) {
      final discard = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Unsynced changes'),
          content: const Text(
            'Some trip data has not reached the server yet. Signing out now '
            'deletes it from this phone.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Stay signed in'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Sign out anyway'),
            ),
          ],
        ),
      );
      if (discard ?? false) {
        result = await session.signOut(discardUnsynced: true);
      }
    }
  }
}

/// Rose header: the stacked wordmark with its swaying rings, the Friends
/// button with the request count, and the search field.
class _Header extends ConsumerWidget {
  const _Header({required this.sway, required this.onQuery});

  final int sway;
  final ValueChanged<String> onQuery;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final requests =
        ref.watch(friendsControllerProvider).value?.incomingCount ?? 0;
    final top = MediaQuery.paddingOf(context).top;
    return Container(
      padding: EdgeInsets.fromLTRB(16, top + 16, 16, 16),
      decoration: const BoxDecoration(
        color: AppColors.primary,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                padding: const EdgeInsets.all(4),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
                child: Sway(
                  trigger: sway,
                  child: Image.asset(
                    'assets/images/jhumka.png',
                    excludeFromSemantics: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _Wordmark(sway: sway),
              const Spacer(),
              Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                child: IconButton(
                  tooltip: 'Friends',
                  color: AppColors.primary,
                  icon: Badge(
                    isLabelVisible: requests > 0,
                    label: Text('$requests'),
                    child: const Icon(Icons.notifications_none_rounded),
                  ),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const FriendsScreen(),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            onChanged: onQuery,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Search trips or items',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: IconButton(
                tooltip: 'Departure check settings',
                icon: const Icon(Icons.tune),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const SettingsScreen(),
                  ),
                ),
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide.none,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide.none,
              ),
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
            ),
          ),
        ],
      ),
    );
  }
}

/// "Jhumk(a) / Gira (R)e": the ringed letters hang and sway like jhumkas.
class _Wordmark extends StatelessWidget {
  const _Wordmark({required this.sway});

  final int sway;

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(
      fontFamily: 'PlusJakartaSans',
      fontWeight: FontWeight.w800,
      fontSize: 18,
      height: 1.1,
      color: Colors.white,
    );
    Widget ring(String letter) => Sway(
      trigger: sway,
      child: Container(
        width: 20,
        height: 20,
        margin: const EdgeInsets.symmetric(horizontal: 1),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 2),
        ),
        child: Text(letter, style: style.copyWith(fontSize: 11)),
      ),
    );
    return Semantics(
      label: 'Jhumka Gira Re',
      header: true,
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('Jhumk', style: style),
              ring('a'),
            ],
          ),
          Row(
            children: [
              const Text('Gira ', style: style),
              ring('R'),
              const Text('e', style: style),
            ],
          ),
        ],
      ),
    );
  }
}

/// A hero action card with a round Open button that presses in with a
/// spring and sends out a ripple ring.
class _HeroCard extends StatefulWidget {
  const _HeroCard({
    required this.title,
    required this.subtitle,
    required this.color,
    required this.onColor,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final Color color;
  final Color onColor;
  final VoidCallback onTap;

  @override
  State<_HeroCard> createState() => _HeroCardState();
}

class _HeroCardState extends State<_HeroCard> {
  var _down = false;
  var _taps = 0;

  @override
  Widget build(BuildContext context) => AnimatedSlide(
    offset: Offset(0, _down ? -0.015 : 0),
    duration: Motion.stateChange,
    child: Material(
      color: widget.color,
      elevation: _down ? 4 : 1,
      shadowColor: widget.color.withAlpha(120),
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTapDown: (_) => setState(() => _down = true),
        onTapCancel: () => setState(() => _down = false),
        onTap: () {
          setState(() {
            _down = false;
            _taps++;
          });
          widget.onTap();
        },
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              Text(
                widget.title,
                textAlign: TextAlign.center,
                style: headingStyle.copyWith(
                  fontSize: 20,
                  color: widget.onColor,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                widget.subtitle,
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.labelSmall?.copyWith(color: widget.onColor),
              ),
              const SizedBox(height: 12),
              RadarPulse(
                key: ValueKey(_taps),
                active: _taps > 0,
                cycles: 1,
                color: Colors.white,
                child: AnimatedScale(
                  scale: _down ? 0.88 : 1,
                  duration: _down
                      ? Motion.stateChange
                      : const Duration(milliseconds: 500),
                  curve: _down ? Curves.easeOut : Curves.elasticOut,
                  child: Container(
                    width: 56,
                    height: 56,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(color: Color(0x22000000), blurRadius: 6),
                      ],
                    ),
                    child: Text(
                      'Open',
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: widget.color == AppColors.coral
                            ? AppColors.onCoral
                            : AppColors.primary,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// "Show the latest": the first three items of the current or latest trip.
class _Latest extends ConsumerWidget {
  const _Latest({required this.trip, required this.onOpen});

  final Trip trip;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(tripItemsProvider(trip.id)).value ?? const [];
    if (items.isEmpty) return const SizedBox.shrink();
    final shown = [
      ...items.where((i) => i.isTracked),
      ...items.whereNot((i) => i.isTracked),
    ].take(3);
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(
        children: [
          Row(
            children: [
              Text(
                'Show the latest',
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(color: AppColors.primary),
              ),
              const Spacer(),
              TextButton(onPressed: onOpen, child: const Text('View all')),
            ],
          ),
          Row(
            children: [
              for (final (i, item) in shown.indexed) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: PopIn(
                    delay: Duration(milliseconds: 60 * i),
                    child: Card(
                      margin: EdgeInsets.zero,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: const BorderSide(color: AppColors.border),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: onOpen,
                        child: Padding(
                          padding: const EdgeInsets.all(6),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              LayoutBuilder(
                                builder: (context, c) => ItemThumbnail(
                                  item: item,
                                  size: c.maxWidth,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                item.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.labelSmall,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
              for (var i = shown.length; i < 3; i++) ...[
                const SizedBox(width: 8),
                const Expanded(child: SizedBox()),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// FR-2.4: "18 Dec, 3:30 PM · 42 min · 1.2 km · 2 stays". Hidden when the
/// search matches neither its title, its date nor one of its items.
class _PastTripTile extends ConsumerWidget {
  const _PastTripTile({required this.trip, required this.query});

  final Trip trip;
  final String query;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final minutes = trip.endedAt?.difference(trip.startedAt).inMinutes ?? 0;
    final checks = ref.watch(tripChecksProvider(trip.id)).value;
    final stays = checks?.where((c) => c.type == CheckType.departure).length;
    final title =
        trip.title ?? DateFormat.yMMMd().format(trip.startedAt.toLocal());
    final subtitle = [
      _time(trip.startedAt),
      '$minutes min',
      distanceLabel(trip.distanceM),
      if (stays != null) stays == 1 ? '1 stay' : '$stays stays',
    ].join(' · ');
    if (query.isNotEmpty) {
      final q = query.toLowerCase();
      final items = ref.watch(tripItemsProvider(trip.id)).value ?? const [];
      final hit =
          title.toLowerCase().contains(q) ||
          subtitle.toLowerCase().contains(q) ||
          items.any((i) => i.name.toLowerCase().contains(q));
      if (!hit) return const SizedBox.shrink();
    }
    return Card(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        onTap: () => showModalBottomSheet<void>(
          context: context,
          showDragHandle: true,
          builder: (_) =>
              TripItemsSheet(tripId: trip.id, deletable: trip.canDelete),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.containerLow,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.history, color: AppColors.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: monoSm.copyWith(color: AppColors.inkMuted),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: AppColors.inkMuted),
            ],
          ),
        ),
      ),
    );
  }
}

/// Profile tab (Stitch "Profile & Settings"): departure checks, friends and
/// sign out.
class _Profile extends ConsumerWidget {
  const _Profile({required this.onSignOut});

  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsControllerProvider).value;
    final requests =
        ref.watch(friendsControllerProvider).value?.incomingCount ?? 0;
    void push(Widget screen) => unawaited(
      Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => screen)),
    );
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Profile', style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: const Icon(Icons.timer_outlined),
              title: const Text('Departure checks'),
              subtitle: settings == null
                  ? null
                  : Text(
                      'After ${settings.dwellMinutes} min · '
                      '${settings.leaveDistanceM} m away',
                      style: monoSm,
                    ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => push(const SettingsScreen()),
            ),
          ),
          Card(
            child: ListTile(
              leading: Badge(
                isLabelVisible: requests > 0,
                label: Text('$requests'),
                child: const Icon(Icons.people_outline),
              ),
              title: const Text('Friends'),
              subtitle: const Text('Friend code, location sharing, searches'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => push(const FriendsScreen()),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.logout, color: AppColors.error),
              title: const Text(
                'Sign out',
                style: TextStyle(color: AppColors.error),
              ),
              onTap: onSignOut,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'To delete a trip and its path, open it under Past trips.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: AppColors.inkMuted,
            ),
          ),
        ],
      ),
    );
  }
}

/// Bottom bar: Home and Profile around the docked trip button; a dot slides
/// under the active tab and its icon lifts.
class _NavBar extends StatelessWidget {
  const _NavBar({required this.profile, required this.onTab});

  final bool profile;
  final ValueChanged<bool> onTab;

  @override
  Widget build(BuildContext context) => BottomAppBar(
    shape: const CircularNotchedRectangle(),
    notchMargin: 8,
    height: 64,
    padding: EdgeInsets.zero,
    child: LayoutBuilder(
      builder: (context, c) {
        final slot = (c.maxWidth - 96) / 2;
        return Stack(
          children: [
            Row(
              children: [
                _tab(Icons.home_rounded, 'Home', !profile, () => onTab(false)),
                const SizedBox(width: 96),
                _tab(
                  Icons.person_rounded,
                  'Profile',
                  profile,
                  () => onTab(true),
                ),
              ],
            ),
            AnimatedPositioned(
              duration: Motion.surfaceEnter,
              curve: Motion.enter,
              bottom: 6,
              left: (profile ? slot + 96 : 0) + slot / 2 - 3,
              child: Container(
                width: 6,
                height: 6,
                decoration: const BoxDecoration(
                  color: AppColors.primary,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ],
        );
      },
    ),
  );

  Widget _tab(IconData icon, String label, bool on, VoidCallback onTap) {
    final color = on ? AppColors.primary : AppColors.inkMuted;
    return Expanded(
      child: InkResponse(
        onTap: onTap,
        child: Semantics(
          selected: on,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedSlide(
                offset: Offset(0, on ? -0.12 : 0),
                duration: Motion.stateChange,
                child: Icon(icon, color: color),
              ),
              Text(
                label,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                  color: color,
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }
}

/// The docked trip button; it springs back when released.
class _SpringFab extends StatefulWidget {
  const _SpringFab({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  State<_SpringFab> createState() => _SpringFabState();
}

class _SpringFabState extends State<_SpringFab> {
  var _down = false;

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => setState(() => _down = true),
    onPointerUp: (_) => setState(() => _down = false),
    onPointerCancel: (_) => setState(() => _down = false),
    child: AnimatedScale(
      scale: _down ? 0.9 : 1,
      duration: _down ? Motion.stateChange : const Duration(milliseconds: 500),
      curve: _down ? Curves.easeOut : Curves.elasticOut,
      child: FloatingActionButton(
        tooltip: widget.tooltip,
        onPressed: widget.onPressed,
        child: Icon(widget.icon, size: 30),
      ),
    ),
  );
}

String distanceLabel(double metres) => metres < 1000
    ? '${metres.round()} m'
    : '${(metres / 1000).toStringAsFixed(1)} km';

String _time(DateTime utc) => DateFormat('d MMM, h:mm a').format(utc.toLocal());
