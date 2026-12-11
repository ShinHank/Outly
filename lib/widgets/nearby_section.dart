import 'package:flutter/material.dart';

import '../core/format.dart';
import '../core/geo.dart';
import '../core/links.dart';
import '../models/location.dart';
import '../models/nearby_place.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import 'duo.dart';

/// SDG 8 (Decent work and economic growth): suggests pasalubong shops,
/// restaurants, cafes and more around the first stop, and by default hides
/// chains so spending goes to independent local businesses.
class NearbySection extends StatefulWidget {
  const NearbySection({
    super.key,
    required this.api,
    required this.places,
    required this.primaryIndex,
    required this.onAdd,
    required this.isAdded,
  });

  final ApiService api;

  /// The gala's stops. Nearby spots are searched around one of them.
  final List<GalaLocation> places;

  /// Which stop is the primary one; it is searched first.
  final int primaryIndex;
  final ValueChanged<NearbyPlace> onAdd;
  final bool Function(NearbyPlace) isAdded;

  @override
  State<NearbySection> createState() => _NearbySectionState();
}

class _NearbySectionState extends State<NearbySection> {
  /// Height of the results window; the list scrolls inside it.
  static const _windowHeight = 340.0;

  PlaceCategory category = PlaceCategory.pasalubong;
  bool localOnly = true;
  bool loading = false;
  String? error;
  final cache = <PlaceCategory, List<NearbyPlace>>{};
  int request = 0;

  // A stop picked here instead of the primary one (matched by coordinates,
  // because stops get re-sorted).
  double? chosenLat;
  double? chosenLon;
  double fetchedLat = 0;
  double fetchedLon = 0;

  GalaLocation? get origin {
    final places = widget.places;
    if (places.isEmpty) return null;
    if (chosenLat != null && chosenLon != null) {
      for (final place in places) {
        if (place.latitude == chosenLat && place.longitude == chosenLon) {
          return place;
        }
      }
    }
    return places[widget.primaryIndex.clamp(0, places.length - 1).toInt()];
  }

  double get latitude => origin?.latitude ?? 0;
  double get longitude => origin?.longitude ?? 0;
  bool get hasOrigin => latitude != 0 && longitude != 0;

  @override
  void initState() {
    super.initState();
    fetchedLat = latitude;
    fetchedLon = longitude;
    if (hasOrigin) {
      loading = true;
      fetch(category);
    }
  }

  @override
  void didUpdateWidget(NearbySection old) {
    super.didUpdateWidget(old);
    // A new primary stop takes over from any stop picked here.
    if (old.places.isNotEmpty) {
      final oldPrimary =
          old.places[old.primaryIndex.clamp(0, old.places.length - 1).toInt()];
      final newPrimary = origin == null
          ? null
          : widget.places[widget.primaryIndex
                .clamp(0, widget.places.length - 1)
                .toInt()];
      if (newPrimary == null ||
          newPrimary.latitude != oldPrimary.latitude ||
          newPrimary.longitude != oldPrimary.longitude) {
        chosenLat = null;
        chosenLon = null;
      }
    }
    if (latitude == fetchedLat && longitude == fetchedLon) return;
    fetchedLat = latitude;
    fetchedLon = longitude;
    cache.clear();
    if (hasOrigin) {
      setState(() {
        loading = true;
        error = null;
      });
      fetch(category);
    } else {
      setState(() {
        loading = false;
        error = null;
      });
    }
  }

  /// Searches around another stop.
  void chooseOrigin(GalaLocation place) {
    if (place.latitude == latitude && place.longitude == longitude) return;
    setState(() {
      chosenLat = place.latitude;
      chosenLon = place.longitude;
      fetchedLat = place.latitude;
      fetchedLon = place.longitude;
      cache.clear();
      loading = true;
      error = null;
    });
    fetch(category);
  }

  Future<void> fetch(PlaceCategory target) async {
    final token = ++request;
    try {
      final places = await widget.api.nearbyPlaces(
        latitude,
        longitude,
        target,
      );
      if (!mounted || token != request) return;
      setState(() {
        cache[target] = places;
        loading = false;
        error = null;
      });
    } catch (e) {
      if (!mounted || token != request) return;
      setState(() {
        loading = false;
        error = 'Could not load nearby places.\n$e';
      });
    }
  }

  void select(PlaceCategory next) {
    if (next == category) return;
    final needsLoad = !cache.containsKey(next);
    setState(() {
      category = next;
      error = null;
      loading = needsLoad;
    });
    if (needsLoad) fetch(next);
  }

  void retry() {
    setState(() {
      loading = true;
      error = null;
    });
    fetch(category);
  }

  Widget heading(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      text.toUpperCase(),
      style: duoText(
        size: 12,
        weight: FontWeight.w900,
        color: context.duo.muted,
        letterSpacing: 1.2,
      ),
    ),
  );

  Widget message(String text, {IconData icon = Icons.info_outline_rounded}) =>
      DuoCard(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            DuoIconBadge(icon: icon, color: Duo.blue, size: 38),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                text,
                style: duoText(
                  size: 14,
                  weight: FontWeight.w700,
                  color: context.duo.muted,
                  height: 1.35,
                ),
              ),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final duo = context.duo;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.places.length > 1) ...[
          heading('Search near'),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            child: Row(
              children: [
                for (var i = 0; i < widget.places.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(right: 8, bottom: 2),
                    child: DuoChoice(
                      dense: true,
                      label:
                          '${i == widget.primaryIndex ? '★ ' : ''}${i + 1}. ${shortName(widget.places[i].name)}',
                      selected:
                          widget.places[i].latitude == latitude &&
                          widget.places[i].longitude == longitude,
                      onTap: () => chooseOrigin(widget.places[i]),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
        if (!hasOrigin)
          message('Add a location to see nearby spots.')
        else ...[
          heading('Category'),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            child: Row(
              children: [
                for (final option in PlaceCategory.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 8, bottom: 2),
                    child: DuoChoice(
                      dense: true,
                      label: option.label,
                      selected: category == option,
                      onTap: () => select(option),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          DuoCard(
            padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Local shops only',
                    style: duoText(
                      size: 15,
                      weight: FontWeight.w800,
                      color: duo.text,
                    ),
                  ),
                ),
                Switch(
                  value: localOnly,
                  onChanged: (value) => setState(() => localOnly = value),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          results(),
        ],
      ],
    );
  }

  Widget results() {
    final duo = context.duo;
    if (loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (error != null) {
      return DuoCard(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            const DuoIconBadge(
              icon: Icons.cloud_off_rounded,
              color: Duo.orange,
              size: 38,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Could not load nearby places.',
                style: duoText(size: 14, color: duo.text),
              ),
            ),
            const SizedBox(width: 8),
            DuoButton(label: 'Retry', dense: true, onPressed: retry),
          ],
        ),
      );
    }
    final all = cache[category] ?? const <NearbyPlace>[];
    final filtered = all
        .where((place) => !localOnly || !place.isChain)
        .toList();
    if (filtered.isEmpty) {
      return message(
        all.isEmpty
            ? 'No ${category.label.toLowerCase()} within 1.5 km. Try another category.'
            : 'Only chains nearby. Turn off "Local shops only" to see them.',
        icon: Icons.search_off_rounded,
      );
    }
    // A fixed-height window that scrolls on its own, so a long list never
    // pushes the rest of the page away.
    return DuoCard(
      padding: EdgeInsets.zero,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: _windowHeight),
        child: ListView.separated(
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          physics: const ClampingScrollPhysics(),
          itemCount: filtered.length,
          separatorBuilder: (context, index) =>
              Divider(height: 2, thickness: 2, color: duo.border),
          itemBuilder: (_, i) => tile(filtered[i]),
        ),
      ),
    );
  }

  Widget tile(NearbyPlace place) {
    final duo = context.duo;
    final added = widget.isAdded(place);
    final subtitle = [
      distanceLabel(place.distanceKm),
      if (place.detail.isNotEmpty) place.detail,
    ].join(' · ');
    return InkWell(
      // Tap a place to read about it before deciding to add it.
      onTap: () => openPlacePage(
        context,
        api: widget.api,
        name: place.name,
        latitude: place.latitude,
        longitude: place.longitude,
        website: place.website,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
        child: Row(
          children: [
            DuoIconBadge(icon: category.icon, color: Duo.blue, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    place.name,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.fade,
                    style: duoText(
                      size: 15.5,
                      weight: FontWeight.w900,
                      color: duo.text,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.fade,
                    style: duoText(
                      size: 13,
                      weight: FontWeight.w700,
                      color: duo.muted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            // Same size, circle and icon in both states so the check sits
            // exactly where the plus was.
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: added ? null : () => widget.onAdd(place),
              child: Tooltip(
                message: added ? 'Added' : 'Add as a stop',
                child: Container(
                  width: 36,
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: added ? Duo.green : context.brandColor,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    added ? Icons.check_rounded : Icons.add_rounded,
                    color: Colors.white,
                    size: 22,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
