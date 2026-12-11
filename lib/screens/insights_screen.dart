import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/duo.dart';

/// Tourism recovery insights for SDG 8 (decent work and economic growth).
///
/// Everything shown here comes from assets/insights.json, which is written by
/// the Data Science analysis (analysis/outly_eda.py). Nothing is hard-coded,
/// so running the analysis again and replacing the JSON updates the screen.
class InsightsScreen extends StatefulWidget {
  const InsightsScreen({super.key});

  @override
  State<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends State<InsightsScreen> {
  late final Future<Map<String, dynamic>?> insights = load();

  static Future<Map<String, dynamic>?> load() async {
    try {
      final raw = await rootBundle.loadString('assets/insights.json');
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic> && decoded['home'] is Map) {
        return decoded;
      }
    } catch (_) {
      // Fall through to the empty state.
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Travel insights',
          style: duoText(size: 20, weight: FontWeight.w900),
        ),
      ),
      body: FutureBuilder<Map<String, dynamic>?>(
        future: insights,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final data = snapshot.data;
          if (data == null) {
            return const Padding(
              padding: EdgeInsets.all(20),
              child: MessageCard('Insights are not available yet.'),
            );
          }
          return content(context, data);
        },
      ),
    );
  }

  double? asDouble(Object? value) => value is num ? value.toDouble() : null;

  List<String> strings(Object? value) =>
      value is List ? [for (final item in value) item.toString()] : const [];

  Map<String, double> numbers(Object? value) {
    if (value is! Map) return const {};
    return {
      for (final entry in value.entries)
        if (entry.value is num)
          entry.key.toString(): (entry.value as num).toDouble(),
    };
  }

  double maxOf(Iterable<double> values, double floor) {
    var best = floor;
    for (final value in values) {
      if (value > best) best = value;
    }
    return best;
  }

  Widget content(BuildContext context, Map<String, dynamic> data) {
    final home = data['home'] as Map;
    final name = home['name']?.toString() ?? 'Your country';
    final latestYear = data['latest_year']?.toString() ?? '';
    final baseYear = data['baseline_year']?.toString() ?? '';
    final latestPct = asDouble(home['latest_percent_of_2019']);
    final yearPct = numbers(home['percent_of_2019']);
    final fewer = asDouble(home['visitors_below_baseline']);
    final troughYear = home['trough_year']?.toString();
    final troughPct = asDouble(home['trough_percent_of_2019']);
    final rank = home['rank_by_recovery'];
    final rankOf = home['rank_of'];

    final asean = data['asean'];
    final aseanLatest = asean is Map
        ? numbers(asean['percent_of_2019'])[latestYear]
        : null;

    final countries = <MapEntry<String, double>>[];
    final countryList = data['countries'];
    if (countryList is List) {
      for (final item in countryList) {
        if (item is Map &&
            item['name'] != null &&
            item['latest_percent_of_2019'] is num) {
          countries.add(
            MapEntry(
              item['name'].toString(),
              (item['latest_percent_of_2019'] as num).toDouble(),
            ),
          );
        }
      }
    }

    final markets = <MapEntry<String, double>>[];
    final topMarkets = data['top_markets'];
    if (topMarkets is Map && topMarkets['items'] is List) {
      for (final item in topMarkets['items'] as List) {
        if (item is Map &&
            item['country'] != null &&
            item['share_percent'] is num) {
          markets.add(
            MapEntry(
              item['country'].toString(),
              (item['share_percent'] as num).toDouble(),
            ),
          );
        }
      }
    }
    final marketYear = topMarkets is Map ? topMarkets['year'] : null;

    final notes = strings(data['notes']);
    final source = data['source']?.toString() ?? '';

    final accent = context.accent;
    final duo = context.duo;
    final maxYear = maxOf(yearPct.values, 100);
    final maxCountry = maxOf(countries.map((e) => e.value), 100);
    final maxMarket = maxOf(markets.map((e) => e.value), 1);

    Widget caption(String text) => Padding(
      padding: const EdgeInsets.only(top: 10, left: 2),
      child: Text(
        text,
        style: duoText(size: 13, weight: FontWeight.w700, color: duo.muted),
      ),
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 48),
      children: [
        hero(context, data['title']?.toString() ?? 'Travel insights'),
        if (latestPct != null)
          Padding(
            padding: const EdgeInsets.only(top: 18),
            child: DuoCard(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$name in $latestYear',
                    style: duoText(
                      size: 15,
                      weight: FontWeight.w800,
                      color: duo.muted,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${latestPct.toStringAsFixed(1)}%',
                    style: duoText(
                      size: 56,
                      weight: FontWeight.w900,
                      color: accent,
                      height: 1.05,
                    ),
                  ),
                  const SizedBox(height: 10),
                  progressBar(
                    context,
                    (latestPct / 100).clamp(0.0, 1.0).toDouble(),
                    accent,
                    height: 16,
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'of the visitor arrivals it had in $baseYear.',
                    style: duoText(
                      size: 16,
                      weight: FontWeight.w700,
                      color: duo.text,
                      height: 1.35,
                    ),
                  ),
                  if ((fewer != null && fewer > 0) || aseanLatest != null) ...[
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (fewer != null && fewer > 0)
                          DuoTag(
                            '${(fewer / 1e6).toStringAsFixed(1)}M fewer visitors',
                            color: Duo.orange,
                            icon: Icons.trending_down_rounded,
                          ),
                        if (aseanLatest != null)
                          DuoTag(
                            'ASEAN ${aseanLatest.toStringAsFixed(1)}%',
                            color: accent,
                            icon: Icons.public_rounded,
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        if (yearPct.isNotEmpty)
          block(
            context,
            'Collapse and recovery',
            [
              DuoCard(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                child: Column(
                  children: [
                    for (final entry in yearPct.entries)
                      barRow(
                        context,
                        entry.key,
                        entry.value,
                        maxYear,
                        highlight: entry.key == latestYear,
                        valueText: '${entry.value.toStringAsFixed(1)}%',
                        labelWidth: 46,
                      ),
                  ],
                ),
              ),
              caption(
                'Share of $baseYear visitor arrivals, by year.'
                '${troughYear != null && troughPct != null ? ' The low point was ${troughPct.toStringAsFixed(1)}% in $troughYear.' : ''}',
              ),
            ],
            icon: Icons.show_chart_rounded,
            color: Duo.orange,
          ),
        if (countries.isNotEmpty)
          block(
            context,
            'How ASEAN countries compare',
            [
              DuoCard(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                child: Column(
                  children: [
                    for (final entry in countries)
                      barRow(
                        context,
                        entry.key,
                        entry.value,
                        maxCountry,
                        highlight: entry.key == name,
                        valueText: '${entry.value.toStringAsFixed(0)}%',
                        labelWidth: 112,
                      ),
                  ],
                ),
              ),
              caption(
                'Visitor arrivals in $latestYear as a share of $baseYear.'
                '${rank != null && rankOf != null ? ' $name ranks $rank of $rankOf.' : ''}',
              ),
            ],
            icon: Icons.public_rounded,
            color: Duo.purple,
          ),
        if (markets.isNotEmpty)
          block(
            context,
            marketYear == null
                ? 'Where visitors come from'
                : 'Where visitors come from, $marketYear',
            [
              DuoCard(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                child: Column(
                  children: [
                    for (var i = 0; i < markets.length; i++)
                      barRow(
                        context,
                        markets[i].key,
                        markets[i].value,
                        maxMarket,
                        highlight: false,
                        valueText: '${markets[i].value.toStringAsFixed(1)}%',
                        labelWidth: 112,
                        color: Duo.tones[i % Duo.tones.length],
                      ),
                  ],
                ),
              ),
            ],
            icon: Icons.flight_land_rounded,
            color: Duo.blue,
          ),
        block(
          context,
          'What this means for your outing',
          [
            DuoCard(
              padding: const EdgeInsets.all(18),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const DuoIconBadge(
                    icon: Icons.storefront_rounded,
                    color: Duo.green,
                    size: 46,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      'Tourism has not fully returned, and many jobs and '
                      'small businesses depend on it. Choosing local shops '
                      'and eateries as stops on your outing keeps income in '
                      'the community.',
                      style: duoText(
                        size: 15.5,
                        weight: FontWeight.w600,
                        color: duo.text,
                        height: 1.45,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          icon: Icons.lightbulb_rounded,
          color: Duo.yellow,
        ),
        const SizedBox(height: 24),
        if (source.isNotEmpty || notes.isNotEmpty)
          Text(
            [if (source.isNotEmpty) 'Source: $source', ...notes].join('\n'),
            style: duoText(
              size: 12.5,
              weight: FontWeight.w600,
              color: duo.muted,
              height: 1.4,
            ),
          ),
      ],
    );
  }

  /// Top card: accent surface with an SDG 8 badge, like the home screen hero.
  Widget hero(BuildContext context, String title) {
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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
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
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.trending_up_rounded, size: 16, color: accent),
                        const SizedBox(width: 6),
                        Text(
                          'SDG 8',
                          style: duoText(
                            size: 12,
                            weight: FontWeight.w900,
                            color: accent,
                            letterSpacing: 1.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    title,
                    style: duoText(
                      size: 28,
                      weight: FontWeight.w900,
                      color: Colors.white,
                      height: 1.08,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Decent work and economic growth. Tourism supports jobs '
                    'and local businesses, so how much it has recovered '
                    'matters.',
                    style: duoText(
                      size: 15,
                      weight: FontWeight.w700,
                      color: Colors.white.withValues(alpha: 0.92),
                      height: 1.35,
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

  /// A titled block with a coloured icon badge.
  Widget block(
    BuildContext context,
    String title,
    List<Widget> children, {
    required IconData icon,
    required Color color,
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
                  size: 20,
                  weight: FontWeight.w900,
                  color: context.duo.text,
                  height: 1.15,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        ...children,
      ],
    ),
  );

  /// Chunky rounded progress track.
  Widget progressBar(
    BuildContext context,
    double fraction,
    Color color, {
    double height = 14,
  }) => ClipRRect(
    borderRadius: BorderRadius.circular(height / 2),
    child: Container(
      height: height,
      color: context.duo.border,
      alignment: Alignment.centerLeft,
      child: FractionallySizedBox(
        widthFactor: fraction,
        child: Container(color: color),
      ),
    ),
  );

  Widget barRow(
    BuildContext context,
    String label,
    double value,
    double max, {
    required bool highlight,
    required String valueText,
    required double labelWidth,
    Color? color,
  }) {
    final duo = context.duo;
    final accent = context.accent;
    final fill = color ?? (highlight ? accent : accent.withValues(alpha: 0.4));
    final fraction = max <= 0 ? 0.0 : (value / max).clamp(0.0, 1.0).toDouble();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          SizedBox(
            width: labelWidth,
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: duoText(
                size: 14.5,
                weight: highlight ? FontWeight.w900 : FontWeight.w700,
                color: highlight ? accent : duo.text,
              ),
            ),
          ),
          Expanded(child: progressBar(context, fraction, fill)),
          const SizedBox(width: 10),
          SizedBox(
            width: 62,
            child: Align(
              alignment: Alignment.centerRight,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  valueText,
                  maxLines: 1,
                  softWrap: false,
                  style: duoText(
                    size: 15,
                    weight: FontWeight.w900,
                    color: highlight ? accent : duo.text,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
