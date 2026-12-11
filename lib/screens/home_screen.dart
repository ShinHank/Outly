import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../core/format.dart';
import '../models/cloud_models.dart';
import '../models/gala.dart';
import '../models/location.dart';
import '../models/participant.dart';
import '../models/weather_info.dart';
import '../services/api_service.dart';
import '../services/cloud.dart';
import '../services/people.dart';
import '../services/local_store.dart';
import '../services/reminders.dart';
import '../theme/app_theme.dart';
import '../widgets/friend_requests.dart';
import '../widgets/pop.dart';
import '../widgets/shared_section.dart';
import '../widgets/theme_menu.dart';
import 'calendar_page.dart';
import 'gala_detail_page.dart';
import 'gala_editor.dart';
import 'insights_screen.dart';
import 'group_page.dart';
import 'participants_page.dart';
import 'profile_page.dart';

enum _Filter { all, upcoming, past }

enum _Section { mine, shared }

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final store = LocalStore();
  final api = ApiService();
  List<Gala> galas = [];
  List<Participant> people = [];
  int tab = 0;
  bool loading = true;
  _Filter filter = _Filter.all;
  _Section section = _Section.mine;

  // Galas this user belongs to in the cloud (owned or shared with them).
  List<SharedGala> groups = [];
  StreamSubscription<User?>? authSub;
  StreamSubscription<List<SharedGala>>? groupsSub;
  final appliedRev = <String, int>{};

  @override
  void initState() {
    super.initState();
    load();
    authSub = Cloud.instance.authChanges.listen((user) {
      groupsSub?.cancel();
      groupsSub = null;
      if (user == null) {
        if (mounted) setState(() => groups = []);
        return;
      }
      // Make sure this account has a friend code (older accounts do not).
      unawaited(Cloud.instance.ensureFriendCode().catchError((Object e) {
        debugPrint('[Outly] friend code: $e');
        return '';
      }));
      groupsSub = Cloud.instance.myGroups().listen(
        (list) {
          groups = list;
          applyRemoteEdits();
        },
        onError: (Object e) => debugPrint('[Outly] groups stream: $e'),
      );
    });
  }

  @override
  void dispose() {
    authSub?.cancel();
    groupsSub?.cancel();
    super.dispose();
  }

  Future<void> load() async {
    galas = await store.galas();
    people = await store.participants();
    await loadMyName();
    if (mounted) setState(() => loading = false);
    applyRemoteEdits();
  }

  /// When an editor changes a gala you own, copy their changes into your
  /// local copy. Your own plan image and guest list are kept.
  Future<void> applyRemoteEdits() async {
    final me = Cloud.instance.uid;
    if (loading || me == null) {
      if (mounted) setState(() {});
      return;
    }
    var changed = false;
    for (final group in groups) {
      if (group.ownerId != me || group.updatedBy == me) continue;
      if (appliedRev[group.id] == group.updatedAtMs) continue;
      final index = galas.indexWhere((item) => item.id == group.id);
      if (index == -1) continue;
      appliedRev[group.id] = group.updatedAtMs;
      final local = galas[index];
      final merged = Gala.fromJson({
        ...group.data,
        'thumbnail': local.thumbnail,
        'participantIds': local.participantIds,
      });
      galas = [...galas]..[index] = merged;
      await Reminders.schedule(merged);
      changed = true;
    }
    if (changed) await store.saveGalas(galas);
    if (mounted) setState(() {});
  }

  Future<void> openShared(SharedGala shared) async {
    final me = Cloud.instance.uid;
    final canEdit = shared.canEdit(me);
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => GalaDetailPage(
          gala: shared.toGala(),
          people: <Participant>[],
          api: api,
          readOnly: !canEdit,
          shared: true,
          onSave: (updated) async {
            if (!canEdit) return false;
            await Cloud.instance.syncGala(updated);
            return true;
          },
        ),
      ),
    );
  }

  /// Pushes the plan to its group, then makes sure the friends on the guest
  /// list are in the group chat too.
  Future<void> syncToCloud(Gala gala) async {
    await Cloud.instance.syncGala(gala);
    final sent = await Cloud.instance.syncGroupPeople(
      gala,
      await store.participants(),
    );
    if (sent > 0 && mounted) {
      message(
        sent == 1
            ? 'Invite sent to 1 person.'
            : 'Invites sent to $sent people.',
      );
    }
  }

  /// Returns false if the gala couldn't be saved (e.g. date clash).
  Future<bool> saveGala(Gala gala) async {
    if (galas.any((item) => item.id != gala.id && item.overlaps(gala))) {
      message(
        'Another gala is already scheduled on ${dateRangeText(gala.date, gala.endDate)}.',
      );
      return false;
    }
    final index = galas.indexWhere((item) => item.id == gala.id);
    if (index == -1) {
      galas = [...galas, gala];
    } else {
      galas = [...galas]..[index] = gala;
    }
    await store.saveGalas(galas);
    await Reminders.schedule(gala);
    unawaited(syncToCloud(gala));
    if (mounted) setState(() {});
    return true;
  }

  Future<void> edit([Gala? gala]) async {
    final result = await Navigator.push<Gala>(
      context,
      MaterialPageRoute(
        builder: (_) => GalaEditor(gala: gala, people: people, api: api),
      ),
    );
    people = await store.participants();
    if (result != null) await saveGala(result);
    if (mounted) setState(() {});
  }

  Future<void> openDetail(Gala gala) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => GalaDetailPage(
          gala: gala,
          people: people,
          api: api,
          onSave: saveGala,
        ),
      ),
    );
    people = await store.participants();
    if (mounted) setState(() {});
  }

  /// Jumps straight to a gala's group chat (0) or live tracker (1).
  Future<void> openGroup(Gala gala, int tab) => Navigator.push<void>(
    context,
    MaterialPageRoute(
      builder: (_) => GroupPage(
        galaId: gala.id,
        title: gala.name,
        localGala: gala,
        initialTab: tab,
      ),
    ),
  );

  Future<void> deleteGala(Gala gala) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete gala?'),
        content: Text(
          '"${gala.name}" and its expenses will be removed. If it has a '
          'group, the group chat and shared locations are deleted too.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    galas.removeWhere((item) => item.id == gala.id);
    await store.saveGalas(galas);
    await Reminders.cancel(gala.id);
    unawaited(Cloud.instance.stopGroupQuietly(gala.id));
    if (mounted) setState(() {});
  }

  void message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  bool _isUpcoming(Gala gala) =>
      daysUntil(gala.lastDay) >= 0 &&
      gala.status != 'Done';

  @override
  Widget build(BuildContext context) {
    final pop = context.pop;
    if (loading) {
      return Scaffold(
        backgroundColor: pop.bg,
        body: Center(child: CircularProgressIndicator(color: context.accent)),
      );
    }
    final onHome = tab == 0;
    final ink = Theme.of(context).colorScheme.onSurface;
    return Scaffold(
      backgroundColor: onHome ? pop.bg : null,
      appBar: AppBar(
        toolbarHeight: 74,
        titleSpacing: 20,
        backgroundColor: onHome ? pop.bg : null,
        title: Row(
          children: [
            PopBox(
              color: context.accent,
              radius: 15,
              depth: 3,
              border: 2.2,
              child: const SizedBox(
                width: 40,
                height: 40,
                child: Icon(
                  Icons.explore_rounded,
                  color: Colors.white,
                  size: 24,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Text('Outly', style: popDisplay(size: 32, color: ink)),
          ],
        ),
        actions: [
          PopIconButton(
            tooltip: 'Travel insights',
            icon: Icons.auto_graph_rounded,
            color: PopColors.sky,
            onTap: () => Navigator.push<void>(
              context,
              MaterialPageRoute(builder: (_) => const InsightsScreen()),
            ),
          ),
          const SizedBox(width: 12),
          PopIconButton(
            tooltip: 'Theme',
            icon: Icons.palette_rounded,
            color: PopColors.blush,
            onTap: () => showThemeSheet(context),
          ),
          const SizedBox(width: 20),
        ],
      ),
      body: IndexedStack(
        index: tab,
        children: [
          dashboard(),
          GalaCalendarPage(
            items: calendarItems(),
            onOpen: (item) => item.shared == null
                ? openDetail(item.gala)
                : openShared(item.shared!),
          ),
          ParticipantsPage(people: people, store: store, onChanged: load),
          const ProfilePage(),
        ],
      ),
      floatingActionButton: tab <= 1
          ? PopButton(
              label: 'New gala',
              icon: Icons.add_rounded,
              onPressed: () => edit(),
            )
          : null,
      bottomNavigationBar: PopNavBar(
        selectedIndex: tab,
        onSelected: (index) => setState(() => tab = index),
        items: const [
          PopNavItem(
            icon: Icon(Icons.event_outlined),
            selectedIcon: Icon(Icons.event_rounded),
            label: 'Galas',
          ),
          PopNavItem(
            icon: Icon(Icons.calendar_month_outlined),
            selectedIcon: Icon(Icons.calendar_month_rounded),
            label: 'Calendar',
          ),
          PopNavItem(
            icon: FriendRequestBadge(child: Icon(Icons.people_outline)),
            selectedIcon: FriendRequestBadge(child: Icon(Icons.people_rounded)),
            label: 'People',
          ),
          PopNavItem(
            icon: Icon(Icons.account_circle_outlined),
            selectedIcon: Icon(Icons.account_circle_rounded),
            label: 'Profile',
          ),
        ],
      ),
    );
  }

  /// Every gala the calendar should show: your own plus the ones other people
  /// shared with you.
  List<CalendarItem> calendarItems() {
    final me = Cloud.instance.uid;
    return [
      for (final gala in galas) CalendarItem(gala),
      for (final group in groups)
        if (me != null && group.ownerId != me)
          CalendarItem(group.toGala(), shared: group),
    ];
  }

  Widget dashboard() {
    final items = [...galas]..sort((a, b) => a.date.compareTo(b.date));
    final upcoming = items.where(_isUpcoming).toList();
    final me = Cloud.instance.uid;
    final sharedGroups = [
      for (final g in groups)
        if (me != null && g.ownerId != me) g,
    ]..sort((a, b) => a.toGala().date.compareTo(b.toGala().date));
    bool matches(Gala g) => switch (filter) {
      _Filter.all => true,
      _Filter.upcoming => _isUpcoming(g),
      _Filter.past => !_isUpcoming(g),
    };
    final shown = switch (filter) {
      _Filter.all => items,
      _Filter.upcoming => upcoming,
      _Filter.past =>
        items.where((g) => !_isUpcoming(g)).toList().reversed.toList(),
    };
    final sharedShown = [
      for (final g in sharedGroups)
        if (matches(g.toGala())) g,
    ];
    final totalGuests = galas.fold<int>(
      0,
      (total, gala) => total + gala.participantIds.length + 1,
    );
    return RefreshIndicator(
      onRefresh: load,
      color: context.accent,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 120),
        children: [
          hero(upcoming.isEmpty ? null : upcoming.first),
          const SizedBox(height: 18),
          Row(
            children: [
              stat(
                Icons.event_available_rounded,
                '${galas.length}',
                'Galas',
                PopColors.sun,
                -0.018,
              ),
              const SizedBox(width: 14),
              stat(
                Icons.people_alt_rounded,
                '$totalGuests',
                'Participants',
                PopColors.blush,
                0.018,
              ),
            ],
          ),
          const SharedSection(),
          const SizedBox(height: 22),
          sectionTabs(sharedGroups.length),
          const SizedBox(height: 14),
          filterChips(),
          const SizedBox(height: 16),
          if (section == _Section.mine) ...[
            if (shown.isEmpty)
              emptyState(galas.isEmpty)
            else
              for (final gala in shown) galaCard(gala),
          ] else ...[
            if (sharedShown.isEmpty)
              sharedEmptyState(me == null, sharedGroups.isEmpty)
            else
              for (final g in sharedShown) galaCard(g.toGala(), shared: g),
          ],
        ],
      ),
    );
  }

  /// "Your galas" / "Shared with you" switcher, drawn as a chunky toggle.
  Widget sectionTabs(int sharedCount) {
    final pop = context.pop;
    Widget tabButton(_Section value, String label, {int count = 0}) {
      final selected = section == value;
      return Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => section = value),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(vertical: 11),
            decoration: BoxDecoration(
              color: selected ? context.accent : Colors.transparent,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: selected ? PopColors.ink : Colors.transparent,
                width: 2.2,
              ),
              boxShadow: selected
                  ? const [
                      BoxShadow(color: PopColors.ink, offset: Offset(0, 3)),
                    ]
                  : null,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: popDisplay(
                      size: 16,
                      color: selected ? Colors.white : context.muted,
                    ),
                  ),
                ),
                if (count > 0) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: PopColors.sun,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: PopColors.ink, width: 1.6),
                    ),
                    child: Text(
                      '$count',
                      style: popDisplay(size: 12, color: PopColors.ink),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: pop.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: pop.line, width: 2.5),
      ),
      child: Row(
        children: [
          tabButton(_Section.mine, 'Your galas'),
          const SizedBox(width: 4),
          tabButton(_Section.shared, 'Shared with you', count: sharedCount),
        ],
      ),
    );
  }

  /// All / Upcoming / Past as sticker chips. They scroll sideways if the
  /// screen is narrow, so labels never wrap.
  Widget filterChips() {
    final pop = context.pop;
    const labels = {
      _Filter.all: 'All',
      _Filter.upcoming: 'Upcoming',
      _Filter.past: 'Past',
    };
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final entry in labels.entries) ...[
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => filter = entry.key),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: filter == entry.key ? PopColors.sun : pop.surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: filter == entry.key ? PopColors.ink : pop.line,
                    width: 2.2,
                  ),
                  boxShadow: filter == entry.key
                      ? const [
                          BoxShadow(color: PopColors.ink, offset: Offset(0, 3)),
                        ]
                      : null,
                ),
                child: Text(
                  entry.value,
                  style: popDisplay(
                    size: 15,
                    color: filter == entry.key
                        ? PopColors.ink
                        : Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
          ],
        ],
      ),
    );
  }

  Widget emptyCard({
    required String title,
    required String body,
    Color? color,
  }) => PopBox(
    color: color,
    radius: 28,
    padding: const EdgeInsets.fromLTRB(24, 22, 24, 26),
    child: SizedBox(
      width: double.infinity,
      child: Column(
        children: [
          const OutyMascot(size: 92),
          const SizedBox(height: 10),
          Text(
            title,
            textAlign: TextAlign.center,
            style: popDisplay(size: 22, height: 1.1),
          ),
          const SizedBox(height: 6),
          Text(
            body,
            textAlign: TextAlign.center,
            style: popBody(
              size: 14.5,
              height: 1.35,
              weight: FontWeight.w600,
              color: context.muted,
            ),
          ),
        ],
      ),
    ),
  );

  Widget sharedEmptyState(bool signedOut, bool noneAtAll) => emptyCard(
    title: signedOut
        ? 'Sign in to see shared galas'
        : (noneAtAll ? 'Nothing shared with you yet' : 'Nothing here yet'),
    body: signedOut
        ? 'Open the Profile tab to sign in. Galas friends invite you to show up here.'
        : (noneAtAll
              ? 'When a friend invites you to their gala and you accept, it shows up here.'
              : 'Try another filter.'),
  );

  Widget emptyState(bool noGalasAtAll) => emptyCard(
    title: noGalasAtAll ? 'Your next gala starts here' : 'Nothing here yet',
    body: noGalasAtAll
        ? 'Add a date, location, plan and people. We will suggest local shops and eateries nearby.'
        : 'Try another filter.',
  );

  Widget heroLine(IconData icon, String text) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 19, color: PopColors.sun),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            text,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: popBody(size: 14.5, color: Colors.white),
          ),
        ),
      ],
    ),
  );

  Widget hero(Gala? next) {
    final places = next?.places ?? const [];
    final guests = next?.participantIds.length ?? 0;
    return PopBox(
      color: context.accent,
      foreground: Colors.white,
      radius: 32,
      depth: 6,
      border: 3,
      child: Stack(
        children: [
          // Background doodles.
          Positioned(
            right: -38,
            top: -38,
            child: Container(
              width: 150,
              height: 150,
              decoration: BoxDecoration(
                color: Colors.white.withAlpha(30),
                shape: BoxShape.circle,
              ),
            ),
          ),
          Positioned(
            left: -30,
            bottom: -50,
            child: Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                color: Colors.black.withAlpha(24),
                shape: BoxShape.circle,
              ),
            ),
          ),
          Positioned(
            right: 70,
            top: 16,
            child: Transform.rotate(
              angle: 0.4,
              child: const Icon(
                Icons.star_rounded,
                color: PopColors.sun,
                size: 22,
              ),
            ),
          ),
          Positioned(
            right: 22,
            top: 54,
            child: Transform.rotate(
              angle: -0.3,
              child: Icon(
                Icons.star_rounded,
                color: Colors.white.withAlpha(200),
                size: 14,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(22),
            child: SizedBox(
              width: double.infinity,
              child: next == null ? heroEmpty() : heroNext(next, places, guests),
            ),
          ),
        ],
      ),
    );
  }

  Widget heroEmpty() => Stack(
    children: [
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const PopSticker('MAKE TIME FOR FUN', icon: Icons.bolt_rounded),
          const SizedBox(height: 14),
          Text(
            'Plan something\nmemorable.',
            style: popDisplay(size: 36, color: Colors.white, height: 1.0),
          ),
          const SizedBox(height: 10),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 190),
            child: Text(
              'Your next great outing starts with one tap.',
              style: popBody(
                size: 15,
                color: Colors.white.withAlpha(235),
                height: 1.25,
              ),
            ),
          ),
          const SizedBox(height: 20),
          PopButton(
            label: 'Create a gala',
            icon: Icons.add_rounded,
            onPressed: () => edit(),
          ),
        ],
      ),
      const Positioned(right: -6, bottom: 2, child: OutyMascot(size: 104)),
    ],
  );

  /// Big "14 days" sticker on the up-next card.
  Widget heroCountdown(Gala next) {
    final until = daysUntil(next.date);
    final (big, small) = until > 0
        ? ('$until', until == 1 ? 'day to go' : 'days to go')
        : (until == 0 ? ('Today', 'is the day') : ('Now', 'happening'));
    return Transform.rotate(
      angle: 0.06,
      child: PopBox(
        color: PopColors.sun,
        radius: 20,
        depth: 4,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 64),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(big, style: popDisplay(size: 34, height: 1)),
              const SizedBox(height: 2),
              Text(small, style: popBody(size: 11.5, weight: FontWeight.w900)),
            ],
          ),
        ),
      ),
    );
  }

  Widget heroNext(Gala next, List<GalaLocation> places, int guests) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const PopSticker('UP NEXT', icon: Icons.schedule_rounded),
        const SizedBox(height: 14),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                next.name,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: popDisplay(size: 30, color: Colors.white, height: 1.05),
              ),
            ),
            const SizedBox(width: 12),
            heroCountdown(next),
          ],
        ),
        const SizedBox(height: 14),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
          decoration: BoxDecoration(
            color: Colors.black.withAlpha(46),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              heroLine(
                Icons.calendar_month_rounded,
                shortDateRange(next.date, next.endDate),
              ),
              if (places.isNotEmpty)
                heroLine(
                  Icons.location_on_rounded,
                  places.length == 1
                      ? shortName(places.first.name)
                      : '${shortName(places.first.name)} +${places.length - 1} more',
                ),
              heroLine(
                Icons.people_alt_rounded,
                guests == 0 ? 'Just you so far' : '${guests + 1} participants',
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: PopButton(
                label: 'View plan',
                icon: Icons.arrow_forward_rounded,
                expand: true,
                onPressed: () => openDetail(next),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: PopButton(
                label: 'Chat & tracker',
                icon: Icons.forum_rounded,
                color: Colors.white,
                expand: true,
                onPressed: () => openGroup(next, 0),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget stat(
    IconData icon,
    String value,
    String label,
    Color color,
    double tilt,
  ) => Expanded(
    child: Transform.rotate(
      angle: tilt,
      child: PopBox(
        color: color,
        radius: 24,
        padding: const EdgeInsets.all(14),
        child: SizedBox(
          width: double.infinity,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(color: PopColors.ink, width: 2),
                ),
                child: Icon(icon, size: 21),
              ),
              const SizedBox(height: 10),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(value, style: popDisplay(size: 38, height: 1)),
              ),
              Text(label, style: popBody(size: 14, weight: FontWeight.w800)),
            ],
          ),
        ),
      ),
    ),
  );

  Widget thumbnail(Gala gala) {
    final bytes = gala.thumbnailBytes;
    return Transform.rotate(
      angle: -0.04,
      child: Container(
        width: 80,
        height: 106,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Colors.white.withAlpha(190),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: PopColors.ink, width: 2.4),
        ),
        child: bytes == null
            ? const Center(
                child: Icon(Icons.celebration_rounded, size: 34),
              )
            : Image.memory(
                bytes,
                cacheWidth: 240,
                fit: BoxFit.cover,
                alignment: Alignment.topCenter,
                gaplessPlayback: true,
              ),
      ),
    );
  }

  /// Same colour for the same gala every time it is drawn.
  Color toneFor(String id) {
    var sum = 0;
    for (final unit in id.codeUnits) {
      sum += unit;
    }
    return PopColors.cardTones[sum % PopColors.cardTones.length];
  }

  Widget cardInfo(IconData icon, String text) => Padding(
    padding: const EdgeInsets.only(top: 7),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: popBody(size: 13.5, height: 1.2),
          ),
        ),
      ],
    ),
  );

  Widget statusSticker(String status) => PopSticker(
    status,
    dot: switch (status) {
      'Upcoming' => const Color(0xFF3DDC84),
      'Done' => const Color(0xFF9E9E9E),
      _ => const Color(0xFFFF9F1C),
    },
  );

  /// One gala card. Pass [shared] for a gala someone else shared with you: it
  /// looks the same, opens the shared view and has no edit/delete menu.
  Widget galaCard(Gala gala, {SharedGala? shared}) {
    final places = gala.places;
    final me = Cloud.instance.uid;
    return RepaintBoundary(
      child: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: PopBox(
          color: toneFor(gala.id),
          radius: 28,
          onTap: () => shared == null ? openDetail(gala) : openShared(shared),
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              thumbnail(gala),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        statusSticker(gala.status),
                        const Spacer(),
                        if (shared == null)
                          SizedBox(
                            width: 32,
                            height: 28,
                            child: PopupMenuButton<String>(
                              padding: EdgeInsets.zero,
                              icon: const Icon(
                                Icons.more_horiz_rounded,
                                color: PopColors.ink,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                              onSelected: (value) async {
                                if (value == 'edit') {
                                  await edit(gala);
                                } else if (value == 'delete') {
                                  await deleteGala(gala);
                                }
                              },
                              itemBuilder: (_) => const [
                                PopupMenuItem(value: 'edit', child: Text('Edit')),
                                PopupMenuItem(
                                  value: 'delete',
                                  child: Text('Delete gala'),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      gala.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: popDisplay(size: 22, height: 1.08),
                    ),
                    cardInfo(
                      Icons.calendar_month_rounded,
                      '${dateRangeText(gala.date, gala.endDate)} · ${whenLabel(gala.date, gala.endDate)}',
                    ),
                    cardInfo(
                      Icons.location_on_rounded,
                      places.isEmpty
                          ? 'Location not set'
                          : places
                                .map((item) => shortName(item.name))
                                .join(' · '),
                    ),
                    if (gala.weather.isNotEmpty)
                      cardInfo(weatherIconFor(gala.weatherCode), gala.weather),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        if (shared == null)
                          PopSticker(
                            '${gala.participantIds.length + 1} participant${gala.participantIds.length == 0 ? '' : 's'}',
                            icon: Icons.people_alt_rounded,
                          )
                        else ...[
                          PopSticker(
                            '${shared.members.length} member${shared.members.length == 1 ? '' : 's'}',
                            icon: Icons.people_alt_rounded,
                          ),
                          if ((roleLabels[shared.roleOf(me)] ?? '').isNotEmpty)
                            PopSticker(roleLabels[shared.roleOf(me)]!),
                          if ((rsvpLabels[shared.rsvpOf(me)] ?? '').isNotEmpty)
                            PopSticker(rsvpLabels[shared.rsvpOf(me)]!),
                        ],
                        if (gala.tags.isNotEmpty) PopSticker(gala.tags.first),
                      ],
                    ),
                    const SizedBox(height: 12),
                    PopButton(
                      label: 'Chat & tracker',
                      icon: Icons.forum_rounded,
                      color: Colors.white,
                      dense: true,
                      expand: true,
                      onPressed: () => openGroup(gala, 0),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
