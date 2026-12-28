import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:promoter_admin/src/services/artists_export/logo_fetcher.dart';
import 'package:promoter_admin/src/services/band_discover_service.dart';
import 'package:promoter_admin/src/theme/app_theme.dart';
import 'package:promoter_admin/src/widgets/url_image_preview.dart';

/// Pops the chosen band, or null for None of the above / dismiss.
Future<BandDiscoverChoice?> showBandDiscoverChoiceDialog({
  required BuildContext context,
  required String bandName,
  required List<BandDiscoverChoice> choices,
  String warning = '',
  Stream<BandDiscoverChoice>? coverUpdates,
  Stream<String>? warningUpdates,
}) {
  return showDialog<BandDiscoverChoice>(
    context: context,
    builder: (context) => BandDiscoverChoiceDialog(
      bandName: bandName,
      choices: choices,
      warning: warning,
      coverUpdates: coverUpdates,
      warningUpdates: warningUpdates,
    ),
  );
}

class BandDiscoverChoiceDialog extends StatefulWidget {
  const BandDiscoverChoiceDialog({
    super.key,
    required this.bandName,
    required this.choices,
    this.warning = '',
    this.coverUpdates,
    this.warningUpdates,
    this.loadLogo,
  });

  final String bandName;
  final List<BandDiscoverChoice> choices;
  final String warning;

  /// MusicBrainz rows with a cover filled in after the dialog opened.
  final Stream<BandDiscoverChoice>? coverUpdates;

  /// A warning that arrives after the dialog is open, such as a MusicBrainz miss.
  final Stream<String>? warningUpdates;

  /// Replaces the network fetch. Tests use this to count reloads.
  final Future<Uint8List?> Function(String url)? loadLogo;

  @override
  State<BandDiscoverChoiceDialog> createState() =>
      _BandDiscoverChoiceDialogState();
}

class _BandDiscoverChoiceDialogState extends State<BandDiscoverChoiceDialog> {
  late List<BandDiscoverChoice> _choices;
  late String _warning;
  StreamSubscription<BandDiscoverChoice>? _covers;
  StreamSubscription<String>? _warnings;
  final _logos = _ChooserLogoMemory();
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _choices = List<BandDiscoverChoice>.of(widget.choices);
    _warning = widget.warning;
    _covers = widget.coverUpdates?.listen(
      _onCover,
      onError: (_) {},
      onDone: _artworkAttemptsFinished,
    );
    _warnings = widget.warningUpdates?.listen((text) {
      if (!mounted) return;
      final next = text.trim();
      if (next.isEmpty) return;
      setState(() {
        _warning = _warning.trim().isEmpty ? next : '$_warning $next';
      });
    });
    for (final choice in _choices) {
      _rememberLogo(choice.logoUrl);
    }
  }

  void _rememberLogo(String url) {
    final resolved = resolvePreviewImageUrl(url);
    if (resolved.isEmpty) return;
    unawaited(
      _logos.load(resolved, (url) => _readLogo(url)).then((_) {
        if (!mounted) return;
        _keepScroll(() => setState(() {}));
      }),
    );
  }

  void _keepScroll(VoidCallback change) {
    final offset = _scroll.hasClients ? _scroll.offset : null;
    change();
    if (offset == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final max = _scroll.position.maxScrollExtent;
      final target = offset.clamp(0.0, max);
      if ((_scroll.offset - target).abs() > 0.5) {
        _scroll.jumpTo(target);
      }
    });
  }

  Future<Uint8List?> _readLogo(String url) {
    final load = widget.loadLogo;
    if (load != null) return load(url);
    return LogoFetcher.fetchBytes(url);
  }

  void _onCover(BandDiscoverChoice updated) {
    final next = applyDiscoverCoverUpdate(_choices, updated);
    if (identical(next, _choices) || !mounted) return;
    _rememberLogo(updated.logoUrl);
    _keepScroll(() => setState(() => _choices = next));
  }

  /// The lookup stream closed. Any row still waiting has no more attempts.
  void _artworkAttemptsFinished() {
    if (!mounted) return;
    if (_choices.every((choice) => !choice.artworkPending)) return;
    setState(() {
      _choices = [
        for (final choice in _choices)
          if (choice.artworkPending)
            choice.copyWith(artworkPending: false)
          else
            choice,
      ];
    });
  }

  @override
  void dispose() {
    unawaited(_covers?.cancel() ?? Future<void>.value());
    unawaited(_warnings?.cancel() ?? Future<void>.value());
    _scroll.dispose();
    _logos.clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height * 0.62;
    return AlertDialog(
      backgroundColor: AppColors.panel,
      title: Text('Which ${widget.bandName}?'),
      content: SizedBox(
        width: 560,
        height: height.clamp(280, 560),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              bandDiscoverChoiceSummary(_choices),
              style: const TextStyle(color: AppColors.label, fontSize: 13),
            ),
            if (_warning.trim().isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                _warning.trim(),
                style: const TextStyle(color: Color(0xFFFFB86B), fontSize: 13),
              ),
            ],
            const SizedBox(height: 12),
            Expanded(
              child: ListView.separated(
                controller: _scroll,
                primary: false,
                addAutomaticKeepAlives: true,
                itemCount: _choices.length,
                separatorBuilder: (context, index) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final choice = _choices[index];
                  final id = choice.musicBrainzUrl.isNotEmpty
                      ? choice.musicBrainzUrl
                      : choice.bandcampUrl.isNotEmpty
                      ? choice.bandcampUrl
                      : choice.metalArchivesUrl;
                  return _ChoiceCard(
                    key: ValueKey(id.isEmpty ? '$index-${choice.name}' : id),
                    choice: choice,
                    logos: _logos,
                    loadLogo: widget.loadLogo,
                    onTap: () => Navigator.pop(context, choice),
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('None of the above'),
        ),
      ],
    );
  }
}

class _ChoiceCard extends StatelessWidget {
  const _ChoiceCard({
    super.key,
    required this.choice,
    required this.logos,
    required this.onTap,
    this.loadLogo,
  });

  final BandDiscoverChoice choice;
  final _ChooserLogoMemory logos;
  final Future<Uint8List?> Function(String url)? loadLogo;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final details = [
      choice.sourceLabel,
      choice.name,
      choice.city,
      choice.country,
      choice.genre,
    ].where((part) => part.trim().isNotEmpty).join(', ');
    return Semantics(
      button: true,
      label: details,
      child: Material(
        color: AppColors.inputBg,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.inputBorder),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _ChoiceLogo(
                  url: choice.logoUrl,
                  artworkPending: choice.artworkPending,
                  logos: logos,
                  loadLogo: loadLogo,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        choice.sourceLabel,
                        style: const TextStyle(
                          color: AppColors.accent,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        choice.name,
                        style: const TextStyle(
                          color: AppColors.heading,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      _field('City', choice.city),
                      _field('Country', choice.country),
                      _field('Genre', choice.genre),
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

  Widget _field(String label, String value) {
    final shown = value.trim().isEmpty ? 'Unknown' : value.trim();
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '$label  ',
              style: const TextStyle(color: AppColors.muted, fontSize: 13),
            ),
            TextSpan(
              text: shown,
              style: const TextStyle(color: AppColors.heading, fontSize: 14),
            ),
          ],
        ),
      ),
    );
  }
}

/// Bytes for logos already fetched for this chooser, including rows that
/// are not on screen. Cleared when the dialog closes.
class _ChooserLogoMemory {
  final _bytes = <String, Uint8List>{};
  final _loading = <String, Future<void>>{};

  Uint8List? operator [](String url) => _bytes[url];

  Future<void> load(String url, Future<Uint8List?> Function(String url) fetch) {
    if (_bytes.containsKey(url)) return Future<void>.value();
    return _loading[url] ??= _store(url, fetch);
  }

  Future<void> _store(
    String url,
    Future<Uint8List?> Function(String url) fetch,
  ) async {
    try {
      final raw = await fetch(url);
      if (raw == null) return;
      final processed = LogoFetcher.isMetalArchivesHost(url)
          ? (knockoutPureBlackPreview(raw) ?? raw)
          : raw;
      _bytes[url] = processed;
    } catch (_) {
      // A missing picture stays on "No logo". The next row still loads.
    } finally {
      _loading.remove(url);
    }
  }

  void clear() {
    _bytes.clear();
    _loading.clear();
  }
}

class _ChoiceLogo extends StatefulWidget {
  const _ChoiceLogo({
    required this.url,
    required this.artworkPending,
    required this.logos,
    this.loadLogo,
  });

  final String url;
  final bool artworkPending;
  final _ChooserLogoMemory logos;
  final Future<Uint8List?> Function(String url)? loadLogo;

  @override
  State<_ChoiceLogo> createState() => _ChoiceLogoState();
}

class _ChoiceLogoState extends State<_ChoiceLogo>
    with AutomaticKeepAliveClientMixin {
  Uint8List? _bytes;
  var _loading = false;
  var _request = 0;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _start(widget.url);
  }

  @override
  void didUpdateWidget(_ChoiceLogo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (resolvePreviewImageUrl(oldWidget.url) ==
            resolvePreviewImageUrl(widget.url) &&
        oldWidget.artworkPending == widget.artworkPending) {
      return;
    }
    _start(widget.url);
  }

  void _start(String url) {
    final resolved = resolvePreviewImageUrl(url);
    if (resolved.isEmpty) {
      _request++;
      _loading = false;
      _bytes = null;
      return;
    }
    final cached = widget.logos[resolved];
    if (cached != null) {
      _request++;
      _loading = false;
      _bytes = cached;
      return;
    }
    _loading = true;
    _bytes = null;
    final request = ++_request;
    unawaited(
      widget.logos.load(resolved, _fetch).then((_) {
        if (!mounted || request != _request) return;
        setState(() {
          _loading = false;
          _bytes = widget.logos[resolved];
        });
      }),
    );
  }

  Future<Uint8List?> _fetch(String url) {
    final load = widget.loadLogo;
    if (load != null) return load(url);
    return LogoFetcher.fetchBytes(url);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    Widget child;
    final waitingForArtwork =
        widget.artworkPending && resolvePreviewImageUrl(widget.url).isEmpty;
    if (_loading || waitingForArtwork) {
      child = const SizedBox(
        width: 18,
        height: 18,
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    } else if (_bytes != null) {
      child = Image.memory(
        _bytes!,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        gaplessPlayback: true,
      );
    } else {
      child = const Text(
        'No logo',
        textAlign: TextAlign.center,
        style: TextStyle(color: AppColors.muted, fontSize: 11),
      );
    }
    return Container(
      width: 96,
      height: 72,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.bgTop,
        borderRadius: BorderRadius.circular(6),
      ),
      child: child,
    );
  }
}
