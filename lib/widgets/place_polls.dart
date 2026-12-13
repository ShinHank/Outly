import 'dart:async';

import 'package:flutter/material.dart';

import '../core/format.dart';
import '../models/cloud_models.dart';
import '../models/gala.dart';
import '../models/location.dart';
import '../services/api_service.dart';
import '../services/cloud.dart';
import '../theme/app_theme.dart';
import 'duo.dart';

const _tooClose = 0.0005;

List<DateTime> _daysOf(Gala gala) => [
  for (var i = 0; i < gala.dayCount; i++) addDays(gala.startDay, i),
];

String _dayLabel(String day) {
  final parsed = DateTime.tryParse(day);
  return parsed == null ? day : shortDate(parsed);
}

Future<void> openStartPoll(BuildContext context, SharedGala group) async {
  final messenger = ScaffoldMessenger.of(context);
  if (!group.pollsOpen) {
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          'Proposing a place unlocks when ${SharedGala.pollMinPeople} people '
          'are in the plan. Right now there ${group.members.length == 1 ? 'is' : 'are'} '
          '${group.members.length}.',
        ),
      ),
    );
    return;
  }
  if (!group.canPost(Cloud.instance.uid)) {
    messenger.showSnackBar(
      const SnackBar(content: Text('View-only people can’t propose places.')),
    );
    return;
  }
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _StartPollSheet(group: group),
  );
}

class _StartPollSheet extends StatefulWidget {
  const _StartPollSheet({required this.group});
  final SharedGala group;
  @override
  State<_StartPollSheet> createState() => _StartPollSheetState();
}

class _StartPollSheetState extends State<_StartPollSheet> {
  final query = TextEditingController();
  final api = ApiService();
  List<LocationSuggestion> results = [];
  bool searching = false;
  bool saving = false;
  String? note;
  late final Gala gala = widget.group.toGala();
  late String day = gala.isMultiDay ? ymd(gala.startDay) : '';

  @override
  void dispose() {
    query.dispose();
    super.dispose();
  }

  Future<void> search() async {
    final text = query.text.trim();
    if (text.isEmpty || searching) return;
    FocusScope.of(context).unfocus();
    setState(() {
      searching = true;
      note = null;
    });
    try {
      final found = await api.searchLocations(text);
      if (!mounted) return;
      setState(() {
        results = found;
        note = found.isEmpty ? 'No places found. Try another name.' : null;
      });
    } catch (_) {
      if (mounted) {
        setState(() => note = 'Search failed. Check your connection and retry.');
      }
    } finally {
      if (mounted) setState(() => searching = false);
    }
  }

  bool near(double lat, double lon, double otherLat, double otherLon) =>
      (lat - otherLat).abs() < _tooClose && (lon - otherLon).abs() < _tooClose;

  Future<void> pick(LocationSuggestion place) async {
    if (saving) return;
    final galaId = widget.group.id;
    final inPlan = gala.places.any(
      (s) => near(s.latitude, s.longitude, place.latitude, place.longitude),
    );
    if (inPlan) {
      setState(() => note = 'That place is already in the plan.');
      return;
    }
    setState(() {
      saving = true;
      note = null;
    });
    try {
      final open = await Cloud.instance.placePolls(galaId).first;
      if (open.any(
        (p) => near(p.latitude, p.longitude, place.latitude, place.longitude),
      )) {
        if (mounted) {
          setState(() => note = 'That place was already proposed.');
        }
        return;
      }
      await Cloud.instance.startPlacePoll(
        galaId,
        name: place.name,
        latitude: place.latitude,
        longitude: place.longitude,
        website: place.website,
        day: day,
      );
      try {
        await Cloud.instance.sendMessage(
          galaId,
          '📍 I proposed ${shortName(place.name)}'
          '${day.isEmpty ? '' : ' on ${_dayLabel(day)}'}. '
          'Tap I’m in or I’m out at the top of the chat!',
        );
      } catch (_) {}
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => note = Cloud.friendlyAuthError(e));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final group = widget.group;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        16 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Propose a place',
            style: duoText(size: 20, weight: FontWeight.w900),
          ),
          const SizedBox(height: 4),
          Text(
            'You’re in automatically. The place is added to the plan once '
            '${group.votesNeeded} of ${group.voters.length} people say '
            'I’m in (${(SharedGala.pollShare * 100).round()}%).',
            style: TextStyle(color: context.muted, fontSize: 13),
          ),
          if (gala.isMultiDay) ...[
            const SizedBox(height: 12),
            Text('Which day is it for?', style: duoText(weight: FontWeight.w800)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final d in _daysOf(gala))
                  DuoChoice(
                    label: shortDate(d),
                    dense: true,
                    selected: day == ymd(d),
                    onTap: () => setState(() => day = ymd(d)),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: query,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => search(),
                  style: duoFieldStyle(context),
                  decoration: duoInput(context, label: 'Search a place'),
                ),
              ),
              const SizedBox(width: 8),
              Tooltip(
                message: 'Search',
                child: DuoSurface(
                  color: context.brandColor,
                  borderColor: context.brandColor,
                  lipColor: duoShade(context.brandColor),
                  padding: const EdgeInsets.all(13),
                  onTap: search,
                  child: searching
                      ? const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(
                            strokeWidth: 3,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.search_rounded, color: Colors.white),
                ),
              ),
            ],
          ),
          if (note != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(note!, style: TextStyle(color: context.muted)),
            ),
          const SizedBox(height: 8),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final place in results)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      Icons.place_rounded,
                      color: context.brandColor,
                    ),
                    title: Text(
                      shortName(place.name),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: duoText(weight: FontWeight.w800),
                    ),
                    subtitle: Text(
                      place.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: context.muted, fontSize: 12),
                    ),
                    trailing: saving
                        ? null
                        : Icon(Icons.add_location_alt_rounded, color: context.muted),
                    onTap: saving ? null : () => pick(place),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class PlacePollsPanel extends StatefulWidget {
  const PlacePollsPanel({super.key, required this.group});
  final SharedGala group;
  @override
  State<PlacePollsPanel> createState() => _PlacePollsPanelState();
}

class _PlacePollsPanelState extends State<PlacePollsPanel> {
  StreamSubscription<List<PlacePoll>>? sub;
  List<PlacePoll> polls = const [];
  bool expanded = true;
  final tried = <String>{};

  @override
  void initState() {
    super.initState();
    sub = Cloud.instance
        .placePolls(widget.group.id)
        .listen(
          (list) {
            if (!mounted) return;
            setState(() => polls = list);
            addWinners();
          },
          onError: (Object e) {
            debugPrint('[Outly Polls] stream: $e');
            if (!mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'Could not load proposed places. ${Cloud.friendlyAuthError(e)}',
                ),
              ),
            );
          },
        );
  }

  @override
  void didUpdateWidget(PlacePollsPanel old) {
    super.didUpdateWidget(old);
    addWinners();
  }

  @override
  void dispose() {
    sub?.cancel();
    super.dispose();
  }

  Future<void> addWinners() async {
    final group = widget.group;
    for (final p in polls) {
      if (!group.isApproved(p) || !tried.add(p.id)) continue;
      try {
        final day = p.day;
        final added = await Cloud.instance.applyPlacePoll(group.id, p.id);
        if (added) {
          try {
            await Cloud.instance.sendMessage(
              group.id,
              '✅ ${shortName(p.name)} is happening! ${group.yesVotes(p)} '
              'of ${group.voters.length} people are in and it was added to the plan'
              '${group.toGala().isMultiDay && day.isNotEmpty ? ' for ${_dayLabel(day)}' : ''}.',
            );
          } catch (_) {}
        }
      } catch (e) {
        tried.remove(p.id);
        debugPrint('[Outly Polls] could not add ${p.id}: $e');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Could not add ${shortName(p.name)} to the plan. '
                '${Cloud.friendlyAuthError(e)}',
              ),
            ),
          );
        }
        break;
      }
    }
  }

  Future<void> vote(PlacePoll p, bool yes) async {
    try {
      await Cloud.instance.castPollVote(widget.group.id, p.id, yes);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(Cloud.friendlyAuthError(e))));
      }
    }
  }

  Future<void> remove(PlacePoll p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Remove this proposal?'),
        content: Text('The proposal for ${shortName(p.name)} will be deleted.'),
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
    try {
      await Cloud.instance.removePlacePoll(widget.group.id, p.id);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (polls.isEmpty) return const SizedBox.shrink();
    final group = widget.group;
    final me = Cloud.instance.uid;
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Container(
      decoration: BoxDecoration(
        color: context.soft.withValues(alpha: 0.5),
        border: Border(bottom: BorderSide(color: context.duo.border, width: 2)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            onTap: () => setState(() => expanded = !expanded),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
              child: Row(
                children: [
                  Icon(Icons.add_location_alt_rounded, color: context.brandColor),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      polls.length == 1 ? 'Proposed place' : 'Proposed places (${polls.length})',
                      style: duoText(size: 15, weight: FontWeight.w900),
                    ),
                  ),
                  Icon(
                    expanded
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    color: context.muted,
                  ),
                ],
              ),
            ),
          ),
          if (expanded && !keyboardOpen)
            Flexible(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(context).size.height * 0.4,
                ),
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                  children: [
                    for (final p in polls)
                      _PollCard(
                        group: group,
                        poll: p,
                        mine: p.votes[me],
                        canVote: group.pollsOpen && group.canPost(me),
                        canRemove: p.startedBy == me || group.ownerId == me,
                        onVote: (yes) => vote(p, yes),
                        onRemove: () => remove(p),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _PollCard extends StatelessWidget {
  const _PollCard({
    required this.group,
    required this.poll,
    required this.mine,
    required this.canVote,
    required this.canRemove,
    required this.onVote,
    required this.onRemove,
  });
  final SharedGala group;
  final PlacePoll poll;
  final PollVote? mine;
  final bool canVote;
  final bool canRemove;
  final void Function(bool yes) onVote;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final gala = group.toGala();
    final yes = group.yesVotes(poll);
    final no = group.noVotes(poll);
    final needed = group.votesNeeded;
    final lost = group.cannotPass(poll);
    final fraction = needed == 0 ? 0.0 : (yes / needed).clamp(0.0, 1.0);
    final day = gala.isMultiDay ? poll.day : '';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: DuoCard(
        padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
        sound: null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.place_rounded, color: context.brandColor, size: 20),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    shortName(poll.name),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: duoText(size: 16, weight: FontWeight.w900),
                  ),
                ),
                if (canRemove)
                  IconButton(
                    tooltip: 'Remove proposal',
                    visualDensity: VisualDensity.compact,
                    onPressed: onRemove,
                    icon: Icon(Icons.close_rounded, color: context.muted),
                  ),
              ],
            ),
            Text(
              'Proposed by ${poll.startedByName}'
              '${day.isEmpty ? '' : ' · ${_dayLabel(day)}'}',
              style: TextStyle(color: context.muted, fontSize: 12),
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: fraction,
                minHeight: 8,
                backgroundColor: context.duo.border,
                color: lost ? Duo.red : context.brandColor,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              lost
                  ? 'Not enough people can be in. Needs $needed.'
                  : '$yes of $needed people in '
                        '(${group.voters.length} voters)',
              style: TextStyle(
                color: lost ? Duo.red : context.muted,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            if (canVote)
              Row(
                children: [
                  Expanded(
                    child: DuoChoice(
                      label: 'I’m in 🙌',
                      dense: true,
                      selected: mine?.yes == true,
                      count: yes,
                      onTap: () => onVote(true),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DuoChoice(
                      label: 'I’m out 🙅',
                      dense: true,
                      selected: mine?.yes == false,
                      count: no,
                      onTap: () => onVote(false),
                    ),
                  ),
                ],
              )
            else
              Text(
                !group.pollsOpen
                    ? 'Paused until ${SharedGala.pollMinPeople} people are in the plan.'
                    : 'View-only people can’t vote.',
                style: TextStyle(color: context.muted, fontSize: 12.5),
              ),
          ],
        ),
      ),
    );
  }
}
