import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../core/conflicts.dart';
import '../core/constants.dart';
import '../core/format.dart';
import '../models/cloud_models.dart';
import '../models/expense.dart';
import '../models/gala.dart';
import '../models/location.dart';
import '../models/participant.dart';
import '../models/weather_info.dart';
import '../services/api_service.dart';
import '../services/cloud.dart';
import '../services/people.dart';
import '../services/local_store.dart';
import '../services/reminders.dart';
import '../services/sfx.dart';
import '../theme/app_theme.dart';
import '../theme/theme_controller.dart';
import '../widgets/friend_requests.dart';
import '../widgets/leave_gala.dart';
import '../widgets/auth_form.dart';
import '../widgets/duo_date_picker.dart';
import '../widgets/duo.dart';
import '../widgets/duo_scope.dart';
import '../widgets/mascot.dart';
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

enum _Sort { date, recent }

/// A gala on the dashboard: one of the user's own, or a shared one.
class _Entry {
  const _Entry(this.gala, [this.shared]);
  final Gala gala;
  final SharedGala? shared;
}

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
  _Sort sort = _Sort.date;
  DateTimeRange? dateRange;
  bool filtersOpen = false;

  List<SharedGala> groups = [];
  StreamSubscription<User?>? authSub;
  StreamSubscription<List<SharedGala>>? groupsSub;
  final appliedRev = <String, int>{};

  @override
  void initState() {
    super.initState();
    unawaited(Sfx.instance.init());
    load();
    authSub = Cloud.instance.authChanges.listen((user) {
      groupsSub?.cancel();
      groupsSub = null;
      unawaited(
        store.participants().then((list) {
          if (mounted) setState(() => people = list);
        }),
      );
      if (user == null) {
        if (mounted) setState(() => groups = []);
        return;
      }
      unawaited(
        Cloud.instance.ensureFriendCode().catchError((Object e) {
          debugPrint('[Outly] friend code: $e');
          return '';
        }),
      );
      groupsSub = Cloud.instance.myGroups().listen((list) {
        groups = list;
        applyRemoteEdits();
      }, onError: (Object e) => debugPrint('[Outly] groups stream: $e'));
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

  Future<void> applyRemoteEdits() async {
    final me = Cloud.instance.uid;
    if (loading || me == null) {
      if (mounted) setState(() {});
      return;
    }
    var changed = false;
    for (final group in groups) {
      if (group.ownerId != me || (group.updatedBy == me && !group.viaVote)) {
        continue;
      }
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

  Future<bool> saveGala(Gala gala) async {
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
    if (result != null) {
      final saved = await saveGala(result);
      if (saved && mounted) {
        if (gala == null) {
          Sfx.instance.play(Sound.success);
          if (themeController.value.showMascot) {
            unawaited(
              showMascotCelebration(
                context,
                title: 'Gala saved!',
                subtitle: 'Your crew can see it now',
              ),
            );
          } else {
            showDuoConfetti(context);
          }
        } else {
          Sfx.instance.play(Sound.select);
        }
      }
    }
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
    Sfx.instance.play(Sound.remove);
    galas.removeWhere((item) => item.id == gala.id);
    await store.saveGalas(galas);
    await Reminders.cancel(gala.id);
    unawaited(Cloud.instance.stopGroupQuietly(gala.id));
    if (mounted) setState(() {});
  }

  void message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  bool _isUpcoming(Gala gala) =>
      daysUntil(gala.lastDay) >= 0 && gala.status != 'Done';

  /// Shared galas the user joined (not their own), minus ones they passed on.
  List<SharedGala> joinedGroups() {
    final me = Cloud.instance.uid;
    if (me == null) return const [];
    return [
      for (final g in groups)
        if (g.ownerId != me && g.rsvpOf(me) != 'pass') g,
    ];
  }

  List<ScheduleEntry> scheduleEntries() => [
    for (final gala in galas) ScheduleEntry(gala),
    for (final g in joinedGroups()) ScheduleEntry(g.toGala(), shared: true),
  ];

  String _scheduleKey = '';

  /// Shares the current schedule with the editor and the invitation cards so
  /// they can warn about double-booked days. Runs after the frame, because
  /// listeners may live on other routes.
  void publishSchedule() {
    final entries = scheduleEntries();
    final key = [
      for (final e in entries)
        '${e.gala.id}:${e.gala.startDay.millisecondsSinceEpoch}:'
            '${e.gala.lastDay.millisecondsSinceEpoch}:${e.gala.name}',
    ].join('|');
    if (key == _scheduleKey) return;
    _scheduleKey = key;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      scheduleBook.value = entries;
    });
  }

  /// Every upcoming gala, own and shared, soonest first.
  List<_Entry> upcomingAll() => [
    for (final gala in galas)
      if (_isUpcoming(gala)) _Entry(gala),
    for (final g in joinedGroups())
      if (_isUpcoming(g.toGala())) _Entry(g.toGala(), g),
  ]..sort((a, b) => a.gala.date.compareTo(b.gala.date));

  void openEntry(_Entry entry) => entry.shared == null
      ? openDetail(entry.gala)
      : openShared(entry.shared!);

  bool inDateRange(Gala gala) {
    final range = dateRange;
    if (range == null) return true;
    final first = DateUtils.dateOnly(range.start);
    final last = DateUtils.dateOnly(range.end);
    return !gala.lastDay.isBefore(first) && !last.isBefore(gala.startDay);
  }

  Future<void> pickDateFilter() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final picked = await showDuoDateRange(
      context,
      initial: dateRange ?? DateTimeRange(start: today, end: today),
      first: DateTime(2000),
      last: today.add(const Duration(days: 3650)),
    );
    if (picked != null && mounted) setState(() => dateRange = picked);
  }

  @override
  Widget build(BuildContext context) {
    final duo = context.duo;
    if (loading) return const OutlySplash();
    publishSchedule();
    final accent = context.accent;
    return Scaffold(
      backgroundColor: duo.bg,
      appBar: AppBar(
        toolbarHeight: 64,
        titleSpacing: 20,
        backgroundColor: duo.bg,
        surfaceTintColor: Colors.transparent,
        title: Row(
          children: [
            DuoSurface(
              color: accent,
              borderColor: accent,
              lipColor: duoShade(accent, 0.14),
              radius: 12,
              depth: 3,
              child: ClipRRect(
 borderRadius: BorderRadius.circular(10),
 child: Image.asset('assets/logo.png', width: 36, height: 36),
),
            ),
            const SizedBox(width: 10),
            Text(
              'Outly',
              style: duoText(
                size: 30,
                weight: FontWeight.w900,
                color: context.brandColor,
                letterSpacing: -0.5,
              ),
            ),
          ],
        ),
        actions: [
          DuoIconButton(
            tooltip: 'Travel insights',
            icon: Icons.auto_graph_rounded,
            color: Duo.blue,
            onTap: () => Navigator.push<void>(
              context,
              MaterialPageRoute(builder: (_) => const InsightsScreen()),
            ),
          ),
          ValueListenableBuilder<bool>(
            valueListenable: Sfx.instance.enabled,
            builder: (context, on, _) => DuoIconButton(
              tooltip: on ? 'Sound on' : 'Sound off',
              icon: on ? Icons.volume_up_rounded : Icons.volume_off_rounded,
              color: on ? Duo.orange : duo.muted,
              onTap: () => Sfx.instance.setEnabled(!on),
            ),
          ),
          DuoIconButton(
            tooltip: 'Theme',
            icon: Icons.palette_rounded,
            color: Duo.purple,
            onTap: () => showThemeSheet(context),
          ),
          const SizedBox(width: 6),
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
          ProfilePage(
            galaCount: galas.length,
            upcomingCount: galas.where(_isUpcoming).length,
            peopleCount: people.length,
          ),
        ],
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
            alignment: Alignment.bottomCenter,
            child: tab <= 1
                ? Container(
                    color: duo.bg,
                    padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
                    child: DuoButton(
                      label: 'New gala',
                      icon: Icons.add_rounded,
                      expand: true,
                      onPressed: () => edit(),
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
          DuoNavBar(
            selectedIndex: tab,
            onSelected: (index) => setState(() => tab = index),
            items: [
              DuoNavItem(
                icon: Icons.event_rounded,
                selectedIcon: Icons.event_rounded,
                label: 'Galas',
                color: context.brandColor,
              ),
              const DuoNavItem(
                icon: Icons.calendar_month_rounded,
                selectedIcon: Icons.calendar_month_rounded,
                label: 'Calendar',
                color: Duo.orange,
              ),
              DuoNavItem(
                icon: Icons.people_rounded,
                selectedIcon: Icons.people_rounded,
                label: 'People',
                color: Duo.blue,
                wrap: (icon) => FriendRequestBadge(child: icon),
              ),
              DuoNavItem(
                icon: Icons.account_circle_rounded,
                selectedIcon: Icons.account_circle_rounded,
                label: 'Profile',
                color: Duo.purple,
                customIcon: (selected) => Container(
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: selected ? Duo.purple : Colors.transparent,
                      width: 2,
                    ),
                  ),
                  child: const MeAvatar(radius: 12),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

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
    final me = Cloud.instance.uid;
    final upcoming = upcomingAll();
    final next = upcoming.isEmpty ? null : upcoming.first;
    final sharedGroups = [
      for (final g in groups)
        if (me != null && g.ownerId != me) g,
    ];
    bool matches(Gala g) =>
        inDateRange(g) &&
        switch (filter) {
          _Filter.all => true,
          _Filter.upcoming => _isUpcoming(g),
          _Filter.past => !_isUpcoming(g),
        };
    List<_Entry> arrange(List<_Entry> list, int Function(_Entry) addedAt) {
      final kept = list.where((e) => matches(e.gala)).toList();
      if (sort == _Sort.recent) {
        return kept..sort((a, b) => addedAt(b).compareTo(addedAt(a)));
      }
      kept.sort((a, b) => a.gala.date.compareTo(b.gala.date));
      final live = kept.where((e) => _isUpcoming(e.gala));
      final done = kept.where((e) => !_isUpcoming(e.gala)).toList().reversed;
      return [...live, ...done];
    }

    final shown = arrange(
      [for (final g in galas) _Entry(g)],
      (e) => e.gala.createdAtMs,
    );
    final sharedShown = arrange(
      [for (final g in sharedGroups) _Entry(g.toGala(), g)],
      (e) => e.shared!.joinedAtOf(me),
    );
    final book = scheduleEntries();
    return RefreshIndicator(
      onRefresh: () {
        Sfx.instance.play(Sound.pop);
        return load();
      },
      color: context.accent,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          DuoEntrance(child: hero(next)),
          const SizedBox(height: 18),
          DuoEntrance(
            delay: const Duration(milliseconds: 90),
            child: statsCard(next),
          ),
          const SharedSection(),
          const SizedBox(height: 22),
          DuoEntrance(
            delay: const Duration(milliseconds: 160),
            child: sectionTabs(sharedGroups.length),
          ),
          const SizedBox(height: 14),
          DuoEntrance(
            delay: const Duration(milliseconds: 220),
            child: filterChips(),
          ),
          const SizedBox(height: 16),
          if (section == _Section.mine) ...[
            if (shown.isEmpty)
              emptyState(galas.isEmpty)
            else
              for (var i = 0; i < shown.length; i++)
                galaCard(shown[i].gala, i, book: book),
          ] else ...[
            if (sharedShown.isEmpty)
              sharedEmptyState(me == null, sharedGroups.isEmpty)
            else
              for (var i = 0; i < sharedShown.length; i++)
                galaCard(
                  sharedShown[i].gala,
                  i,
                  shared: sharedShown[i].shared,
                  book: book,
                ),
          ],
        ],
      ),
    );
  }

  Widget statsCard(_Entry? entry) {
    final duo = context.duo;
    final next = entry?.gala;
    if (entry == null || next == null) {
      return DuoCard(
        onTap: () => edit(),
        child: Row(
          children: [
            DuoIconBadge(
              icon: Icons.add_rounded,
              color: context.accent,
              size: 44,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Nothing planned yet',
                    style: duoText(
                      size: 17,
                      weight: FontWeight.w900,
                      color: duo.text,
                    ),
                  ),
                  Text(
                    'Tap to plan your next gala',
                    style: duoText(
                      size: 13.5,
                      weight: FontWeight.w600,
                      color: duo.muted,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: duo.muted),
          ],
        ),
      );
    }
    final parts = next.weather
        .split('·')
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .toList();
    final hasWeather = parts.isNotEmpty;
    final temperature = parts.length > 1 ? parts[1] : parts.firstOrNull ?? '';
    final condition = parts.isNotEmpty ? parts.first : '';
    final rain = parts.length > 2 ? parts[2] : null;
    final myId = mySplitId(entry);
    final mine = myId == null
        ? <Expense>[]
        : [
            for (final e in next.expenses)
              if (e.splitWith.contains(myId)) e,
          ];
    final spent = mine.fold<double>(
      0,
      (sum, e) => sum + e.amount / e.splitWith.length,
    );
    return DuoCard(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
      onTap: () => openEntry(entry),
      child: Row(
        children: [
          Expanded(
            child: quickCell(
              hasWeather
                  ? weatherIconRounded(next.weatherCode)
                  : Icons.wb_sunny_rounded,
              hasWeather ? temperature : 'No forecast',
              hasWeather ? condition : 'Weather',
              Duo.blue,
              extra: hasWeather ? rain : null,
            ),
          ),
          Container(width: 2, height: 44, color: duo.border),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => showMySpent(entry, mine, spent),
              child: quickCell(
                Icons.account_balance_wallet_rounded,
                spent > 0 ? money(spent) : 'No expenses',
                spent > 0 ? 'Spent so far' : 'Expenses',
                Duo.green,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// The id this user has in the gala's expenses: the host id on their own
  /// galas (or ones they own). Members of someone else's shared gala have no
  /// matching id, so their split can't be told apart.
  String? mySplitId(_Entry entry) {
    final shared = entry.shared;
    if (shared == null || shared.ownerId == Cloud.instance.uid) return hostId;
    return null;
  }

  String payerName(String id, _Entry entry) {
    if (id == hostId) {
      final shared = entry.shared;
      if (shared == null || shared.ownerId == Cloud.instance.uid) return myName;
      return shared.member(shared.ownerId)?.name ?? 'Host';
    }
    for (final p in people) {
      if (p.id == id) return p.name.isEmpty ? 'Unnamed' : p.name;
    }
    return 'Someone';
  }

  Future<void> showMySpent(_Entry entry, List<Expense> mine, double total) {
    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) {
        final duo = sheetContext.duo;
        return DuoScope(
          child: SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(sheetContext).size.height * 0.75,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
                    child: Text(
                      'Your expenses',
                      style: duoText(
                        size: 21,
                        weight: FontWeight.w900,
                        color: duo.text,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
                    child: Text(
                      entry.gala.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: duoText(
                        size: 14,
                        weight: FontWeight.w700,
                        color: duo.muted,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: DuoSurface(
                      color: Duo.green,
                      borderColor: Duo.green,
                      lipColor: Duo.greenDeep,
                      radius: 18,
                      depth: 4,
                      padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'YOUR SPLIT SO FAR',
                                  style: duoText(
                                    size: 12,
                                    weight: FontWeight.w900,
                                    color: Colors.white.withValues(alpha: 0.85),
                                    letterSpacing: 1.4,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  money(total),
                                  style: duoText(
                                    size: 30,
                                    weight: FontWeight.w900,
                                    color: Colors.white,
                                    height: 1.05,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(
                            Icons.receipt_long_rounded,
                            color: Colors.white,
                            size: 28,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (mine.isEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
                      child: Text(
                        'Nothing split with you on this trip yet.',
                        textAlign: TextAlign.center,
                        style: duoText(
                          size: 14.5,
                          weight: FontWeight.w700,
                          color: duo.muted,
                        ),
                      ),
                    )
                  else
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                        itemCount: mine.length,
                        separatorBuilder: (_, __) => Divider(
                          height: 1,
                          thickness: 2,
                          color: duo.border,
                        ),
                        itemBuilder: (_, i) {
                          final e = mine[i];
                          final share = e.amount / e.splitWith.length;
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Row(
                              children: [
                                const DuoIconBadge(
                                  icon: Icons.shopping_bag_rounded,
                                  color: Duo.green,
                                  size: 40,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        e.title.isEmpty ? 'Expense' : e.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: duoText(
                                          size: 16,
                                          weight: FontWeight.w800,
                                          color: duo.text,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${payerName(e.paidBy, entry)} paid ${money(e.amount)} · ÷ ${e.splitWith.length}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: duoText(
                                          size: 12.5,
                                          weight: FontWeight.w600,
                                          color: duo.muted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  money(share),
                                  style: duoText(
                                    size: 16,
                                    weight: FontWeight.w900,
                                    color: duo.text,
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget quickCell(
    IconData icon,
    String value,
    String label,
    Color color, {
    String? extra,
  }) {
    final duo = context.duo;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          SizedBox(
            width: 40,
            height: 40,
            child: DuoIconBadge(icon: icon, color: color, size: 40),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    value,
                    maxLines: 1,
                    style: duoText(
                      size: 20,
                      weight: FontWeight.w900,
                      color: duo.text,
                      height: 1.1,
                    ),
                  ),
                ),
                Text(
                  label.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: duoText(
                    size: 10.5,
                    weight: FontWeight.w900,
                    color: duo.muted,
                    letterSpacing: 0.8,
                  ),
                ),
                if (extra != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.water_drop_rounded, size: 12, color: color),
                        const SizedBox(width: 3),
                        Flexible(
                          child: Text(
                            extra,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: duoText(
                              size: 12,
                              weight: FontWeight.w800,
                              color: color,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget sectionTabs(int sharedCount) => Row(
    children: [
      Expanded(
        child: DuoChoice(
          label: 'Your galas',
          selected: section == _Section.mine,
          onTap: () => setState(() => section = _Section.mine),
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: DuoChoice(
          label: 'Shared',
          count: sharedCount,
          selected: section == _Section.shared,
          onTap: () => setState(() => section = _Section.shared),
        ),
      ),
    ],
  );

  Widget filterChips() {
    const labels = {
      _Filter.all: 'All',
      _Filter.upcoming: 'Upcoming',
      _Filter.past: 'Past',
    };
    final duo = context.duo;
    final range = dateRange;
    final recentLabel = section == _Section.mine
        ? 'Recently created'
        : 'Recently invited';
    final active =
        (filter != _Filter.all ? 1 : 0) +
        (range != null ? 1 : 0) +
        (sort != _Sort.date ? 1 : 0);
    final accent = context.brandColor;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => filtersOpen = !filtersOpen),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Icon(Icons.tune_rounded, size: 20, color: duo.muted),
                const SizedBox(width: 8),
                Text(
                  'Filters & sort',
                  style: duoText(
                    size: 14.5,
                    weight: FontWeight.w800,
                    color: duo.muted,
                  ),
                ),
                if (active > 0) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: accent,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '$active',
                      style: duoText(
                        size: 12,
                        weight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
                const Spacer(),
                AnimatedRotation(
                  turns: filtersOpen ? 0.5 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: Icon(
                    Icons.keyboard_arrow_down_rounded,
                    color: duo.muted,
                  ),
                ),
              ],
            ),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          alignment: Alignment.topCenter,
          child: filtersOpen ? filterRows(labels, range, recentLabel) : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }

  Widget filterRows(
    Map<_Filter, String> labels,
    DateTimeRange? range,
    String recentLabel,
  ) {
    final duo = context.duo;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final entry in labels.entries) ...[
                DuoChoice(
                  label: entry.value,
                  dense: true,
                  selected: filter == entry.key,
                  onTap: () => setState(() => filter = entry.key),
                ),
                const SizedBox(width: 10),
              ],
              DuoChoice(
                label: range == null
                    ? 'Any date'
                    : shortDateRange(range.start, range.end),
                dense: true,
                selected: range != null,
                onTap: pickDateFilter,
              ),
              if (range != null) ...[
                const SizedBox(width: 6),
                DuoIconButton(
                  tooltip: 'Clear date filter',
                  icon: Icons.close_rounded,
                  color: duo.muted,
                  onTap: () => setState(() => dateRange = null),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              Icon(Icons.sort_rounded, size: 20, color: duo.muted),
              const SizedBox(width: 8),
              DuoChoice(
                label: 'By date',
                dense: true,
                selected: sort == _Sort.date,
                onTap: () => setState(() => sort = _Sort.date),
              ),
              const SizedBox(width: 10),
              DuoChoice(
                label: recentLabel,
                dense: true,
                selected: sort == _Sort.recent,
                onTap: () => setState(() => sort = _Sort.recent),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget emptyCard({
    required IconData icon,
    required String title,
    required String body,
    String? mascotSays,
  }) {
    final duo = context.duo;
    final badge = DuoBob(
      child: DuoIconBadge(icon: icon, color: context.brandColor, size: 96),
    );
    return DuoEntrance(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 12),
        child: Column(
          children: [
            mascotSays == null
                ? badge
                : MascotEmptyState(says: mascotSays, fallback: badge),
            const SizedBox(height: 18),
            Text(
              title,
              textAlign: TextAlign.center,
              style: duoText(
                size: 22,
                weight: FontWeight.w900,
                color: duo.text,
                height: 1.15,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              body,
              textAlign: TextAlign.center,
              style: duoText(
                size: 15,
                weight: FontWeight.w700,
                color: duo.muted,
                height: 1.35,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget sharedEmptyState(bool signedOut, bool noneAtAll) => emptyCard(
    icon: signedOut
        ? Icons.login_rounded
        : (noneAtAll
              ? Icons.mail_outline_rounded
              : Icons.filter_list_off_rounded),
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
    icon: noGalasAtAll ? Icons.explore_rounded : Icons.filter_list_off_rounded,
    title: noGalasAtAll ? 'Your next gala starts here' : 'Nothing here yet',
    body: noGalasAtAll
        ? 'Add a date, location, plan and people. We will suggest local shops and eateries nearby.'
        : (dateRange != null
              ? 'Nothing on those dates. Try another range.'
              : 'Try another filter.'),
    mascotSays: noGalasAtAll ? 'Where to?' : null,
  );

  Widget hero(_Entry? next) {
    final accent = context.accent;
    return DuoSurface(
      color: accent,
      borderColor: accent,
      lipColor: duoShade(accent, 0.14),
      radius: 24,
      depth: 6,
      child: Stack(
        children: [
          Positioned(
            right: -34,
            top: -34,
            child: Container(
              width: 130,
              height: 130,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
            ),
          ),
          Positioned(
            left: -26,
            bottom: -46,
            child: Container(
              width: 110,
              height: 110,
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.07),
                shape: BoxShape.circle,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: SizedBox(
              width: double.infinity,
              child: next == null ? heroEmpty() : heroNext(next.gala, next.shared),
            ),
          ),
        ],
      ),
    );
  }

  Widget heroLabel(String text) => Text(
    text,
    style: duoText(
      size: 12.5,
      weight: FontWeight.w900,
      color: Colors.white.withValues(alpha: 0.85),
      letterSpacing: 1.4,
    ),
  );

  Widget heroEmpty() => Stack(
    children: [
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          heroLabel('MAKE TIME FOR FUN'),
          const SizedBox(height: 14),
          Text(
            'Plan something\nmemorable.',
            style: duoText(
              size: 26,
              weight: FontWeight.w900,
              color: Colors.white,
              height: 1.08,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Your next great outing starts with one tap.',
            style: duoText(
              size: 15,
              weight: FontWeight.w700,
              color: Colors.white.withValues(alpha: 0.92),
              height: 1.25,
            ),
          ),
          const SizedBox(height: 18),
          DuoButton(
            label: 'Create a gala',
            icon: Icons.add_rounded,
            kind: DuoButtonKind.onColor,
            onPressed: () => edit(),
          ),
        ],
      ),
      Positioned(
        right: 0,
        top: -6,
        child: DuoBob(
          child: Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.22),
              shape: BoxShape.circle,
            ),
            child: ClipRRect(
 borderRadius: BorderRadius.circular(26),
 child: Image.asset('assets/logo.png', width: 52, height: 52),
),
          ),
        ),
      ),
    ],
  );

  Widget heroCountdown(Gala next) {
    final until = daysUntil(next.date);
    final accent = context.accent;
    final bigStyle = duoText(
      size: until > 0 ? 30 : 22,
      weight: FontWeight.w900,
      color: accent,
      height: 1,
    );
    final Widget big = until > 0
        ? DuoCountUp(value: until, style: bigStyle)
        : Text(until == 0 ? 'Today' : 'Now', style: bigStyle);
    final small = until > 0
        ? (until == 1 ? 'day to go' : 'days to go')
        : (until == 0 ? 'is the day' : 'happening');
    return DuoSurface(
      color: Colors.white,
      borderColor: Colors.white,
      lipColor: const Color(0xFFD4D4D4),
      radius: 16,
      depth: 4,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 62),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            big,
            const SizedBox(height: 3),
            Text(
              small,
              style: duoText(
                size: 11.5,
                weight: FontWeight.w800,
                color: const Color(0xFF777777),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget heroLine(IconData icon, String text) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 19, color: Colors.white.withValues(alpha: 0.9)),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            text,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: duoText(
              size: 14.5,
              weight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
        ),
      ],
    ),
  );

  Widget heroNext(Gala next, [SharedGala? shared]) {
    final places = next.places;
    final count = shared == null
        ? next.participantIds.length + 1
        : shared.members.length;
    final host = shared == null
        ? ''
        : shared.member(shared.ownerId)?.name ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        heroLabel(shared == null ? 'UP NEXT' : 'UP NEXT · SHARED'),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                next.name,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: duoText(
                  size: 26,
                  weight: FontWeight.w900,
                  color: Colors.white,
                  height: 1.1,
                ),
              ),
            ),
            const SizedBox(width: 12),
            heroCountdown(next),
          ],
        ),
        const SizedBox(height: 6),
        heroLine(
          Icons.calendar_month_rounded,
          shortDateRange(next.date, next.endDate),
        ),
        if (places.isNotEmpty)
          heroLine(
            Icons.location_on_rounded,
            shortName(places[next.primaryIndex].name),
          ),
        if (count > 1)
          heroLine(Icons.people_alt_rounded, '$count participants'),
        if (shared != null && host.isNotEmpty)
          heroLine(Icons.person_rounded, 'Hosted by $host'),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: DuoButton(
                label: 'View plan',
                kind: DuoButtonKind.onColor,
                expand: true,
                onPressed: () => shared == null
                    ? openDetail(next)
                    : openShared(shared),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: DuoButton(
                label: 'Chat',
                icon: Icons.forum_rounded,
                kind: DuoButtonKind.ghost,
                expand: true,
                onPressed: () => openGroup(next, 0),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget thumbnail(Gala gala) {
    final bytes = gala.thumbnailBytes;
    return Container(
      width: 78,
      height: 104,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: toneFor(gala.id),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.duo.border, width: 2),
      ),
      child: bytes == null
          ? const Center(
              child: Icon(
                Icons.celebration_rounded,
                size: 36,
                color: Colors.white,
              ),
            )
          : Image.memory(
              bytes,
              cacheWidth: 240,
              fit: BoxFit.cover,
              alignment: Alignment.topCenter,
              gaplessPlayback: true,
            ),
    );
  }

  Color toneFor(String id) {
    var sum = 0;
    for (final unit in id.codeUnits) {
      sum += unit;
    }
    return Duo.tones[sum % Duo.tones.length];
  }

  Widget cardInfo(IconData icon, String text) {
    final duo = context.duo;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 17, color: duo.muted),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: duoText(
                size: 13.5,
                weight: FontWeight.w700,
                color: duo.text,
                height: 1.2,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget statusTag(String status) => DuoTag(
    status,
    color: switch (status) {
      'Upcoming' => Duo.greenDeep,
      'Done' => context.duo.muted,
      _ => Duo.orangeDeep,
    },
  );

  Widget galaCard(
    Gala gala,
    int index, {
    SharedGala? shared,
    List<ScheduleEntry> book = const [],
  }) {
    final duo = context.duo;
    final places = gala.places;
    final me = Cloud.instance.uid;
    final clashes = _isUpcoming(gala)
        ? findConflicts(gala.date, gala.endDate, excludeId: gala.id, from: book)
        : const <ScheduleEntry>[];
    return DuoEntrance(
      key: ValueKey('${shared == null ? 'mine' : 'shared'}-${gala.id}'),
      delay: Duration(milliseconds: 70 * (index > 5 ? 5 : index)),
      child: RepaintBoundary(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: DuoCard(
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
                          statusTag(gala.status),
                          const Spacer(),
                          if (shared == null)
                            SizedBox(
                              width: 32,
                              height: 28,
                              child: PopupMenuButton<String>(
                                padding: EdgeInsets.zero,
                                icon: Icon(
                                  Icons.more_horiz_rounded,
                                  color: duo.muted,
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
                                  PopupMenuItem(
                                    value: 'edit',
                                    child: Text('Edit'),
                                  ),
                                  PopupMenuItem(
                                    value: 'delete',
                                    child: Text('Delete gala'),
                                  ),
                                ],
                              ),
                            )
                          else if (shared.ownerId != me)
                            SizedBox(
                              width: 32,
                              height: 28,
                              child: PopupMenuButton<String>(
                                padding: EdgeInsets.zero,
                                icon: Icon(
                                  Icons.more_horiz_rounded,
                                  color: duo.muted,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                onSelected: (value) async {
                                  if (value == 'leave') {
                                    await leaveGala(
                                      context,
                                      galaId: gala.id,
                                      name: gala.name,
                                    );
                                  }
                                },
                                itemBuilder: (_) => const [
                                  PopupMenuItem(
                                    value: 'leave',
                                    child: Text('Leave gala'),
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
                        style: duoText(
                          size: 19,
                          weight: FontWeight.w900,
                          color: duo.text,
                          height: 1.12,
                        ),
                      ),
                      cardInfo(
                        Icons.calendar_month_rounded,
                        '${dateRangeText(gala.date, gala.endDate)} · ${whenLabel(gala.date, gala.endDate)}',
                      ),
                      cardInfo(
                        Icons.location_on_rounded,
                        places.isEmpty
                            ? 'Location not set'
                            : shortName(places[gala.primaryIndex].name),
                      ),
                      if (gala.weather.isNotEmpty)
                        cardInfo(
                          weatherIconFor(gala.weatherCode),
                          gala.weather,
                        ),
                      if (clashes.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        ConflictBanner(clashes),
                      ],
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          if (shared == null)
                            DuoTag(
                              '${gala.participantIds.length + 1} participant${gala.participantIds.length == 0 ? '' : 's'}',
                              color: Duo.blueDeep,
                              icon: Icons.people_alt_rounded,
                            )
                          else ...[
                            DuoTag(
                              '${shared.members.length} member${shared.members.length == 1 ? '' : 's'}',
                              color: Duo.blueDeep,
                              icon: Icons.people_alt_rounded,
                            ),
                            if ((roleLabels[shared.roleOf(me)] ?? '')
                                .isNotEmpty)
                              DuoTag(
                                roleLabels[shared.roleOf(me)]!,
                                color: Duo.orangeDeep,
                              ),
                            if ((rsvpLabels[shared.rsvpOf(me)] ?? '')
                                .isNotEmpty)
                              DuoTag(
                                rsvpLabels[shared.rsvpOf(me)]!,
                                color: Duo.greenDeep,
                              ),
                          ],
                          if (gala.tags.isNotEmpty)
                            DuoTag(gala.tags.first, color: Duo.purpleDeep),
                        ],
                      ),
                      const SizedBox(height: 12),
                      DuoButton(
                        label: 'Chat & tracker',
                        icon: Icons.forum_rounded,
                        kind: DuoButtonKind.secondary,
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
      ),
    );
  }
}
