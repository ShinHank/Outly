import 'dart:async';
import 'dart:convert';

import 'package:add_2_calendar/add_2_calendar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:gal/gal.dart';
import 'package:latlong2/latlong.dart';
import 'package:share_plus/share_plus.dart';

import '../core/calendar.dart';
import '../core/capture.dart';
import '../core/constants.dart';
import '../core/format.dart';
import '../core/links.dart';
import '../core/mascot_tips.dart';
import '../core/route_planner.dart';
import '../core/schedule.dart';
import '../models/cloud_models.dart';
import '../models/expense.dart';
import '../models/gala.dart';
import '../models/location.dart';
import '../models/participant.dart';
import '../models/weather_info.dart';
import '../services/api_service.dart';
import '../services/local_store.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/auth_form.dart';
import '../widgets/duo.dart';
import '../widgets/duo_scope.dart';
import '../widgets/duo_sheet.dart';
import '../services/avatar_directory.dart';
import '../services/cloud.dart';
import '../services/people.dart';
import '../widgets/person_avatar.dart';
import '../widgets/expense_dialog.dart';
import '../widgets/group_actions.dart';
import '../widgets/leave_gala.dart';
import '../widgets/mascot.dart';
import '../widgets/plan_card.dart';
import 'gala_editor.dart';
import 'group_page.dart';

class GalaDetailPage extends StatefulWidget {
  const GalaDetailPage({
    super.key,
    required this.gala,
    required this.people,
    required this.api,
    required this.onSave,
    this.readOnly = false,
    this.shared = false,
  });
  final Gala gala;
  final List<Participant> people;
  final ApiService api;
  final Future<bool> Function(Gala) onSave;

  final bool readOnly;

  final bool shared;
  @override
  State<GalaDetailPage> createState() => _GalaDetailPageState();
}

class _GalaDetailPageState extends State<GalaDetailPage> {
  late Gala gala;
  final planKey = GlobalKey();
  final mapController = MapController();
  WeatherInfo? liveWeather;
  StreamSubscription<SharedGala?>? groupSub;
  StreamSubscription<List<Payment>>? paymentSub;
  SharedGala? cloudGala;
  int seenRev = -1;
  List<Payment> payments = const [];

  @override
  void initState() {
    super.initState();
    gala = widget.gala;
    if (Cloud.instance.ready && Cloud.instance.uid != null) {
      groupSub = Cloud.instance
          .group(gala.id)
          .listen(
            (value) {
              if (!mounted) return;
              final me = Cloud.instance.uid;
              final fresh =
                  value != null &&
                  value.updatedAtMs != seenRev &&
                  (value.updatedBy != me || value.viaVote);
              setState(() {
                cloudGala = value;
                if (value != null) {
                  if (fresh) {
                    gala = Gala.fromJson({
                      ...value.data,
                      'thumbnail': gala.thumbnail,
                      'participantIds': gala.participantIds,
                    });
                  }
                  seenRev = value.updatedAtMs;
                }
              });
            },
            onError: (Object _) {},
          );
      paymentSub = Cloud.instance.payments(gala.id).listen((list) {
        if (mounted) setState(() => payments = list);
      });
    }
    AvatarDirectory.instance.start();
    refreshWeather();
    loadMyName().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    groupSub?.cancel();
    paymentSub?.cancel();
    super.dispose();
  }

  void message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> refreshWeather() async {
    final places = gala.places;
    if (places.isEmpty) return;
    try {
      final primary = places[gala.primaryIndex];
      final result = await widget.api.fetchWeather(
        primary.latitude,
        primary.longitude,
        gala.date,
      );
      if (!mounted || result == null) return;
      setState(() => liveWeather = result);
      if (result.summary != gala.weather || result.code != gala.weatherCode) {
        final updated = gala.copyWith(
          weather: result.summary,
          weatherCode: result.code,
        );
        setState(() => gala = updated);
        await widget.onSave(updated);
      }
    } catch (_) {
    }
  }

  Future<void> edit() async {
    final result = await Navigator.push<Gala>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            GalaEditor(gala: gala, people: widget.people, api: widget.api),
      ),
    );
    final updatedPeople = await LocalStore().participants();
    widget.people.clear();
    widget.people.addAll(updatedPeople);
    if (result == null) return;
    if (await widget.onSave(result) && mounted) {
      setState(() {
        gala = result;
        liveWeather = null;
      });
      refreshWeather();
    }
  }

  void openGroup([int tab = 0]) => Navigator.push<void>(
    context,
    MaterialPageRoute(
      builder: (_) => GroupPage(
        galaId: gala.id,
        title: gala.name,
        localGala: widget.readOnly ? null : gala,
        initialTab: tab,
      ),
    ),
  );

  List<String> guestNames() => [
    for (final person in widget.people)
      if (gala.participantIds.contains(person.id)) person.name,
  ];

  Future<void> addToCalendar() async {
    try {
      final entry = galaToCalendarEntry(gala, guests: guestNames());
      final opened = await Add2Calendar.addEvent2Cal(
        Event(
          title: entry.title,
          description: entry.description,
          location: entry.location,
          startDate: entry.start,
          endDate: entry.end,
          allDay: entry.allDay,
          iosParams: const IOSParams(reminder: Duration(days: 1)),
        ),
      );
      if (!opened) message('Unable to open your calendar.');
    } on Exception catch (e) {
      debugPrint('[Outly] add to calendar failed: $e');
      message('Unable to open your calendar.');
    }
  }

  Future<void> shareImage() async {
    try {
      final bytes = await capturePng(planKey, width: 1080);
      if (bytes == null) {
        message('Unable to create the plan image.');
        return;
      }
      await SharePlus.instance.share(
        ShareParams(
          text: 'Outly plan: ${gala.name}',
          files: [
            XFile.fromData(
              bytes,
              mimeType: 'image/png',
              name: planFileName(gala.name),
            ),
          ],
        ),
      );
    } on Exception {
      message('Unable to export the plan image.');
    }
  }

  Future<void> downloadImage() async {
    try {
      final bytes = await capturePng(planKey, width: 1080);
      if (bytes == null) {
        message('Unable to create the plan image.');
        return;
      }
      await Gal.putImageBytes(bytes, album: 'Outly');
      message('Image saved to your gallery.');
    } on Exception {
      message('Unable to save the plan image. Check gallery permissions.');
    }
  }

  Widget block(
    String title,
    List<Widget> children, {
    required IconData icon,
    required Color color,
    Widget? trailing,
  }) => Padding(
    padding: const EdgeInsets.only(top: 30),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            DuoIconBadge(icon: icon, color: color, size: 36),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                title,
                style: duoText(
                  size: 21,
                  weight: FontWeight.w900,
                  color: context.duo.text,
                ),
              ),
            ),
            if (trailing != null) trailing,
          ],
        ),
        const SizedBox(height: 14),
        ...children,
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final invited = [
      if (!widget.shared) selfParticipant(),
      ...widget.people.where((person) => gala.participantIds.contains(person.id)),
    ];
    final accent = context.accent;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          gala.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: duoText(size: 20, weight: FontWeight.w900),
        ),
        actions: [
          if (!widget.readOnly)
            IconButton(
              tooltip: 'Edit gala',
              onPressed: edit,
              icon: const Icon(Icons.edit_outlined),
            ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 48),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            headerCard(),
            GroupQuickActions(galaId: gala.id, onOpen: openGroup),
            block(
              'Locations',
              locationWidgets(),
              icon: Icons.place_rounded,
              color: accent,
            ),
            if (gala.plan.trim().isNotEmpty)
              block(
                'Plan',
                [planNote()],
                icon: Icons.notes_rounded,
                color: Duo.orange,
              ),
            block(
              'Participants',
              participantWidgets(invited),
              icon: Icons.people_alt_rounded,
              color: Duo.purple,
            ),
            block(
              'Expenses',
              expenseWidgets(invited),
              icon: Icons.account_balance_wallet_rounded,
              color: Duo.green,
            ),
            block(
              'Plan image',
              [
                MascotPeek(
                  tip: galaTip(
                    start: gala.startDay,
                    last: gala.lastDay,
                    weatherCode: liveWeather?.code ?? gala.weatherCode,
                  ),
                  child: DuoSurface(
                    radius: 22,
                    depth: 4,
                    child: RepaintBoundary(
                      key: planKey,
                      child: ListenableBuilder(
                        listenable: AvatarDirectory.instance,
                        builder: (context, _) => PlanCard(
                          name: gala.name,
                          date: gala.date,
                          endDate: gala.endDate,
                          guests: [
                            for (final person in invited)
                              if (person.name.trim().isNotEmpty)
                                person.name.trim(),
                          ],
                          guestColors: [
                            for (final person in invited)
                              if (person.name.trim().isNotEmpty)
                                AvatarDirectory.instance.of(person),
                          ],
                          locations: gala.places,
                          tags: gala.tags,
                          plan: gala.plan,
                          weatherText: liveWeather?.summary ?? gala.weather,
                          weatherCode: liveWeather?.code ?? gala.weatherCode,
                          background: gala.planColor,
                          style: gala.planStyle,
                          status: gala.status,
                        ),
                      ),
                    ),
                  ),
                ),
                if (!widget.readOnly) ...[
                  const SizedBox(height: 12),
                  PlanDesignPicker(
                    value: gala.planStyle,
                    color: gala.planColor,
                    onChanged: changePlanStyle,
                  ),
                  const SizedBox(height: 12),
                  PlanBackgroundPicker(
                    value: gala.planColor,
                    onChanged: changePlanColor,
                  ),
                ],
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: DuoButton(
                        label: 'Share image',
                        icon: Icons.ios_share_rounded,
                        dense: true,
                        expand: true,
                        onPressed: shareImage,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DuoButton(
                        label: 'Download',
                        icon: Icons.download_rounded,
                        kind: DuoButtonKind.secondary,
                        dense: true,
                        expand: true,
                        onPressed: downloadImage,
                      ),
                    ),
                  ],
                ),
              ],
              icon: Icons.image_rounded,
              color: accent,
            ),
            if (canLeave) ...[
              const SizedBox(height: 24),
              DuoButton(
                label: 'Leave gala',
                icon: Icons.logout_rounded,
                kind: DuoButtonKind.secondary,
                expand: true,
                onPressed: leave,
              ),
            ],
          ],
        ),
      ),
    );
  }

  bool get canLeave {
    final shared = cloudGala;
    final me = Cloud.instance.uid;
    return widget.shared &&
        shared != null &&
        me != null &&
        shared.ownerId != me &&
        shared.member(me) != null;
  }

  Future<void> leave() async {
    final left = await leaveGala(context, galaId: gala.id, name: gala.name);
    if (left && mounted) Navigator.of(context).popUntil((r) => r.isFirst);
  }

  Widget planNote() => DuoCard(
    padding: const EdgeInsets.all(18),
    child: Text(
      gala.plan.trim(),
      style: duoText(
        size: 16,
        weight: FontWeight.w600,
        color: context.duo.text,
        height: 1.5,
      ),
    ),
  );

  Future<void> changePlanColor(int value) async {
    if (value == gala.planColor) return;
    await changeLook(gala.copyWith(planColor: value));
  }

  Future<void> changePlanStyle(int value) async {
    if (value == gala.planStyle) return;
    await changeLook(gala.copyWith(planStyle: value));
  }

  Future<void> changeLook(Gala next) async {
    setState(() => gala = next);
    var updated = next;
    try {
      await WidgetsBinding.instance.endOfFrame;
      final bytes = await capturePng(planKey, width: 320);
      if (bytes != null) {
        updated = next.copyWith(thumbnail: base64Encode(bytes));
      }
    } on Exception {
    }
    if (!mounted) return;
    setState(() => gala = updated);
    await widget.onSave(updated);
  }

  Future<void> apply(Gala updated) async {
    setState(() => gala = updated);
    await widget.onSave(updated);
  }

  Future<void> optimizeRoute() async {
    final plan = optimizeStops(gala.places, gala.date);
    if (!plan.improved) {
      message('Already the shortest route.');
      return;
    }
    await apply(gala.copyWith(locations: plan.stops));
    if (!mounted) return;
    message('Saved ${plan.savedKm.toStringAsFixed(1)} km');
  }

  List<Expense> get ledger => withPayments(gala.expenses, payments);

  Map<String, GalaIdentity> get identities {
    final me = Cloud.instance.uid;
    if (widget.shared) return cloudGala?.identities ?? const {};
    return {
      if (me != null) hostId: GalaIdentity(uid: me, name: myName),
      for (final person in widget.people)
        if (person.hasApp)
          person.id: GalaIdentity(uid: person.uid, name: person.name),
    };
  }

  String? get myId {
    final me = Cloud.instance.uid;
    if (me == null) return null;
    if (!widget.shared) return hostId;
    for (final entry in identities.entries) {
      if (entry.value.uid == me) return entry.key;
    }
    return null;
  }

  String nameOf(String id) {
    if (widget.shared) {
      final name = identities[id]?.name.trim() ?? '';
      if (name.isNotEmpty) return name;
      return id == hostId ? 'Host' : 'Someone';
    }
    if (id == hostId) return myName;
    for (final person in widget.people) {
      if (person.id == id) return person.name.isEmpty ? 'Unnamed' : person.name;
    }
    return 'Someone';
  }

  Future<void> editExpense(
    List<Participant> invited, [
    Expense? existing,
  ]) async {
    if (invited.isEmpty) {
      message('Expenses are managed by the host of this gala.');
      return;
    }
    final result = await showDialog<Expense>(
      context: context,
      builder: (_) => ExpenseDialog(people: invited, existing: existing),
    );
    if (result == null || !mounted) return;
    final list = [...gala.expenses];
    final index = list.indexWhere((item) => item.id == result.id);
    if (index == -1) {
      list.add(result);
    } else {
      list[index] = result;
    }
    await apply(gala.copyWith(expenses: list));
  }

  Future<void> deleteExpense(Expense expense) => apply(
    gala.copyWith(
      expenses: gala.expenses.where((item) => item.id != expense.id).toList(),
    ),
  );

  String expenseSummary({required bool group}) {
    final total = gala.expenses.fold<double>(0, (sum, e) => sum + e.amount);
    final buffer = StringBuffer()
      ..writeln('💸 ${gala.name} expenses')
      ..writeln();
    for (final e in gala.expenses) {
      buffer.writeln(
        group
            ? '• ${e.title}: ${money(e.amount)} (paid by ${nameOf(e.paidBy)})'
            : '• ${e.title}: ${money(e.amount)}',
      );
    }
    buffer
      ..writeln()
      ..writeln('Total: ${money(total)}');
    if (group) {
      final transfers = settle(balances(ledger));
      buffer
        ..writeln()
        ..writeln(
          transfers.isEmpty ? 'Everyone is settled up.' : 'Who owes who:',
        );
      for (final t in transfers) {
        buffer.writeln(
          '• ${nameOf(t.from)} owes ${nameOf(t.to)} ${money(t.amount)}',
        );
      }
    }
    return buffer.toString().trimRight();
  }

  Future<void> shareExpenses({required bool group}) async {
    try {
      await SharePlus.instance.share(
        ShareParams(text: expenseSummary(group: group)),
      );
    } on Exception {
      message('Unable to share the summary.');
    }
  }

  Widget expenseEmpty({required bool group}) => DuoCard(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
    child: SizedBox(
      width: double.infinity,
      child: Column(
        children: [
          const DuoIconBadge(
            icon: Icons.receipt_long_rounded,
            color: Duo.green,
            size: 56,
          ),
          const SizedBox(height: 12),
          Text(
            'No expenses yet',
            style: duoText(
              size: 18,
              weight: FontWeight.w900,
              color: context.duo.text,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            group
                ? 'Add what was paid and who it is split between.'
                : 'Add what you spend on this outing.',
            textAlign: TextAlign.center,
            style: duoText(
              size: 14,
              weight: FontWeight.w600,
              color: context.duo.muted,
              height: 1.35,
            ),
          ),
        ],
      ),
    ),
  );

  Widget expenseTotal(double total, {String label = 'TOTAL SPENT'}) => DuoSurface(
    color: Duo.green,
    borderColor: Duo.green,
    lipColor: Duo.greenDeep,
    radius: 20,
    depth: 4,
    padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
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
                  size: 32,
                  weight: FontWeight.w900,
                  color: Colors.white,
                  height: 1.05,
                ),
              ),
            ],
          ),
        ),
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.22),
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.receipt_long_rounded,
            color: Colors.white,
            size: 26,
          ),
        ),
      ],
    ),
  );

  Widget expenseRow(List<Participant> invited, Expense e, {required bool last}) {
    final duo = context.duo;
    final ways = e.splitWith.length;
    final group = invited.length > 1;
    final detail = !group
        ? 'Just you'
        : e.isCustom
        ? '${nameOf(e.paidBy)} paid · custom split'
        : e.isPersonal
        ? '${nameOf(e.paidBy)} paid · own expense'
        : '${nameOf(e.paidBy)} paid · ÷ $ways';
    return Dismissible(
      key: ValueKey('expense-${e.id}'),
      direction: DismissDirection.endToStart,
      background: const SwipeDeleteBackground(),
      onDismissed: (_) => deleteExpense(e),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => editExpense(invited, e),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: duo.card,
            border: last
                ? null
                : Border(bottom: BorderSide(color: duo.border, width: 2)),
          ),
          child: Row(
            children: [
              const DuoIconBadge(
                icon: Icons.shopping_bag_rounded,
                color: Duo.green,
                size: 42,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      e.title,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.fade,
                      style: duoText(
                        size: 16,
                        weight: FontWeight.w800,
                        color: duo.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      detail,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.fade,
                      style: duoText(
                        size: 13,
                        weight: FontWeight.w600,
                        color: duo.muted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                money(e.amount),
                style: duoText(
                  size: 16,
                  weight: FontWeight.w900,
                  color: duo.text,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Payment? pendingFor(Transfer t) {
    final ids = identities;
    for (final p in payments) {
      if (!p.pending || p.fromId != t.from || p.toId != t.to) continue;
      if (ids[p.fromId]?.uid != p.fromUid || ids[p.toId]?.uid != p.toUid) {
        continue;
      }
      return p;
    }
    return null;
  }

  Future<bool> askConfirm(String title, String body, String action) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(action),
          ),
        ],
      ),
    );
    return ok == true;
  }

  double cents(double value) => double.parse(value.toStringAsFixed(2));

  Future<void> guarded(Future<void> Function() action, String done) async {
    try {
      await action();
      if (mounted) message(done);
    } catch (_) {
      if (mounted) message('That did not go through. Please try again.');
    }
  }

  Future<bool> askPaymentRequest(Transfer t, String toUid) async {
    final sent = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => DuoScope(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Send payment request',
                  textAlign: TextAlign.center,
                  style: duoText(
                    size: 21,
                    weight: FontWeight.w900,
                    color: sheetContext.duo.text,
                  ),
                ),
                const SizedBox(height: 18),
                DuoCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 20,
                  ),
                  sound: null,
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          _payParty(
                            sheetContext,
                            name: nameOf(t.from),
                            uid: identities[t.from]?.uid ?? '',
                            me: true,
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            child: Icon(
                              Icons.arrow_forward_rounded,
                              color: sheetContext.duo.muted,
                            ),
                          ),
                          _payParty(
                            sheetContext,
                            name: nameOf(t.to),
                            uid: toUid,
                            me: false,
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      Text(
                        money(t.amount),
                        style: duoText(
                          size: 36,
                          weight: FontWeight.w900,
                          color: sheetContext.accent,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Counts once ${nameOf(t.to)} approves',
                        textAlign: TextAlign.center,
                        style: duoText(
                          size: 13.5,
                          weight: FontWeight.w700,
                          color: sheetContext.duo.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: DuoButton(
                        label: 'Cancel',
                        kind: DuoButtonKind.secondary,
                        expand: true,
                        onPressed: () => Navigator.pop(sheetContext, false),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: DuoButton(
                        label: 'Send request',
                        icon: Icons.send_rounded,
                        expand: true,
                        onPressed: () => Navigator.pop(sheetContext, true),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return sent == true;
  }

  Widget _payParty(
    BuildContext sheetContext, {
    required String name,
    required String uid,
    required bool me,
  }) => SizedBox(
    width: 96,
    child: Column(
      children: [
        PersonAvatar(
          name: name,
          uid: uid,
          me: me,
          radius: 26,
          tone: sheetContext.accent,
        ),
        const SizedBox(height: 6),
        Text(
          me ? 'You' : name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: duoText(
            size: 14,
            weight: FontWeight.w800,
            color: sheetContext.duo.text,
          ),
        ),
      ],
    ),
  );

  Future<void> requestPaid(Transfer t, String toUid) async {
    if (!await askPaymentRequest(t, toUid)) return;
    await guarded(
      () => Cloud.instance.requestPayment(
        gala.id,
        fromId: t.from,
        toId: t.to,
        toUid: toUid,
        amount: cents(t.amount),
      ),
      'Request sent to ${nameOf(t.to)}.',
    );
  }

  Future<void> markReceived(Transfer t) async {
    final ok = await askConfirm(
      'Mark as received?',
      'Confirm that ${nameOf(t.from)} paid you ${money(t.amount)}.',
      'Confirm',
    );
    if (!ok) return;
    await guarded(
      () => Cloud.instance.recordReceived(
        gala.id,
        fromId: t.from,
        toId: t.to,
        fromUid: identities[t.from]?.uid ?? '',
        amount: cents(t.amount),
      ),
      'Marked as paid.',
    );
  }

  Future<void> decide(Payment payment, {required bool approve}) => guarded(
    () => Cloud.instance.decidePayment(gala.id, payment.id, approve: approve),
    approve ? 'Payment approved.' : 'Request declined.',
  );

  Widget actionBox(String? note, List<Widget> buttons) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (note != null) ...[
          Text(
            note,
            style: duoText(
              size: 13.5,
              weight: FontWeight.w700,
              color: context.duo.muted,
            ),
          ),
          const SizedBox(height: 8),
        ],
        Row(
          children: [
            for (var i = 0; i < buttons.length; i++) ...[
              if (i > 0) const SizedBox(width: 10),
              Expanded(child: buttons[i]),
            ],
          ],
        ),
      ],
    ),
  );

  Widget? paymentActions(Transfer t) {
    final me = myId;
    if (me == null || cloudGala == null) return null;
    final pending = pendingFor(t);
    if (t.to == me) {
      if (pending != null) {
        return actionBox(
          '${nameOf(t.from)} says they paid ${money(pending.amount)}.',
          [
            DuoButton(
              label: 'Decline',
              kind: DuoButtonKind.secondary,
              dense: true,
              expand: true,
              onPressed: () => decide(pending, approve: false),
            ),
            DuoButton(
              label: 'Approve',
              icon: Icons.check_rounded,
              dense: true,
              expand: true,
              onPressed: () => decide(pending, approve: true),
            ),
          ],
        );
      }
      return actionBox(null, [
        DuoButton(
          label: 'Mark as received',
          icon: Icons.check_rounded,
          kind: DuoButtonKind.secondary,
          dense: true,
          expand: true,
          onPressed: () => markReceived(t),
        ),
      ]);
    }
    if (t.from == me) {
      if (pending != null) {
        return actionBox('Waiting for ${nameOf(t.to)} to confirm.', [
          DuoButton(
            label: 'Cancel request',
            kind: DuoButtonKind.secondary,
            dense: true,
            expand: true,
            onPressed: () => guarded(
              () => Cloud.instance.cancelPayment(gala.id, pending.id),
              'Request cancelled.',
            ),
          ),
        ]);
      }
      final toUid = identities[t.to]?.uid ?? '';
      if (toUid.isEmpty) return null;
      return actionBox(null, [
        DuoButton(
          label: 'I paid',
          icon: Icons.payments_rounded,
          dense: true,
          expand: true,
          onPressed: () => requestPaid(t, toUid),
        ),
      ]);
    }
    return null;
  }

  Widget owesRow(Transfer t, {required bool last}) {
    final duo = context.duo;
    final actions = paymentActions(t);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        border: last
            ? null
            : Border(bottom: BorderSide(color: duo.border, width: 2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              DuoIconBadge(
                icon: Icons.arrow_forward_rounded,
                color: context.accent,
                size: 40,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  '${nameOf(t.from)} owes ${nameOf(t.to)}',
                  style: duoText(
                    size: 15.5,
                    weight: FontWeight.w800,
                    color: duo.text,
                  ),
                ),
              ),
              Text(
                money(t.amount),
                style: duoText(
                  size: 16,
                  weight: FontWeight.w900,
                  color: context.accent,
                ),
              ),
            ],
          ),
          if (actions != null) actions,
        ],
      ),
    );
  }

  Widget myExpenseStat(String label, double value) => Expanded(
    child: DuoCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      sound: null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            style: duoText(
              size: 11.5,
              weight: FontWeight.w900,
              color: context.duo.muted,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              money(value),
              style: duoText(
                size: 20,
                weight: FontWeight.w900,
                color: context.duo.text,
              ),
            ),
          ),
        ],
      ),
    ),
  );

  List<Widget> expenseWidgets(List<Participant> invited) {
    final expenses = gala.expenses;
    final group =
        invited.length > 1 || (widget.shared && identities.length > 1);
    final total = expenses.fold<double>(0, (sum, e) => sum + e.amount);
    final transfers = settle(balances(ledger));
    return [
      if (expenses.isEmpty)
        expenseEmpty(group: group)
      else ...[
        expenseTotal(total, label: group ? 'TOTAL SPENT' : 'YOU SPENT'),
        if (group && !widget.shared) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              myExpenseStat('You paid', paidByPerson(expenses, hostId)),
              const SizedBox(width: 10),
              myExpenseStat('Your share', shareOf(expenses, hostId)),
            ],
          ),
        ],
        const SizedBox(height: 14),
        DuoCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < expenses.length; i++)
                expenseRow(invited, expenses[i], last: i == expenses.length - 1),
            ],
          ),
        ),
        if (group) ...[
          const SizedBox(height: 22),
          Text(
            'Who owes who',
            style: duoText(
              size: 17,
              weight: FontWeight.w900,
              color: context.duo.text,
            ),
          ),
          const SizedBox(height: 10),
          if (transfers.isEmpty)
            DuoCard(
              child: Row(
                children: [
                  const DuoIconBadge(
                    icon: Icons.check_rounded,
                    color: Duo.green,
                    size: 40,
                  ),
                  const SizedBox(width: 12),
                  Text(
                    'Everyone is settled up.',
                    style: duoText(
                      size: 15.5,
                      weight: FontWeight.w800,
                      color: context.duo.text,
                    ),
                  ),
                ],
              ),
            )
          else
            DuoCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (var i = 0; i < transfers.length; i++)
                    owesRow(transfers[i], last: i == transfers.length - 1),
                ],
              ),
            ),
        ],
      ],
      const SizedBox(height: 14),
      Row(
        children: [
          Expanded(
            child: DuoButton(
              label: 'Add expense',
              icon: Icons.add_rounded,
              dense: true,
              expand: true,
              onPressed: () => editExpense(invited),
            ),
          ),
          if (expenses.isNotEmpty) ...[
            const SizedBox(width: 10),
            Expanded(
              child: DuoButton(
                label: 'Share',
                icon: Icons.ios_share_rounded,
                kind: DuoButtonKind.secondary,
                dense: true,
                expand: true,
                onPressed: () => shareExpenses(group: group),
              ),
            ),
          ],
        ],
      ),
    ];
  }

  Widget heroChip(IconData icon, String text) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.2),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: Colors.white),
        const SizedBox(width: 7),
        Flexible(
          child: Text(
            text,
            style: duoText(
              size: 14,
              weight: FontWeight.w800,
              color: Colors.white,
              height: 1.2,
            ),
          ),
        ),
      ],
    ),
  );

  Widget heroLine(IconData icon, String text) => Padding(
    padding: const EdgeInsets.only(top: 9),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: Colors.white.withValues(alpha: 0.92)),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: duoText(
              size: 15.5,
              weight: FontWeight.w800,
              color: Colors.white,
              height: 1.25,
            ),
          ),
        ),
      ],
    ),
  );

  Widget heroStops(List<GalaLocation> places) {
    const shown = 3;
    final visible = places.take(shown).toList();
    final extra = places.length - visible.length;
    final white = Colors.white;
    Widget badge(String label) => Container(
      width: 22,
      height: 22,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: white.withValues(alpha: 0.22),
        shape: BoxShape.circle,
      ),
      child: Text(
        label,
        style: duoText(size: 12, weight: FontWeight.w900, color: white),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.location_on_rounded,
            size: 20,
            color: white.withValues(alpha: 0.92),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (places.length > shown)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      '${places.length} stops',
                      style: duoText(
                        size: 15.5,
                        weight: FontWeight.w900,
                        color: white,
                      ),
                    ),
                  ),
                for (var i = 0; i < visible.length; i++)
                  Padding(
                    padding: EdgeInsets.only(top: i == 0 ? 0 : 6),
                    child: Row(
                      children: [
                        badge('${i + 1}'),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            shortName(visible[i].name),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: duoText(
                              size: 15,
                              weight: FontWeight.w800,
                              color: white,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (extra > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Row(
                      children: [
                        badge('+'),
                        const SizedBox(width: 10),
                        Text(
                          '$extra more · see Locations below',
                          style: duoText(
                            size: 14,
                            weight: FontWeight.w700,
                            color: white.withValues(alpha: 0.9),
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

  Widget headerCard() {
    final accent = context.accent;
    final weatherText = liveWeather?.summary ?? gala.weather;
    final places = gala.places;
    final until = daysUntil(gala.date);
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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(30),
                        ),
                        child: Text(
                          gala.status.toUpperCase(),
                          style: duoText(
                            size: 12,
                            weight: FontWeight.w900,
                            color: accent,
                            letterSpacing: 1.2,
                          ),
                        ),
                      ),
                      const Spacer(),
                      if (until >= 0)
                        Text(
                          countdown(gala.date).toUpperCase(),
                          style: duoText(
                            size: 12.5,
                            weight: FontWeight.w900,
                            color: Colors.white.withValues(alpha: 0.9),
                            letterSpacing: 1.2,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    gala.name,
                    style: duoText(
                      size: 32,
                      weight: FontWeight.w900,
                      color: Colors.white,
                      height: 1.06,
                    ),
                  ),
                  const SizedBox(height: 8),
                  heroLine(
                    Icons.calendar_month_rounded,
                    gala.isMultiDay
                        ? '${longDateRange(gala.date, gala.endDate)} · ${gala.dayCount} days'
                        : longDate(gala.date),
                  ),
                  if (places.isNotEmpty) heroStops(places),
                  if (weatherText.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    heroChip(
                      liveWeather?.icon ?? weatherIconFor(gala.weatherCode),
                      weatherText,
                    ),
                  ],
                  if (gala.tags.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final tag in gala.tags)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.7),
                                width: 1.5,
                              ),
                              borderRadius: BorderRadius.circular(30),
                            ),
                            child: Text(
                              tag,
                              style: duoText(
                                size: 13,
                                weight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 18),
                  DuoButton(
                    label: 'Add to calendar',
                    icon: Icons.edit_calendar_rounded,
                    kind: DuoButtonKind.onColor,
                    dense: true,
                    expand: true,
                    onPressed: addToCalendar,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> showStopActions(int i, List<LatLng> points) async {
    final place = gala.places[i];
    final action = await showDuoActionSheet<String>(
      context,
      title: shortName(place.name),
      actions: const [
        DuoSheetAction(
          icon: Icons.map_rounded,
          label: 'Show on map',
          value: 'map',
          color: Duo.blue,
        ),
        DuoSheetAction(
          icon: Icons.public_rounded,
          label: 'View on website',
          value: 'web',
          color: Duo.purple,
        ),
      ],
    );
    if (!mounted || action == null) return;
    if (action == 'map') {
      mapController.move(points[i], 16);
    } else {
      await openPlacePage(
        context,
        api: widget.api,
        name: place.name,
        latitude: place.latitude,
        longitude: place.longitude,
        website: place.website,
      );
    }
  }

  void recenterMap(List<LatLng> points) {
    if (points.length > 1) {
      mapController.fitCamera(
        CameraFit.coordinates(
          coordinates: points,
          padding: const EdgeInsets.all(48),
          maxZoom: 16,
        ),
      );
    } else if (points.isNotEmpty) {
      mapController.move(points.first, 15);
    }
  }

  List<Widget> locationWidgets() {
    final places = gala.places;
    if (places.isEmpty) {
      return const [
        MessageCard('No location set yet. Tap the pencil to add one.'),
      ];
    }
    final points = places
        .map((place) => LatLng(place.latitude, place.longitude))
        .toList();
    return [
      RepaintBoundary(
        child: DuoSurface(
        radius: 20,
        child: SizedBox(
          height: 220,
          child: Stack(
            children: [
              Positioned.fill(
                child: FlutterMap(
            key: ValueKey(places.length),
            mapController: mapController,
            options: MapOptions(
              initialCenter: points.first,
              initialZoom: 15,
              initialCameraFit: points.length > 1
                  ? CameraFit.coordinates(
                      coordinates: points,
                      padding: const EdgeInsets.all(48),
                      maxZoom: 16,
                    )
                  : null,
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.drag |
                    InteractiveFlag.pinchZoom |
                    InteractiveFlag.doubleTapZoom,
              ),
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.outly',
              ),
              MarkerLayer(
                markers: [
                  for (var i = 0; i < points.length; i++)
                    Marker(
                      point: points[i],
                      width: 34,
                      height: 34,
                      child: Container(
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: context.brandColor,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                          boxShadow: const [
                            BoxShadow(blurRadius: 4, color: Colors.black26),
                          ],
                        ),
                        child: Text(
                          '${i + 1}',
                          style: TextStyle(
                            color: context.onBrand,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const RichAttributionWidget(
                attributions: [
                  TextSourceAttribution('OpenStreetMap contributors'),
                ],
              ),
            ],
          ),
              ),
              Positioned(
                top: 8,
                right: 8,
                child: Material(
                  color: Theme.of(context).colorScheme.surface,
                  elevation: 2,
                  shape: const CircleBorder(),
                  child: IconButton(
                    tooltip: 'Recenter map',
                    icon: const Icon(Icons.center_focus_strong_outlined),
                    onPressed: () => recenterMap(points),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      ),
      const SizedBox(height: 10),
      if (places.length >= 3)
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: optimizeRoute,
            icon: const Icon(Icons.route_outlined),
            label: const Text('Optimize route'),
          ),
        ),
      stopTimeline(places, points),
    ];
  }

  Widget stopTimeline(List<GalaLocation> places, List<LatLng> points) {
    final rows = <Widget>[];
    for (var i = 0; i < places.length; i++) {
      final newDay =
          gala.isMultiDay &&
          (i == 0 ||
              stopDay(places[i], gala.date) !=
                  stopDay(places[i - 1], gala.date));
      if (newDay) {
        rows.add(
          Padding(
            padding: EdgeInsets.only(bottom: 10, top: i == 0 ? 0 : 6),
            child: Align(
              alignment: Alignment.centerLeft,
              child: DuoTag(
                dayLabel(stopDay(places[i], gala.date), gala.date),
                color: context.accent,
              ),
            ),
          ),
        );
      }
      rows.add(stopRow(i, places, points));
    }
    return DuoCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 8, 6),
      child: Column(children: rows),
    );
  }

  Widget stopRow(int i, List<GalaLocation> places, List<LatLng> points) {
    final place = places[i];
    final accent = context.accent;
    final duo = context.duo;
    final last = i == places.length - 1;
    final time = place.time.isEmpty ? '' : timeLabel(place.time);
    final short = shortName(place.name);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => showStopActions(i, points),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Column(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: accent,
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    '${i + 1}',
                    style: duoText(
                      size: 16,
                      weight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                ),
                if (!last)
                  Expanded(
                    child: Container(
                      width: 3,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.25),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(top: 2, bottom: last ? 10 : 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (time.isNotEmpty)
                      Text(
                        time,
                        style: duoText(
                          size: 12.5,
                          weight: FontWeight.w900,
                          color: accent,
                          letterSpacing: 0.4,
                        ),
                      ),
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            short,
                            style: duoText(
                              size: 17,
                              weight: FontWeight.w800,
                              color: duo.text,
                              height: 1.2,
                            ),
                          ),
                        ),
                        if (i == gala.primaryIndex && places.length > 1)
                          Padding(
                            padding: const EdgeInsets.only(left: 6),
                            child: Icon(
                              Icons.star_rounded,
                              size: 18,
                              color: Duo.yellow,
                            ),
                          ),
                      ],
                    ),
                    if (short != place.name)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          place.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: duoText(
                            size: 13,
                            weight: FontWeight.w600,
                            color: duo.muted,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 4, left: 4),
              child: Icon(Icons.more_horiz_rounded, color: duo.muted),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> removeParticipant(Participant person) async {
    final paid = expensesPaidBy([gala], person.id);
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Remove ${person.name.isEmpty ? 'this person' : person.name}?'),
        content: Text(
          paid > 0
              ? 'They will come off this gala and its expenses. $paid expense'
                    '${paid == 1 ? '' : 's'} they paid will show as paid by you.'
              : 'They will come off this gala and any expenses split with them.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final updated = withoutParticipant(gala, person.id);
    if (await widget.onSave(updated) && mounted) {
      setState(() => gala = updated);
    }
  }

  Widget participantRow(Participant person, int index, {required bool last}) {
    final duo = context.duo;
    final tone = Duo.tones[index % Duo.tones.length];
    final isHost = person.id == hostId;
    final sub = isHost
        ? 'You'
        : person.hasApp
        ? 'Friend on Outly'
        : 'Not on Outly';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        border: last
            ? null
            : Border(bottom: BorderSide(color: duo.border, width: 2)),
      ),
      child: Row(
        children: [
          PersonAvatar(
            name: person.name,
            uid: person.uid,
            me: isHost,
            radius: 23,
            tone: tone,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  person.name.isEmpty ? 'Unnamed' : person.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: duoText(
                    size: 16.5,
                    weight: FontWeight.w800,
                    color: duo.text,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  sub,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: duoText(
                    size: 13,
                    weight: FontWeight.w600,
                    color: duo.muted,
                  ),
                ),
              ],
            ),
          ),
          if (isHost)
            DuoTag('Host', color: context.accent)
          else if (!widget.readOnly)
            IconButton(
              tooltip: 'Remove from this gala',
              icon: Icon(Icons.person_remove_outlined, color: duo.muted),
              onPressed: () => removeParticipant(person),
            ),
        ],
      ),
    );
  }

  List<Widget> participantWidgets(List<Participant> invited) {
    if (invited.isEmpty) {
      return const [MessageCard('No participants yet.')];
    }
    return [
      DuoCard(
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            for (var i = 0; i < invited.length; i++)
              participantRow(invited[i], i, last: i == invited.length - 1),
          ],
        ),
      ),
    ];
  }
}
