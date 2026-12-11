import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:gal/gal.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:share_plus/share_plus.dart';

import '../core/conflicts.dart';
import '../core/capture.dart';
import '../core/constants.dart';
import '../core/format.dart';
import '../core/links.dart';
import '../core/schedule.dart';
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
import '../widgets/duo_sheet.dart';
import '../widgets/duo_date_picker.dart';
import '../widgets/nearby_section.dart';
import '../services/avatar_directory.dart';
import '../services/people.dart';
import '../widgets/person_avatar.dart';
import '../widgets/add_people_sheet.dart';
import '../widgets/plan_card.dart';
import 'pin_picker_page.dart';

class GalaEditor extends StatefulWidget {
  const GalaEditor({
    super.key,
    this.gala,
    required this.people,
    required this.api,
  });
  final Gala? gala;
  final List<Participant> people;
  final ApiService api;
  @override
  State<GalaEditor> createState() => _GalaEditorState();
}

class _GalaEditorState extends State<GalaEditor> {
  late final TextEditingController name, location, plan, tagInput;
  late DateTime date;

  DateTime? endDate;
  double lat = 0, lon = 0;
  List<LocationSuggestion> suggestions = [];
  final locations = <GalaLocation>[];
  int activeLocation = 0;
  final tags = <String>[];
  Timer? suggestionTimer;
  final planBoundaryKey = GlobalKey();
  final scroll = ScrollController();
  final selected = <String>{};
  late List<Participant> peopleList;
  bool busy = false;
  bool saving = false;

  WeatherInfo? weather;
  String weatherText = '';
  int weatherCode = -1;
  String? weatherNote;
  bool weatherBusy = false;
  int weatherRequest = 0;

  String thumbnail = '';
  int planColor = 0;
  int planStyle = 0;

  @override
  void initState() {
    super.initState();
    AvatarDirectory.instance.start();
    final gala = widget.gala;
    name = TextEditingController(text: gala?.name);
    location = TextEditingController(text: gala?.location);
    plan = TextEditingController(text: gala?.plan);
    tagInput = TextEditingController();
    date = gala?.date ?? DateTime.now().add(const Duration(days: 1));
    endDate = gala?.endDate;
    lat = gala?.latitude ?? 0;
    lon = gala?.longitude ?? 0;
    weatherText = gala?.weather ?? '';
    weatherCode = gala?.weatherCode ?? -1;
    thumbnail = gala?.thumbnail ?? '';
    planColor = gala?.planColor ?? 0;
    planStyle = gala?.planStyle ?? 0;
    locations.addAll(sortStops(gala?.locations ?? const [], date));
    if (locations.isEmpty && lat != 0 && lon != 0) {
      locations.add(
        GalaLocation(name: gala?.location ?? '', latitude: lat, longitude: lon),
      );
    }
    if (locations.isNotEmpty) {
      final saved = locations.indexWhere(
        (stop) =>
            (stop.latitude - lat).abs() < 0.0001 &&
            (stop.longitude - lon).abs() < 0.0001,
      );
      activeLocation = saved < 0 ? 0 : saved;
      lat = locations[activeLocation].latitude;
      lon = locations[activeLocation].longitude;
      if (location.text.trim().isEmpty) {
        location.text = locations[activeLocation].name;
      }
    }
    tags.addAll(gala?.tags ?? const []);
    selected.addAll(gala?.participantIds ?? []);
    peopleList = [...widget.people];
    loadMyName().then((_) {
      if (mounted) setState(() {});
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) loadWeather();
    });
  }

  Timer? _previewTimer;

  void refreshPreviewSoon() {
    _previewTimer?.cancel();
    _previewTimer = Timer(const Duration(milliseconds: 300), () {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _previewTimer?.cancel();
    scroll.dispose();
    name.dispose();
    location.dispose();
    plan.dispose();
    tagInput.dispose();
    suggestionTimer?.cancel();
    super.dispose();
  }

  Future<void> addParticipantDirectly() async {
    final picked = await showAddPeopleSheet(context, people: peopleList);
    if (picked == null || picked.isEmpty) return;
    for (final result in picked) {
      final index = peopleList.indexWhere((person) => person.id == result.id);
      if (index == -1) {
        peopleList.add(result);
      } else {
        peopleList[index] = result;
      }
    }
    await LocalStore().saveParticipants(peopleList);
    setState(() {
      selected.addAll(picked.map((person) => person.id));
    });
  }

  final deletedPeople = <String>{};

  Future<bool> confirmDeletePerson(Participant person) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Delete ${person.name.isEmpty ? 'this person' : person.name}?'),
        content: const Text(
          'They will be removed from every gala participant list on this phone, '
          'and any expenses split with them.',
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
    return ok == true;
  }

  Future<void> deletePerson(Participant person) async {
    setState(() {
      deletedPeople.add(person.id);
      peopleList.removeWhere((p) => p.id == person.id);
      selected.remove(person.id);
    });
    await deleteParticipantEverywhere(LocalStore(), person);
  }

  List<String> get guestNames => [
    myName,
    for (final person in peopleList)
      if (selected.contains(person.id) && person.name.trim().isNotEmpty)
        person.name.trim(),
  ];

  List<int?> get guestColors => [
    AvatarDirectory.instance.mine,
    for (final person in peopleList)
      if (selected.contains(person.id) && person.name.trim().isNotEmpty)
        AvatarDirectory.instance.friend(person.uid),
  ];

  int get dayCount {
    final end = endDate;
    if (end == null) return 1;
    final days = DateTime.utc(end.year, end.month, end.day)
            .difference(DateTime.utc(date.year, date.month, date.day))
            .inDays +
        1;
    return days < 1 ? 1 : days;
  }

  bool get multiDay => dayCount > 1;

  Future<void> pickDates() async {
    final start = DateTime(date.year, date.month, date.day);
    final end = endDate == null || endDate!.isBefore(start) ? start : endDate!;
    final picked = await showDuoDateRange(
      context,
      initial: DateTimeRange(start: start, end: end),
      first: DateTime.now().subtract(const Duration(days: 365)),
      last: DateTime.now().add(const Duration(days: 730)),
    );
    if (picked == null) return;
    final oldStart = date;
    setState(() {
      date = picked.start;
      endDate = sameDay(picked.start, picked.end) ? null : picked.end;
      for (var i = 0; i < locations.length; i++) {
        final day = stopDay(locations[i], oldStart);
        final newDay = day >= dayCount ? dayCount - 1 : day;
        locations[i] = locations[i].copyWith(
          date: newDay == 0 ? '' : ymd(addDays(date, newDay)),
        );
      }
      resort(locations.isEmpty ? null : locations[activeLocation]);
    });
    loadWeather();
  }

  void resort(GalaLocation? focus) {
    final sorted = sortStops(locations, date);
    locations
      ..clear()
      ..addAll(sorted);
    final index = focus == null
        ? -1
        : locations.indexWhere((stop) => identical(stop, focus));
    activeLocation = index < 0 ? 0 : index;
  }

  void updateStop(int index, GalaLocation updated) {
    setState(() {
      final focus = index == activeLocation
          ? updated
          : (activeLocation < locations.length
                ? locations[activeLocation]
                : null);
      locations[index] = updated;
      resort(focus);
    });
  }

  Future<void> loadWeather() async {
    final request = ++weatherRequest;
    if (lat == 0 || lon == 0) {
      setState(() {
        weather = null;
        weatherText = '';
        weatherCode = -1;
        weatherNote = 'Add a location to see the forecast.';
        weatherBusy = false;
      });
      return;
    }
    setState(() {
      weatherBusy = true;
      weatherNote = null;
    });
    try {
      final result = await widget.api.fetchWeather(lat, lon, date);
      if (!mounted || request != weatherRequest) return;
      setState(() {
        weather = result;
        weatherText = result?.summary ?? '';
        weatherCode = result?.code ?? -1;
        weatherNote = result == null
            ? 'Forecasts reach 16 days ahead. Check back closer to the date.'
            : null;
        weatherBusy = false;
      });
    } catch (_) {
      if (!mounted || request != weatherRequest) return;
      setState(() {
        weatherBusy = false;
        weatherNote = 'Weather unavailable right now. Tap refresh to retry.';
      });
    }
  }

  Future<void> geocode() async {
    final query = location.text.trim();
    if (query.isEmpty) return;
    setState(() => busy = true);
    try {
      final results = await widget.api.searchLocations(query);
      if (!mounted) return;
      if (results.isNotEmpty) {
        addLocation(
          results.first.name,
          results.first.latitude,
          results.first.longitude,
          website: results.first.website,
        );
      }
      setState(() {
        suggestions = results;
        busy = false;
      });
      if (results.isEmpty) message('Location not found.');
    } catch (e) {
      if (!mounted) return;
      setState(() => busy = false);
      message('Location search failed: $e');
    }
  }

  int stopIndexFor(String name, double latitude, double longitude) {
    final wanted = name.trim().toLowerCase();
    return locations.indexWhere((item) {
      final dLat = (item.latitude - latitude).abs();
      final dLon = (item.longitude - longitude).abs();
      if (dLat < 0.00003 && dLon < 0.00003) return true;
      return item.name.trim().toLowerCase() == wanted &&
          dLat < 0.0005 &&
          dLon < 0.0005;
    });
  }

  void keepScrollPosition(VoidCallback change) {
    final position = scroll.hasClients ? scroll.position : null;
    final offset = position?.pixels ?? 0;
    final extent = position?.maxScrollExtent ?? 0;
    change();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !scroll.hasClients) return;
      final delta = scroll.position.maxScrollExtent - extent;
      if (delta == 0) return;
      scroll.jumpTo(
        (offset + delta).clamp(
          scroll.position.minScrollExtent,
          scroll.position.maxScrollExtent,
        ),
      );
    });
  }

  void addLocation(
    String name,
    double latitude,
    double longitude, {
    bool local = false,
    bool keepAnchor = false,
    String website = '',
  }) {
    if (latitude == 0 ||
        longitude == 0 ||
        stopIndexFor(name, latitude, longitude) >= 0) {
      return;
    }
    final hadStops = locations.isNotEmpty;
    setState(() {
      final previous = hadStops && activeLocation < locations.length
          ? locations[activeLocation]
          : null;
      final stop = GalaLocation(
        name: name,
        latitude: latitude,
        longitude: longitude,
        local: local,
        date: previous?.date ?? '',
        website: website,
      );
      locations.add(stop);
      resort(previous ?? stop);
      if (!keepAnchor) location.clear();
      if (previous == null) {
        lat = latitude;
        lon = longitude;
      }
    });
    if (!hadStops) loadWeather();
  }

  void selectLocation(int index) {
    final selectedLocation = locations[index];
    setState(() {
      activeLocation = index;
      location.text = selectedLocation.name;
      lat = selectedLocation.latitude;
      lon = selectedLocation.longitude;
    });
    loadWeather();
  }

  void removeLocation(int index) {
    final wasPrimary = index == activeLocation;
    final keep = !wasPrimary && activeLocation < locations.length
        ? locations[activeLocation]
        : null;
    setState(() {
      locations.removeAt(index);
      if (locations.isEmpty) {
        activeLocation = 0;
        lat = 0;
        lon = 0;
        location.clear();
        return;
      }
      if (keep != null) {
        activeLocation = locations.indexWhere((stop) => identical(stop, keep));
        if (activeLocation < 0) activeLocation = 0;
      } else {
        activeLocation = 0;
      }
      final primary = locations[activeLocation];
      location.text = primary.name;
      lat = primary.latitude;
      lon = primary.longitude;
    });
    if (wasPrimary) loadWeather();
  }

  Future<void> showStopActions(int index) async {
    final place = locations[index];
    final isPrimary = index == activeLocation;
    final action = await showDuoActionSheet<String>(
      context,
      title: shortName(place.name),
      actions: [
        if (!isPrimary)
          const DuoSheetAction(
            icon: Icons.star_rounded,
            label: 'Make primary',
            subtitle: 'Weather & nearby',
            value: 'primary',
            color: Duo.yellow,
          ),
        DuoSheetAction(
          icon: Icons.access_time_rounded,
          label: multiDay ? 'Set time and day' : 'Set time',
          value: 'when',
          color: Duo.orange,
        ),
        const DuoSheetAction(
          icon: Icons.public_rounded,
          label: 'View on website',
          value: 'web',
          color: Duo.purple,
        ),
        const DuoSheetAction(
          icon: Icons.edit_rounded,
          label: 'Rename',
          value: 'rename',
          color: Duo.blue,
        ),
        const DuoSheetAction(
          icon: Icons.delete_rounded,
          label: 'Remove',
          value: 'remove',
          danger: true,
        ),
      ],
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'primary':
        selectLocation(index);
      case 'when':
        await editWhen(index);
      case 'web':
        await openPlacePage(
          context,
          api: widget.api,
          name: place.name,
          latitude: place.latitude,
          longitude: place.longitude,
          website: place.website,
        );
      case 'rename':
        await renameLocation(index);
      case 'remove':
        removeLocation(index);
    }
  }

  Future<void> renameLocation(int index) async {
    final old = locations[index];
    final controller = TextEditingController(text: old.name);
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Rename location'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (result == null || result.isEmpty || !mounted) return;
    setState(() {
      locations[index] = old.copyWith(name: result);
      if (location.text == old.name) location.text = result;
    });
  }

  Future<void> editWhen(int index) async {
    final old = locations[index];
    var time = parseTime(old.time);
    var day = stopDay(old, date);
    if (day >= dayCount) day = dayCount - 1;

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: Text(shortName(old.name), maxLines: 2),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (multiDay) ...[
                  DropdownButtonFormField<int>(
                    initialValue: day,
                    decoration: const InputDecoration(
                      labelText: 'Day',
                      prefixIcon: Icon(Icons.event_outlined),
                    ),
                    items: [
                      for (var i = 0; i < dayCount; i++)
                        DropdownMenuItem(value: i, child: Text(dayLabel(i, date))),
                    ],
                    onChanged: (value) => setLocal(() => day = value ?? day),
                  ),
                  const SizedBox(height: 12),
                ],
                InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () async {
                    final picked = await showTimePicker(
                      context: context,
                      initialTime:
                          time ?? const TimeOfDay(hour: 18, minute: 0),
                      helpText: 'SELECT TIME',
                      builder: (pickerContext, child) => MediaQuery(
                        data: MediaQuery.of(pickerContext).copyWith(
                          alwaysUse24HourFormat: false,
                        ),
                        child: child ?? const SizedBox.shrink(),
                      ),
                    );
                    if (picked != null) setLocal(() => time = picked);
                  },
                  child: InputDecorator(
                    decoration: InputDecoration(
                      labelText: 'Time',
                      prefixIcon: const Icon(Icons.access_time),
                      suffixIcon: time == null
                          ? null
                          : IconButton(
                              tooltip: 'Clear time',
                              icon: const Icon(Icons.close),
                              onPressed: () => setLocal(() => time = null),
                            ),
                    ),
                    child: Text(
                      time == null
                          ? 'No time set'
                          : timeLabel(formatTime(time!)),
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (saved != true || !mounted) return;
    updateStop(
      index,
      old.copyWith(
        time: time == null ? '' : formatTime(time!),
        date: day == 0 ? '' : ymd(addDays(date, day)),
      ),
    );
  }

  Future<void> openPinMap() async {
    final picked = await Navigator.push<GalaLocation>(
      context,
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) =>
            PinPickerPage(existing: List.of(locations), api: widget.api),
      ),
    );
    if (picked != null) {
      addLocation(picked.name, picked.latitude, picked.longitude);
    }
  }

  bool hasTag(String tag) =>
      tags.any((item) => item.toLowerCase() == tag.toLowerCase());

  void toggleTag(String tag) {
    setState(() {
      if (hasTag(tag)) {
        tags.removeWhere((item) => item.toLowerCase() == tag.toLowerCase());
      } else if (tags.length < 12) {
        tags.add(tag);
      }
    });
  }

  void addTag() {
    setState(() {
      for (final raw in tagInput.text.split(',')) {
        var tag = raw.trim().replaceAll(RegExp(r'^#+'), '').trim();
        if (tag.isEmpty) continue;
        if (tag.length > 24) tag = tag.substring(0, 24);
        if (tags.length >= 12) break;
        if (hasTag(tag)) continue;
        tags.add(tag);
      }
      tagInput.clear();
    });
  }

  Future<void> exportPlan() async {
    try {
      final bytes = await capturePng(planBoundaryKey, width: 1080);
      if (bytes == null) {
        message('Unable to create the plan image.');
        return;
      }
      await SharePlus.instance.share(
        ShareParams(
          text: 'Outly plan: ${name.text.trim()}',
          files: [
            XFile.fromData(
              bytes,
              mimeType: 'image/png',
              name: planFileName(name.text),
            ),
          ],
        ),
      );
    } on Exception {
      message('Unable to export the plan image.');
    }
  }

  Future<void> downloadPlan() async {
    try {
      final bytes = await capturePng(planBoundaryKey, width: 1080);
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

  Future<void> save({bool draft = false}) async {
    if (name.text.trim().isEmpty) {
      message('Give your gala a name first.');
      return;
    }
    final clashes = findConflicts(date, endDate, excludeId: widget.gala?.id);
    final go = await confirmConflicts(
      context,
      clashes,
      title: 'This day is already booked',
      proceedLabel: 'Save anyway',
      cancelLabel: 'Change date',
    );
    if (!go || !mounted) return;
    setState(() => saving = true);
    var thumb = thumbnail;
    try {
      final bytes = await capturePng(planBoundaryKey, width: 320);
      if (bytes != null) thumb = base64Encode(bytes);
    } on Exception {
    }
    if (!mounted) return;
    var result = Gala(
        id: widget.gala?.id,
        name: name.text.trim(),
        date: date,
        endDate: endDate,
        location: location.text.trim(),
        locations: sortStops(locations, date),
        latitude: lat,
        longitude: lon,
        status: draft ? 'Planning' : 'Upcoming',
        plan: plan.text.trim(),
        tags: tags.toList(),
        weather: weatherText,
        weatherCode: weatherCode,
        thumbnail: thumb,
        planColor: planColor,
        planStyle: planStyle,
        participantIds: selected.toList(),
        expenses: widget.gala?.expenses ?? const [],
        createdAtMs: widget.gala?.createdAtMs,
      );
    for (final id in deletedPeople) {
      result = withoutParticipant(result, id);
    }
    Navigator.pop(context, result);
  }

  void message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context);
    final duo = context.duo;
    OutlineInputBorder edge(Color color) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: color, width: 2),
    );
    return Theme(
      data: base.copyWith(
        textTheme: GoogleFonts.nunitoTextTheme(base.textTheme),
        inputDecorationTheme: base.inputDecorationTheme.copyWith(
          filled: true,
          fillColor: duo.dark ? duo.card : const Color(0xFFF7F7F7),
          border: edge(duo.border),
          enabledBorder: edge(duo.border),
          focusedBorder: edge(context.brandColor),
        ),
        cardTheme: base.cardTheme.copyWith(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: duo.border, width: 2),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            textStyle: duoText(size: 15, weight: FontWeight.w900),
          ),
        ),
      ),
      child: Builder(builder: editor),
    );
  }

  Widget personRow(
    String name,
    String note,
    bool on,
    VoidCallback? onTap, {
    bool me = false,
    String uid = '',
    Color tone = Duo.blue,
    VoidCallback? onDelete,
  }) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: DuoCard(
          onTap: onTap,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              PersonAvatar(name: name, uid: uid, me: me, radius: 20, tone: tone),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, style: duoText(size: 16, weight: FontWeight.w900)),
                    Text(note, style: duoText(size: 13)),
                  ],
                ),
              ),
              if (onDelete != null)
                IconButton(
                  tooltip: 'Delete',
                  icon: const Icon(Icons.delete_rounded, color: Duo.red),
                  onPressed: onDelete,
                ),
              Icon(
                on ? Icons.check_circle_rounded : Icons.circle_outlined,
                color: on ? Duo.green : Colors.grey,
                size: 28,
              ),
            ],
          ),
        ),
      );

  Widget editor(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.gala == null ? 'New gala' : 'Edit gala'),
      actions: [
        if (widget.gala == null || widget.gala!.savedStatus == 'Planning')
          TextButton(
            onPressed: saving ? null : () => save(draft: true),
            child: const Text('Save draft'),
          ),
        Padding(
          padding: const EdgeInsets.only(right: 12),
          child: Center(
            child: DuoButton(
              label: saving ? 'Saving' : 'Save',
              dense: true,
              onPressed: () {
                if (!saving) save();
              },
            ),
          ),
        ),
      ],
    ),
    body: SafeArea(
      top: false,
      child: SingleChildScrollView(
      controller: scroll,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          section('Gala details', [
            TextField(
              controller: name,
              onChanged: (_) => refreshPreviewSoon(),
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Gala name',
                prefixIcon: Icon(Icons.celebration_outlined),
              ),
            ),
            const SizedBox(height: 12),
            InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: pickDates,
              child: InputDecorator(
                decoration: InputDecoration(
                  labelText: multiDay ? 'Dates · $dayCount days' : 'Date',
                  prefixIcon: const Icon(Icons.calendar_today_outlined),
                  suffixIcon: const Icon(Icons.edit_calendar_outlined),
                ),
                child: Text(dateRangeText(date, endDate)),
              ),
            ),
            ValueListenableBuilder<List<ScheduleEntry>>(
              valueListenable: scheduleBook,
              builder: (context, book, _) {
                final clashes = findConflicts(
                  date,
                  endDate,
                  excludeId: widget.gala?.id,
                  from: book,
                );
                if (clashes.isEmpty) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: ConflictBanner(clashes, prefix: 'Already booked:'),
                );
              },
            ),
          ]),
          section('Type of outing', [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ...suggestedTags.map(
                  (tag) => DuoChoice(
                    label: tag,
                    dense: true,
                    selected: hasTag(tag),
                    onTap: () => toggleTag(tag),
                  ),
                ),
                ...tags
                    .where(
                      (tag) => !suggestedTags.any(
                        (item) => item.toLowerCase() == tag.toLowerCase(),
                      ),
                    )
                    .map(
                      (tag) => DuoChoice(
                        label: '$tag  ✕',
                        dense: true,
                        selected: true,
                        onTap: () => setState(() => tags.remove(tag)),
                      ),
                    ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: tagInput,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => addTag(),
                    decoration: const InputDecoration(
                      labelText: 'Add your own',
                      hintText: 'e.g. Bar crawl, Picnic',
                      prefixIcon: Icon(Icons.sell_outlined),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: addTag,
                  icon: const Icon(Icons.add),
                  tooltip: 'Add tag',
                ),
              ],
            ),
          ]),
          section('Locations', [
            TextField(
              controller: location,
              decoration: InputDecoration(
                labelText: 'Meeting location',
                prefixIcon: const Icon(Icons.location_on_outlined),
                suffixIcon: IconButton(
                  onPressed: busy ? null : geocode,
                  icon: const Icon(Icons.search),
                ),
              ),
              onChanged: (value) {
                suggestionTimer?.cancel();
                if (value.trim().length < 3) {
                  setState(() => suggestions = []);
                  return;
                }
                suggestionTimer = Timer(
                  const Duration(milliseconds: 800),
                  () async {
                    try {
                      final results = await widget.api.searchLocations(
                        value.trim(),
                      );
                      if (mounted && location.text.trim() == value.trim()) {
                        setState(() => suggestions = results);
                      }
                    } on Exception {
                      if (mounted) {
                        setState(() => suggestions = []);
                      }
                    }
                  },
                );
              },
            ),
            if (suggestions.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Card(
                  child: Column(
                    children: suggestions
                        .map(
                          (suggestion) => ListTile(
                            dense: true,
                            leading: Icon(
                              Icons.location_on_outlined,
                              color: context.brandColor,
                            ),
                            title: Text(
                              suggestion.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            onTap: () {
                              addLocation(
                                suggestion.name,
                                suggestion.latitude,
                                suggestion.longitude,
                                website: suggestion.website,
                              );
                              setState(() => suggestions = []);
                            },
                          ),
                        )
                        .toList(),
                  ),
                ),
              ),
            const SizedBox(height: 10),
            if (locations.isNotEmpty)
              Card(
                color: context.soft,
                child: Column(
                  children: locations.asMap().entries.map((entry) {
                    final index = entry.key;
                    final place = entry.value;
                    final primary = activeLocation == index;
                    return ListTile(
                      dense: true,
                      leading: CircleAvatar(
                        backgroundColor: context.brandColor,
                        foregroundColor: context.onBrand,
                        child: Text('${index + 1}'),
                      ),
                      title: Row(
                        children: [
                          Flexible(
                            child: Text(
                              place.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (primary)
                            Padding(
                              padding: const EdgeInsets.only(left: 6),
                              child: Icon(
                                Icons.star_rounded,
                                size: 16,
                                color: context.brandColor,
                              ),
                            ),
                        ],
                      ),
                      subtitle: Text(
                        [
                          if (primary) 'Primary',
                          if (multiDay) dayLabel(stopDay(place, date), date),
                          place.time.isEmpty
                              ? 'No time set'
                              : timeLabel(place.time),
                        ].join(' · '),
                      ),
                      trailing: Icon(Icons.more_horiz, color: context.muted),
                      onTap: () => showStopActions(index),
                    );
                  }).toList(),
                ),
              ),
            const SizedBox(height: 10),
            DuoButton(
              label: 'Pin on map',
              icon: Icons.pin_drop_rounded,
              kind: DuoButtonKind.secondary,
              expand: true,
              onPressed: openPinMap,
            ),
            if (busy) const LinearProgressIndicator(),
          ]),
          section('Weather', [weatherCard()]),
          section('Nearby local spots', [
            NearbySection(
              api: widget.api,
              places: locations,
              primaryIndex: activeLocation,
              onAdd: (place) => keepScrollPosition(
                () => addLocation(
                  place.name,
                  place.latitude,
                  place.longitude,
                  local: !place.isChain,
                  keepAnchor: true,
                  website: place.website,
                ),
              ),
              onRemove: (place) {
                final index = stopIndexFor(place.name, place.latitude, place.longitude);
                if (index >= 0) keepScrollPosition(() => removeLocation(index));
              },
              isAdded: (place) =>
                  stopIndexFor(place.name, place.latitude, place.longitude) >= 0,
            ),
          ], icon: Icons.storefront_outlined),
          section('Plan', [
            TextField(
              controller: plan,
              minLines: 3,
              maxLines: 5,
              onChanged: (_) => refreshPreviewSoon(),
              decoration: const InputDecoration(
                labelText: 'What is the plan?',
                alignLabelWithHint: true,
              ),
            ),
          ]),
          section('Participants', [
            DuoButton(
              label: 'Add participants',
              icon: Icons.person_add_alt_1_rounded,
              kind: DuoButtonKind.secondary,
              expand: true,
              onPressed: addParticipantDirectly,
            ),
            const SizedBox(height: 10),
            personRow('$myName (you)', 'Host', true, null, me: true),
            for (final person in peopleList)
              personRow(
                  person.name.isEmpty ? 'Unnamed' : person.name,
                  person.hasApp ? 'Friend on Outly' : 'Not on Outly',
                  selected.contains(person.id),
                  () => setState(
                    () => selected.contains(person.id)
                        ? selected.remove(person.id)
                        : selected.add(person.id),
                  ),
                  uid: person.uid,
                  tone: Duo.tones[
                      (peopleList.indexOf(person) + 1) % Duo.tones.length],
                  onDelete: () async {
                    if (await confirmDeletePerson(person)) {
                      await deletePerson(person);
                    }
                  },
                ),
          ]),
          section('Plan image', [
            ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: RepaintBoundary(
                key: planBoundaryKey,
                child: ListenableBuilder(
                  listenable: AvatarDirectory.instance,
                  builder: (context, _) => PlanCard(
                    name: name.text,
                    date: date,
                    endDate: endDate,
                    guests: guestNames,
                    guestColors: guestColors,
                    locations: locations,
                    tags: tags,
                    plan: plan.text,
                    weatherText: weatherText,
                    weatherCode: weatherCode,
                    background: planColor,
                    style: planStyle,
                    status: effectiveStatus('Upcoming', endDate ?? date),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            PlanDesignPicker(
              value: planStyle,
              color: planColor,
              onChanged: (value) => setState(() => planStyle = value),
            ),
            const SizedBox(height: 12),
            PlanBackgroundPicker(
              value: planColor,
              onChanged: (value) => setState(() => planColor = value),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: exportPlan,
                    icon: const Icon(Icons.share_outlined),
                    label: const Text('Share image'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: downloadPlan,
                    icon: const Icon(Icons.download_outlined),
                    label: const Text('Download'),
                  ),
                ),
              ],
            ),
          ]),
        ],
      ),
    ),
    ),
  );

  Widget weatherCard() {
    final forecast = weather;
    final place = activeLocation < locations.length
        ? locations[activeLocation].name
        : '';
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 6, 12),
        child: Row(
          children: [
            Icon(
              forecast?.icon ?? Icons.cloud_outlined,
              color: context.brandColor,
              size: 32,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: weatherBusy
                  ? const Text('Checking the forecast…')
                  : forecast != null
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          forecast.label,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        Text(
                          forecast.rainText == null
                              ? forecast.range
                              : '${forecast.range} · ${forecast.rainText}',
                        ),
                        if (place.isNotEmpty)
                          Text(
                            'For ${shortName(place)} on ${dateText(date)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: context.muted, fontSize: 12),
                          ),
                      ],
                    )
                  : Text(
                      weatherNote ??
                          (weatherText.isEmpty
                              ? 'No forecast yet.'
                              : weatherText),
                      style: TextStyle(color: context.muted),
                    ),
            ),
            IconButton(
              tooltip: 'Refresh weather',
              onPressed: weatherBusy ? null : loadWeather,
              icon: Icon(Icons.refresh, color: context.brandColor),
            ),
          ],
        ),
      ),
    );
  }
}
