import 'dart:async';
import 'dart:convert';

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
import '../widgets/auth_form.dart';
import '../widgets/common.dart' show placeRow;
import '../widgets/duo.dart';
import '../widgets/mascot.dart';
import '../widgets/payments_builder.dart';
import '../widgets/shared_section.dart';
import '../widgets/theme_menu.dart';
import 'calendar_page.dart';
import 'gala_detail_page.dart';
import 'gala_editor.dart';
import 'insights_screen.dart';
import 'group_page.dart';
import 'participants_page.dart';
import 'profile_page.dart';

typedef _Entry = (Gala, SharedGala?);

enum _Filter { all, upcoming, planning, past }

enum _Sort { date, created, changed, name }

enum _When { any, week, month }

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
  _Sort sort = _Sort.date;
  bool flipOrder = false;
  _When when = _When.any;
  String? tagFilter;
  bool filtersOpen = false;
  final searchCtl = TextEditingController();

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
    searchCtl.dispose();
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

  void syncScheduleBook() {
    final me = Cloud.instance.uid;
    scheduleBook.value = [
      for (final gala in galas) ScheduleEntry(gala),
      for (final group in groups)
        if (me != null && group.ownerId != me)
          ScheduleEntry(group.toGala(), shared: true),
    ];
  }

  Future<void> applyRemoteEdits() async {
    syncScheduleBook();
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
    syncScheduleBook();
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
    await Cloud.instance.syncIdentities(gala, await store.participants());
    if (sent > 0 && mounted) {
      message(
        sent == 1
            ? 'Invite sent to 1 person.'
            : 'Invites sent to $sent people.',
      );
    }
  }

  bool _sameContent(Gala a, Gala b) {
    Map<String, dynamic> strip(Gala g) => {
      ...g.toJson(),
      'weather': '',
      'weatherCode': 0,
      'thumbnail': '',
      'updatedAtMs': 0,
    };
    return jsonEncode(strip(a)) == jsonEncode(strip(b));
  }

  Future<bool> saveGala(Gala gala) async {
    final before = galas.indexWhere((item) => item.id == gala.id);
    gala = gala.copyWith(
      updatedAtMs: before == -1 || !_sameContent(galas[before], gala)
          ? DateTime.now().millisecondsSinceEpoch
          : galas[before].updatedAtMs,
    );
    final clashes = findConflicts(gala.date, gala.endDate, excludeId: gala.id);
    final index = galas.indexWhere((item) => item.id == gala.id);
    if (index == -1) {
      galas = [...galas, gala];
    } else {
      galas = [...galas]..[index] = gala;
    }
    await store.saveGalas(galas);
    syncScheduleBook();
    await Reminders.schedule(gala);
    unawaited(syncToCloud(gala));
    if (mounted) setState(() {});
    if (clashes.isNotEmpty && mounted) {
      message('Heads up: this overlaps with ${conflictSummary(clashes)}.');
    }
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
    syncScheduleBook();
    await Reminders.cancel(gala.id);
    unawaited(Cloud.instance.stopGroupQuietly(gala.id));
    if (mounted) setState(() {});
  }

  void message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  bool _isUpcoming(Gala gala) =>
      daysUntil(gala.lastDay) >= 0 && gala.status != 'Done';

  @override
  Widget build(BuildContext context) {
    final duo = context.duo;
    if (loading) return const OutlySplash();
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

  bool _statusMatches(Gala g) => switch (filter) {
    _Filter.all => true,
    _Filter.upcoming => _isUpcoming(g),
    _Filter.planning => _isUpcoming(g) && g.status == 'Planning',
    _Filter.past => !_isUpcoming(g),
  };

  bool _whenMatches(Gala g) {
    if (when == _When.any) return true;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final end = addDays(today, when == _When.week ? 7 : 30);
    return !g.lastDay.isBefore(today) && !g.startDay.isAfter(end);
  }

  int _changedMs(_Entry e) {
    final shared = e.$2;
    final own = e.$1.changedAtMs;
    return shared != null && shared.updatedAtMs > own ? shared.updatedAtMs : own;
  }

  List<_Entry> arrange(List<_Entry> input) {
    final q = searchCtl.text.trim().toLowerCase();
    final tag = tagFilter?.toLowerCase();
    final list = input.where((e) {
      final g = e.$1;
      if (!_statusMatches(g) || !_whenMatches(g)) return false;
      if (tag != null && !g.tags.any((t) => t.toLowerCase() == tag)) {
        return false;
      }
      if (q.isNotEmpty) {
        final hay = [
          g.name,
          g.location,
          for (final p in g.places) p.name,
          ...g.tags,
        ].join(' ').toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();
    int byDate(_Entry a, _Entry b) {
      final au = _isUpcoming(a.$1);
      final bu = _isUpcoming(b.$1);
      if (au != bu) return au ? -1 : 1;
      return au ? a.$1.date.compareTo(b.$1.date) : b.$1.date.compareTo(a.$1.date);
    }

    final int Function(_Entry, _Entry) compare = switch (sort) {
      _Sort.date => byDate,
      _Sort.created => (_Entry a, _Entry b) =>
          b.$1.createdAtMs.compareTo(a.$1.createdAtMs),
      _Sort.changed => (_Entry a, _Entry b) =>
          _changedMs(b).compareTo(_changedMs(a)),
      _Sort.name => (_Entry a, _Entry b) =>
          a.$1.name.toLowerCase().compareTo(b.$1.name.toLowerCase()),
    };
    list.sort(compare);
    return flipOrder ? list.reversed.toList() : list;
  }

  Widget dashboard() {
    final items = [...galas]..sort((a, b) => a.date.compareTo(b.date));
    final upcoming = items.where(_isUpcoming).toList();
    final me = Cloud.instance.uid;
    final sharedGroups = [
      for (final g in groups)
        if (me != null && g.ownerId != me) g,
    ]..sort((a, b) => a.toGala().date.compareTo(b.toGala().date));
    final tagPool = <String, String>{};
    for (final g in [...galas, ...sharedGroups.map((s) => s.toGala())]) {
      for (final t in g.tags) {
        tagPool.putIfAbsent(t.toLowerCase(), () => t);
      }
    }
    final pickedTag = tagFilter;
    if (pickedTag != null) tagPool.putIfAbsent(pickedTag.toLowerCase(), () => pickedTag);
    final tags = tagPool.values.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    final shown = [
      for (final e in arrange([for (final g in items) (g, null)])) e.$1,
    ];
    final sharedShown = [
      for (final e in arrange([
        for (final g in sharedGroups) (g.toGala(), g),
      ]))
        e.$2!,
    ];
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
          DuoEntrance(child: hero(upcoming.isEmpty ? null : upcoming.first)),
          const SizedBox(height: 18),
          DuoEntrance(
            delay: const Duration(milliseconds: 90),
            child: statsCard(upcoming.isEmpty ? null : upcoming.first),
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
            child: filterPanel(tags),
          ),
          const SizedBox(height: 16),
          if (section == _Section.mine) ...[
            if (shown.isEmpty)
              emptyState(galas.isEmpty)
            else
              for (var i = 0; i < shown.length; i++) galaCard(shown[i], i),
          ] else ...[
            if (sharedShown.isEmpty)
              sharedEmptyState(me == null, sharedGroups.isEmpty)
            else
              for (var i = 0; i < sharedShown.length; i++)
                galaCard(sharedShown[i].toGala(), i, shared: sharedShown[i]),
          ],
        ],
      ),
    );
  }

  Widget statsCard(Gala? next) {
    final duo = context.duo;
    if (next == null) {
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
    return DuoCard(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
      onTap: () => openDetail(next),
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
            child: PaymentsBuilder(
              galaId: next.id,
              builder: (context, payments) => expenseCell(next, payments),
            ),
          ),
        ],
      ),
    );
  }

  Widget expenseCell(Gala next, List<Payment> payments) {
    final transfers = settle(balances(withPayments(next.expenses, payments)));
    String personName(String id) {
      for (final person in people) {
        if (person.id == id) {
          return person.name.trim().isEmpty ? 'Someone' : person.name.trim();
        }
      }
      return 'Someone';
    }

    final iOwe = transfers.where((t) => t.from == hostId).toList();
    final owedToMe = transfers.where((t) => t.to == hostId).toList();
    String expenseValue;
    String expenseLabel;
    if (iOwe.isNotEmpty) {
      final total = iOwe.fold<double>(0, (sum, t) => sum + t.amount);
      expenseValue = money(total);
      expenseLabel = 'To be paid';
    } else if (owedToMe.isNotEmpty) {
      final total = owedToMe.fold<double>(0, (sum, t) => sum + t.amount);
      expenseValue = money(total);
      expenseLabel = owedToMe.length == 1
          ? '${personName(owedToMe.first.from)} owes you'
          : '${owedToMe.length} people owe you';
    } else if (next.expenses.isNotEmpty) {
      final spent = next.expenses
          .where((e) => e.paidBy == hostId)
          .fold<double>(0, (sum, e) => sum + e.amount);
      expenseValue = spent > 0 ? money(spent) : 'Settled up';
      expenseLabel = spent > 0 ? 'You spent' : 'All square';
    } else {
      expenseValue = 'No expenses';
      expenseLabel = 'Expenses';
    }
    return quickCell(
      Icons.account_balance_wallet_rounded,
      expenseValue,
      expenseLabel,
      iOwe.isNotEmpty ? Duo.red : Duo.green,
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
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    label.toUpperCase(),
                    maxLines: 1,
                    softWrap: false,
                    style: duoText(
                      size: 10.5,
                      weight: FontWeight.w900,
                      color: duo.muted,
                      letterSpacing: 0.8,
                    ),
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

  static const _filterLabels = {
    _Filter.all: 'All',
    _Filter.upcoming: 'Upcoming',
    _Filter.planning: 'Planning',
    _Filter.past: 'Past',
  };
  static const _whenLabels = {
    _When.any: 'Any time',
    _When.week: 'Next 7 days',
    _When.month: 'Next 30 days',
  };
  static const _sortLabels = {
    _Sort.date: 'Date',
    _Sort.created: 'Recently created',
    _Sort.changed: 'Recently changed',
    _Sort.name: 'Name',
  };

  String get _orderLabel => switch (sort) {
    _Sort.date => flipOrder ? 'Latest first' : 'Soonest first',
    _Sort.created || _Sort.changed => flipOrder ? 'Oldest first' : 'Newest first',
    _Sort.name => flipOrder ? 'Z → A' : 'A → Z',
  };

  int get _activeFilters =>
      (filter != _Filter.all ? 1 : 0) +
      (when != _When.any ? 1 : 0) +
      (tagFilter != null ? 1 : 0) +
      (searchCtl.text.trim().isNotEmpty ? 1 : 0);

  void _resetFilters() {
    searchCtl.clear();
    setState(() {
      filter = _Filter.all;
      when = _When.any;
      tagFilter = null;
      sort = _Sort.date;
      flipOrder = false;
    });
  }

  String _filterSummary() {
    final parts = <String>[
      if (filter != _Filter.all) _filterLabels[filter]!,
      if (when != _When.any) _whenLabels[when]!,
      if (tagFilter != null) '#$tagFilter',
      if (searchCtl.text.trim().isNotEmpty) '“${searchCtl.text.trim()}”',
      '${_sortLabels[sort]!} · $_orderLabel',
    ];
    return parts.join(' · ');
  }

  Widget _filterGroup(String label, List<Widget> chips) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          style: duoText(
            size: 11.5,
            weight: FontWeight.w900,
            color: context.duo.muted,
            letterSpacing: 1.1,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: chips),
      ],
    ),
  );

  Widget filterPanel(List<String> tags) {
    final duo = context.duo;
    final active = _activeFilters;
    final dirty = active > 0 || sort != _Sort.date || flipOrder;
    return DuoCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => setState(() => filtersOpen = !filtersOpen),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
              child: Row(
                children: [
                  Icon(Icons.tune_rounded, color: context.brandColor),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Filter & sort',
                          style: duoText(
                            size: 16,
                            weight: FontWeight.w900,
                            color: duo.text,
                          ),
                        ),
                        Text(
                          _filterSummary(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: duoText(
                            size: 12.5,
                            weight: FontWeight.w700,
                            color: duo.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (active > 0)
                    Container(
                      margin: const EdgeInsets.only(right: 6),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: context.brandColor,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '$active',
                        style: duoText(
                          size: 12.5,
                          weight: FontWeight.w900,
                          color: context.onBrand,
                        ),
                      ),
                    ),
                  AnimatedRotation(
                    turns: filtersOpen ? 0.5 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: Icon(Icons.expand_more_rounded, color: duo.muted),
                  ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
            alignment: Alignment.topCenter,
            child: !filtersOpen
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: TextField(
                            controller: searchCtl,
                            onChanged: (_) => setState(() {}),
                            textInputAction: TextInputAction.search,
                            style: duoFieldStyle(context),
                            decoration: duoInput(
                              context,
                              label: 'Search name, place or tag',
                            ).copyWith(
                              prefixIcon: const Icon(Icons.search_rounded),
                              suffixIcon: searchCtl.text.isEmpty
                                  ? null
                                  : IconButton(
                                      tooltip: 'Clear search',
                                      icon: const Icon(Icons.close_rounded),
                                      onPressed: () {
                                        searchCtl.clear();
                                        setState(() {});
                                      },
                                    ),
                            ),
                          ),
                        ),
                        _filterGroup('Show', [
                          for (final e in _filterLabels.entries)
                            DuoChoice(
                              label: e.value,
                              dense: true,
                              selected: filter == e.key,
                              onTap: () => setState(() => filter = e.key),
                            ),
                        ]),
                        _filterGroup('When', [
                          for (final e in _whenLabels.entries)
                            DuoChoice(
                              label: e.value,
                              dense: true,
                              selected: when == e.key,
                              onTap: () => setState(() => when = e.key),
                            ),
                        ]),
                        _filterGroup('Sort by', [
                          for (final e in _sortLabels.entries)
                            DuoChoice(
                              label: e.value,
                              dense: true,
                              selected: sort == e.key,
                              onTap: () => setState(() {
                                sort = e.key;
                                flipOrder = false;
                              }),
                            ),
                          DuoChoice(
                            label: '⇅ $_orderLabel',
                            dense: true,
                            selected: flipOrder,
                            onTap: () => setState(() => flipOrder = !flipOrder),
                          ),
                        ]),
                        if (tags.isNotEmpty)
                          _filterGroup('Tag', [
                            for (final t in tags)
                              DuoChoice(
                                label: t,
                                dense: true,
                                selected: tagFilter?.toLowerCase() == t.toLowerCase(),
                                onTap: () => setState(
                                  () => tagFilter =
                                      tagFilter?.toLowerCase() == t.toLowerCase()
                                      ? null
                                      : t,
                                ),
                              ),
                          ]),
                        if (dirty)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: DuoButton(
                              label: 'Reset filters',
                              icon: Icons.restart_alt_rounded,
                              kind: DuoButtonKind.secondary,
                              dense: true,
                              onPressed: _resetFilters,
                            ),
                          ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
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
        : 'Try another filter.',
    mascotSays: noGalasAtAll ? 'Where to?' : null,
  );

  Widget hero(Gala? next) {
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
              child: next == null ? heroEmpty() : heroNext(next),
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

  Widget heroPlace(Gala gala) {
    final (name, more) = primaryPlaceParts(gala);
    return placeRow(
      icon: Icons.location_on_rounded,
      iconSize: 19,
      iconColor: Colors.white.withValues(alpha: 0.9),
      name: name,
      more: more,
      gap: 9,
      style: duoText(size: 14.5, weight: FontWeight.w800, color: Colors.white),
      moreStyle: duoText(
        size: 13,
        weight: FontWeight.w800,
        color: Colors.white.withValues(alpha: 0.8),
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

  Widget heroNext(Gala next) {
    final places = next.places;
    final guests = next.participantIds.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        heroLabel('UP NEXT'),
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
          heroPlace(next),
        if (guests > 0)
          heroLine(Icons.people_alt_rounded, '${guests + 1} participants'),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: DuoButton(
                label: 'View plan',
                kind: DuoButtonKind.onColor,
                expand: true,
                onPressed: () => openDetail(next),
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

  Widget cardPlace(Gala gala) {
    final duo = context.duo;
    final (name, more) = primaryPlaceParts(gala);
    return placeRow(
      icon: Icons.location_on_rounded,
      iconSize: 17,
      iconColor: duo.muted,
      name: name,
      more: more,
      top: 6,
      style: duoText(
        size: 13.5,
        weight: FontWeight.w700,
        color: duo.text,
        height: 1.2,
      ),
      moreStyle: duoText(size: 12.5, weight: FontWeight.w800, color: duo.muted),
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

  Widget galaCard(Gala gala, int index, {SharedGala? shared}) {
    final duo = context.duo;
    final me = Cloud.instance.uid;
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
                      cardPlace(gala),
                      if (gala.weather.isNotEmpty)
                        cardInfo(
                          weatherIconFor(gala.weatherCode),
                          gala.weather,
                        ),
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
