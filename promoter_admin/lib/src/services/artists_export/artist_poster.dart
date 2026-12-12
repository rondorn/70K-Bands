import 'dart:convert';

import 'dart:typed_data';

import 'package:promoter_admin/src/models/festival_workspace.dart';
import 'package:promoter_admin/src/services/artists_export/artist_export_entry.dart';
import 'package:promoter_admin/src/services/day_date_alignment.dart';

/// How an artist-lineup export is arranged.
enum ArtistPosterLayout {
  alphabetical,
  dayAlphabetical,
  dayCustom;

  String get storageKey => switch (this) {
    ArtistPosterLayout.alphabetical => 'alphabetical',
    ArtistPosterLayout.dayAlphabetical => 'dayAlphabetical',
    ArtistPosterLayout.dayCustom => 'dayCustom',
  };

  static ArtistPosterLayout fromStorage(String raw) {
    final value = raw.trim();
    for (final layout in ArtistPosterLayout.values) {
      if (layout.storageKey == value) return layout;
    }
    return ArtistPosterLayout.alphabetical;
  }
}

/// Type size on the day poster.
///
/// A missing tier is left blank in the editor so it is obvious the size has
/// not been chosen. Printing treats that blank as [opener].
enum ArtistPosterTier {
  headliner,
  support,
  opener;

  String get label => switch (this) {
    ArtistPosterTier.headliner => 'Headliner',
    ArtistPosterTier.support => 'Support',
    ArtistPosterTier.opener => 'Opener',
  };

  String get storageKey => name;

  /// Null when the stored value is blank or not one of the three sizes.
  static ArtistPosterTier? fromStorage(String raw) {
    final value = raw.trim().toLowerCase();
    for (final tier in ArtistPosterTier.values) {
      if (tier.storageKey == value) return tier;
    }
    return null;
  }
}

/// One name on one day of the poster, in print order.
class ArtistPosterPlacement {
  const ArtistPosterPlacement({required this.name, this.tier});

  final String name;

  /// Null until someone picks a size. Prints as [ArtistPosterTier.opener].
  final ArtistPosterTier? tier;

  ArtistPosterPlacement copyWith({String? name}) {
    return ArtistPosterPlacement(name: name ?? this.name, tier: tier);
  }

  ArtistPosterPlacement withTier(ArtistPosterTier? tier) {
    return ArtistPosterPlacement(name: name, tier: tier);
  }

  Map<String, String> toJson() => {
    'name': name,
    if (tier != null) 'tier': tier!.storageKey,
  };
}

/// Poster layout plus per-day order. Stored beside the lineup file.
///
/// The artist CSV row order is left alone (schedule QR codes depend on it).
/// This file is never written into the pointer.
class ArtistPosterMeta {
  const ArtistPosterMeta({
    this.layout = ArtistPosterLayout.alphabetical,
    this.days = const {},
  });

  static const formatId = 'omf-artist-poster';
  static const currentVersion = 1;

  /// Day key for artists that have no Day yet.
  static const unassignedDay = '';

  final ArtistPosterLayout layout;

  /// Day label → print order. [unassignedDay] holds artists with no Day.
  final Map<String, List<ArtistPosterPlacement>> days;

  static const empty = ArtistPosterMeta();

  ArtistPosterMeta withLayout(ArtistPosterLayout layout) {
    return ArtistPosterMeta(layout: layout, days: days);
  }

  ArtistPosterMeta withDay(String day, List<ArtistPosterPlacement> placements) {
    return ArtistPosterMeta(
      layout: layout,
      days: {...days, day: List<ArtistPosterPlacement>.from(placements)},
    );
  }

  Map<String, Object?> toJson() => {
    'format': formatId,
    'version': currentVersion,
    'layout': layout.storageKey,
    'days': {
      for (final entry in days.entries)
        entry.key: [for (final place in entry.value) place.toJson()],
    },
  };

  String toPrettyJson() {
    const encoder = JsonEncoder.withIndent('  ');
    return '${encoder.convert(toJson())}\n';
  }

  static ArtistPosterMeta parse(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return empty;
    final decoded = jsonDecode(trimmed);
    if (decoded is! Map) {
      throw const FormatException('Artist poster file is not an object.');
    }
    final map = Map<String, dynamic>.from(decoded);
    final format = (map['format'] ?? '').toString().trim();
    if (format.isNotEmpty && format != formatId) {
      throw FormatException('Unsupported artist poster format “$format”.');
    }
    final daysRaw = map['days'];
    final days = <String, List<ArtistPosterPlacement>>{};
    if (daysRaw is Map) {
      for (final entry in daysRaw.entries) {
        final day = entry.key.toString();
        final list = entry.value;
        if (list is! List) continue;
        final placements = <ArtistPosterPlacement>[];
        for (final item in list) {
          if (item is! Map) continue;
          final name = (item['name'] ?? '').toString().trim();
          if (name.isEmpty) continue;
          placements.add(
            ArtistPosterPlacement(
              name: name,
              tier: ArtistPosterTier.fromStorage(
                (item['tier'] ?? '').toString(),
              ),
            ),
          );
        }
        if (placements.isNotEmpty) days[day] = placements;
      }
    }
    return ArtistPosterMeta(
      layout: ArtistPosterLayout.fromStorage((map['layout'] ?? '').toString()),
      days: days,
    );
  }
}

/// Dropbox or local path of the poster file for a lineup CSV.
///
/// `…/mdf_artistLineup_2027_test.csv` becomes
/// `…/mdf_artistLineup_2027_test.poster.json` in the same artists directory.
String artistPosterPathForLineup(String lineupPath) {
  var path = lineupPath.trim().replaceAll('\\', '/');
  if (path.isEmpty) {
    throw ArgumentError('Lineup path is required.');
  }
  final slash = path.lastIndexOf('/');
  final dir = slash >= 0 ? path.substring(0, slash + 1) : '';
  final name = slash >= 0 ? path.substring(slash + 1) : path;
  final lower = name.toLowerCase();
  const suffix = '.csv';
  final stem = lower.endsWith(suffix)
      ? name.substring(0, name.length - suffix.length)
      : name;
  final poster = '$dir$stem.poster.json';
  if (poster.startsWith('/') ||
      poster.startsWith('~') ||
      poster.contains(':')) {
    return poster;
  }
  return '/$poster';
}

/// One printed line. [tier] is null when every name uses the same size.
class ArtistPosterLine {
  const ArtistPosterLine({
    required this.name,
    required this.officialUrl,
    this.tier,
    this.imageUrl = '',
    this.imageBytes,
  });

  final String name;
  final String officialUrl;
  final ArtistPosterTier? tier;

  /// Lineup image. Set for headliners so the flyer can print the logo.
  final String imageUrl;
  final Uint8List? imageBytes;

  ArtistPosterLine copyWith({Uint8List? imageBytes}) {
    return ArtistPosterLine(
      name: name,
      officialUrl: officialUrl,
      tier: tier,
      imageUrl: imageUrl,
      imageBytes: imageBytes ?? this.imageBytes,
    );
  }
}

/// One block of the export. [title] is the day, or null for a flat list.
class ArtistPosterSection {
  const ArtistPosterSection({required this.lines, this.title});

  final String? title;
  final List<ArtistPosterLine> lines;
}

class _PosterBand {
  const _PosterBand({
    required this.name,
    required this.days,
    required this.officialUrl,
    required this.imageUrl,
  });

  final String name;
  final List<String> days;
  final String officialUrl;
  final String imageUrl;
}

/// Build the blocks an export should print, and the meta to save.
class ArtistPosterPlan {
  const ArtistPosterPlan({required this.meta, required this.sections});

  final ArtistPosterMeta meta;
  final List<ArtistPosterSection> sections;

  static ArtistPosterPlan build({
    required ArtistPosterMeta saved,
    required ArtistPosterLayout layout,
    required List<BandRow> bands,
    required List<String> settingsDays,
  }) {
    final roster = _roster(bands);
    final merged = _merge(
      saved: saved,
      roster: roster,
      settingsDays: settingsDays,
    ).withLayout(layout);
    return ArtistPosterPlan(
      meta: merged,
      sections: _sections(
        layout: layout,
        meta: merged,
        roster: roster,
        settingsDays: settingsDays,
      ),
    );
  }

  static List<_PosterBand> _roster(List<BandRow> bands) {
    final roster = <_PosterBand>[];
    for (final band in bands) {
      final name = band.name.trim();
      if (name.isEmpty) continue;
      final days = DayDateAlignment.parseDayTokens(band.fields['Day'] ?? '');
      roster.add(
        _PosterBand(
          name: name,
          days: days,
          officialUrl: (band.fields['officalSite'] ?? '').trim(),
          imageUrl: ensureHttpUrl(band.fields['imageUrl'] ?? ''),
        ),
      );
    }
    return roster;
  }

  static ArtistPosterMeta _merge({
    required ArtistPosterMeta saved,
    required List<_PosterBand> roster,
    required List<String> settingsDays,
  }) {
    final namesByDay = <String, List<String>>{};
    for (final band in roster) {
      final days = band.days.isEmpty
          ? const [ArtistPosterMeta.unassignedDay]
          : band.days;
      for (final day in days) {
        namesByDay.putIfAbsent(day, () => []).add(band.name);
      }
    }
    final days = <String, List<ArtistPosterPlacement>>{};
    for (final day in _dayOrder(namesByDay.keys, settingsDays)) {
      days[day] = _mergeDay(
        saved: saved.days[day] ?? const [],
        currentNames: namesByDay[day] ?? const [],
      );
    }
    return ArtistPosterMeta(layout: saved.layout, days: days);
  }

  /// Saved names stay in their order. Missing names are dropped.
  /// Names that are new for this day are appended, A–Z, with no size chosen.
  static List<ArtistPosterPlacement> _mergeDay({
    required List<ArtistPosterPlacement> saved,
    required List<String> currentNames,
  }) {
    final remaining = <String, List<String>>{};
    for (final name in currentNames) {
      remaining.putIfAbsent(_key(name), () => []).add(name);
    }
    final kept = <ArtistPosterPlacement>[];
    for (final place in saved) {
      final queue = remaining[_key(place.name)];
      if (queue == null || queue.isEmpty) continue;
      kept.add(place.copyWith(name: queue.removeAt(0)));
    }
    final added = <String>[];
    for (final queue in remaining.values) {
      added.addAll(queue);
    }
    added.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    kept.addAll(added.map((name) => ArtistPosterPlacement(name: name)));
    return kept;
  }

  static List<ArtistPosterSection> _sections({
    required ArtistPosterLayout layout,
    required ArtistPosterMeta meta,
    required List<_PosterBand> roster,
    required List<String> settingsDays,
  }) {
    final urls = <String, String>{};
    final images = <String, String>{};
    for (final band in roster) {
      urls.putIfAbsent(_key(band.name), () => band.officialUrl);
      images.putIfAbsent(_key(band.name), () => band.imageUrl);
    }
    if (layout == ArtistPosterLayout.alphabetical) {
      final names = roster.map((band) => band.name).toList()
        ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
      return [
        ArtistPosterSection(
          lines: [
            for (final name in names)
              ArtistPosterLine(
                name: name,
                officialUrl: urls[_key(name)] ?? '',
                imageUrl: images[_key(name)] ?? '',
              ),
          ],
        ),
      ];
    }
    final sections = <ArtistPosterSection>[];
    for (final day in _dayOrder(meta.days.keys, settingsDays)) {
      final placements = meta.days[day] ?? const [];
      if (placements.isEmpty) continue;
      final lines = <ArtistPosterLine>[];
      final ordered = layout == ArtistPosterLayout.dayAlphabetical
          ? ([...placements]..sort(
              (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
            ))
          : placements;
      for (final place in ordered) {
        final printedTier = layout == ArtistPosterLayout.dayCustom
            ? (place.tier ?? ArtistPosterTier.opener)
            : null;
        lines.add(
          ArtistPosterLine(
            name: place.name,
            officialUrl: urls[_key(place.name)] ?? '',
            tier: printedTier,
            imageUrl: images[_key(place.name)] ?? '',
          ),
        );
      }
      sections.add(
        ArtistPosterSection(
          title: day == ArtistPosterMeta.unassignedDay ? 'No day' : day,
          lines: lines,
        ),
      );
    }
    return sections;
  }

  static List<String> _dayOrder(
    Iterable<String> present,
    List<String> settingsDays,
  ) {
    final have = present.toSet();
    final ordered = <String>[];
    for (final day in DayDateAlignment.meaningful(settingsDays)) {
      if (have.contains(day)) ordered.add(day);
    }
    final extras =
        have
            .where(
              (day) =>
                  day != ArtistPosterMeta.unassignedDay &&
                  !ordered.contains(day),
            )
            .toList()
          ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    ordered.addAll(extras);
    if (have.contains(ArtistPosterMeta.unassignedDay)) {
      ordered.add(ArtistPosterMeta.unassignedDay);
    }
    return ordered;
  }

  static String _key(String name) => name.trim().toLowerCase();
}
