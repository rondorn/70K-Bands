import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:promoter_admin/src/services/artists_export/artist_poster.dart';
import 'package:promoter_admin/src/services/artists_export/logo_cache.dart';
import 'package:promoter_admin/src/services/artists_export/logo_fetcher.dart';
import 'package:promoter_admin/src/theme/app_theme.dart';
import 'package:promoter_admin/src/widgets/url_image_preview.dart';

/// Day-by-day order for the custom poster.
///
/// Dragging stays inside one day. Each name has a Headliner, Support, or
/// Opener size. Returns the arranged meta, or null if cancelled.
///
/// [logoUrls] maps a band name (any case) to its lineup image URL.
Future<ArtistPosterMeta?> showArtistPosterBoard({
  required BuildContext context,
  required ArtistPosterMeta meta,
  Map<String, String> logoUrls = const {},
}) {
  return showDialog<ArtistPosterMeta>(
    context: context,
    barrierDismissible: false,
    builder: (_) => ArtistPosterBoard(meta: meta, logoUrls: logoUrls),
  );
}

class ArtistPosterBoard extends StatefulWidget {
  const ArtistPosterBoard({
    super.key,
    required this.meta,
    this.logoUrls = const {},
  });

  final ArtistPosterMeta meta;
  final Map<String, String> logoUrls;

  @override
  State<ArtistPosterBoard> createState() => _ArtistPosterBoardState();
}

class _ArtistPosterBoardState extends State<ArtistPosterBoard> {
  late ArtistPosterMeta _meta;

  @override
  void initState() {
    super.initState();
    _meta = widget.meta;
  }

  void _reorder(String day, int oldIndex, int newIndex) {
    setState(() {
      final list = [...?_meta.days[day]];
      if (oldIndex < 0 || oldIndex >= list.length) return;
      final place = list.removeAt(oldIndex);
      final target = newIndex.clamp(0, list.length);
      list.insert(target, place);
      _meta = _meta.withDay(day, list);
    });
  }

  String _logoFor(String name) {
    final url = (widget.logoUrls[name.trim().toLowerCase()] ?? '').trim();
    if (url == ' ') return '';
    return url;
  }

  void _setTier(String day, int index, ArtistPosterTier? tier) {
    setState(() {
      final list = [...?_meta.days[day]];
      if (index < 0 || index >= list.length) return;
      list[index] = list[index].withTier(tier);
      _meta = _meta.withDay(day, list);
    });
  }

  @override
  Widget build(BuildContext context) {
    final days = _meta.days.entries.where((e) => e.value.isNotEmpty).toList();
    return Dialog.fullscreen(
      backgroundColor: AppColors.bgTop,
      child: Scaffold(
        backgroundColor: AppColors.bgTop,
        appBar: AppBar(
          backgroundColor: AppColors.navPanel,
          foregroundColor: AppColors.heading,
          title: const Text('Lineup order'),
          leading: IconButton(
            tooltip: 'Cancel',
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close),
          ),
        ),
        body: Column(
          children: [
            const _PosterFrame(
              child: Padding(
                padding: EdgeInsets.only(top: 16, bottom: 8),
                child: Text(
                  'Drag a name to set its place in that day. Leave the size blank '
                  'until you choose it. A blank size prints as an Opener. '
                  'Each band prints as its logo with the name beside it. '
                  'Headliners are largest, support is medium, and openers '
                  'are the normal size.',
                  style: TextStyle(color: AppColors.muted, height: 1.35),
                ),
              ),
            ),
            const _PosterFrame(
              child: Padding(
                padding: EdgeInsets.only(bottom: 4),
                child: _PosterColumns(
                  name: Text(
                    'Name',
                    style: TextStyle(
                      color: AppColors.label,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                  logo: Text(
                    'Logo',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppColors.label,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                  tier: Text(
                    'Size',
                    style: TextStyle(
                      color: AppColors.label,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: CustomScrollView(
                slivers: [
                  for (final entry in days) ...[
                    SliverToBoxAdapter(
                      child: _PosterFrame(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 18, bottom: 6),
                          child: Text(
                            entry.key == ArtistPosterMeta.unassignedDay
                                ? 'No day'
                                : entry.key,
                            style: const TextStyle(
                              color: AppColors.heading,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.6,
                            ),
                          ),
                        ),
                      ),
                    ),
                    SliverReorderableList(
                      itemCount: entry.value.length,
                      onReorderItem: (oldIndex, newIndex) =>
                          _reorder(entry.key, oldIndex, newIndex),
                      itemBuilder: (context, index) {
                        final place = entry.value[index];
                        return ReorderableDragStartListener(
                          key: ValueKey('${entry.key}-$index-${place.name}'),
                          index: index,
                          child: _PosterFrame(
                            child: Material(
                              color: AppColors.panel,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 6,
                                  horizontal: 8,
                                ),
                                child: _PosterColumns(
                                  name: Row(
                                    children: [
                                      const Icon(
                                        Icons.drag_handle,
                                        size: 18,
                                        color: AppColors.muted,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          place.name,
                                          style: const TextStyle(
                                            color: AppColors.heading,
                                            fontSize: 16,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  logo: _PosterLogo(url: _logoFor(place.name)),
                                  tier: DropdownButton<ArtistPosterTier?>(
                                    value: place.tier,
                                    isExpanded: true,
                                    isDense: true,
                                    dropdownColor: AppColors.panel,
                                    underline: const SizedBox.shrink(),
                                    items: [
                                      const DropdownMenuItem(
                                        value: null,
                                        child: Text(''),
                                      ),
                                      for (final tier
                                          in ArtistPosterTier.values)
                                        DropdownMenuItem(
                                          value: tier,
                                          child: Text(tier.label),
                                        ),
                                    ],
                                    onChanged: (tier) =>
                                        _setTier(entry.key, index, tier),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: 12),
                FilledButton(
                  onPressed: () => Navigator.of(
                    context,
                  ).pop(_meta.withLayout(ArtistPosterLayout.dayCustom)),
                  child: const Text('Use this order'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Centers the three columns as one block instead of stretching them
/// to the window edges.
class _PosterFrame extends StatelessWidget {
  const _PosterFrame({required this.child});

  static const maxWidth = 760.0;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: maxWidth),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: child,
        ),
      ),
    );
  }
}

class _PosterColumns extends StatelessWidget {
  const _PosterColumns({
    required this.name,
    required this.logo,
    required this.tier,
  });

  static const logoWidth = 140.0;
  static const tierWidth = 168.0;

  final Widget name;
  final Widget logo;
  final Widget tier;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(child: name),
        const SizedBox(width: 20),
        SizedBox(
          width: logoWidth,
          child: Center(child: logo),
        ),
        const SizedBox(width: 20),
        SizedBox(width: tierWidth, child: tier),
      ],
    );
  }
}

class _PosterLogo extends StatefulWidget {
  const _PosterLogo({required this.url});

  final String url;

  @override
  State<_PosterLogo> createState() => _PosterLogoState();
}

class _PosterLogoState extends State<_PosterLogo> {
  static final _bytes = <String, Uint8List>{};
  static final _failed = <String>{};
  static final _inflight = <String, Future<Uint8List?>>{};

  Uint8List? _preview;
  bool _loading = false;
  bool _failedThis = false;

  @override
  void initState() {
    super.initState();
    LogoCache.addFlushListener(_onCacheFlushed);
    _load();
  }

  @override
  void dispose() {
    LogoCache.removeFlushListener(_onCacheFlushed);
    super.dispose();
  }

  void _onCacheFlushed() {
    _bytes.clear();
    _failed.clear();
    _inflight.clear();
    if (mounted) _load();
  }

  @override
  void didUpdateWidget(covariant _PosterLogo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) _load();
  }

  Future<void> _load() async {
    final resolved = resolvePreviewImageUrl(widget.url);
    if (resolved.isEmpty) {
      setState(() {
        _preview = null;
        _loading = false;
        _failedThis = false;
      });
      return;
    }
    final cached = _bytes[resolved];
    if (cached != null) {
      setState(() {
        _preview = cached;
        _loading = false;
        _failedThis = false;
      });
      return;
    }
    if (_failed.contains(resolved)) {
      setState(() {
        _preview = null;
        _loading = false;
        _failedThis = true;
      });
      return;
    }
    setState(() {
      _loading = true;
      _failedThis = false;
    });
    final future = _inflight.putIfAbsent(resolved, () async {
      final raw = await LogoFetcher.fetchBytes(resolved);
      if (raw == null) return null;
      return knockoutPureBlackPreview(raw) ?? raw;
    });
    final bytes = await future;
    _inflight.remove(resolved);
    if (!mounted) return;
    if (bytes == null) {
      _failed.add(resolved);
      setState(() {
        _preview = null;
        _loading = false;
        _failedThis = true;
      });
      return;
    }
    _bytes[resolved] = bytes;
    setState(() {
      _preview = bytes;
      _loading = false;
      _failedThis = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    const box = Size(140, 48);
    if (resolvePreviewImageUrl(widget.url).isEmpty) {
      return const SizedBox(width: 140, height: 48);
    }
    if (_loading && _preview == null) {
      return const SizedBox(
        width: 140,
        height: 48,
        child: Center(
          child: SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    if (_failedThis || _preview == null) {
      return const SizedBox(
        width: 140,
        height: 48,
        child: Center(
          child: Icon(
            Icons.image_not_supported_outlined,
            color: AppColors.muted,
            size: 18,
          ),
        ),
      );
    }
    return SizedBox(
      width: box.width,
      height: box.height,
      child: Image.memory(
        _preview!,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        gaplessPlayback: true,
      ),
    );
  }
}
