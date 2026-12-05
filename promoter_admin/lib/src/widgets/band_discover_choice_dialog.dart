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
}) {
  return showDialog<BandDiscoverChoice>(
    context: context,
    builder: (context) => BandDiscoverChoiceDialog(
      bandName: bandName,
      choices: choices,
      warning: warning,
      coverUpdates: coverUpdates,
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
    this.loadLogo,
  });

  final String bandName;
  final List<BandDiscoverChoice> choices;
  final String warning;

  /// MusicBrainz rows with a cover filled in after the dialog opened.
  final Stream<BandDiscoverChoice>? coverUpdates;

  /// Replaces the network fetch. Tests use this to count reloads.
  final Future<Uint8List?> Function(String url)? loadLogo;

  @override
  State<BandDiscoverChoiceDialog> createState() =>
      _BandDiscoverChoiceDialogState();
}

class _BandDiscoverChoiceDialogState extends State<BandDiscoverChoiceDialog> {
  late List<BandDiscoverChoice> _choices;
  StreamSubscription<BandDiscoverChoice>? _covers;
  final _logos = _ChooserLogoMemory();

  @override
  void initState() {
    super.initState();
    _choices = List<BandDiscoverChoice>.of(widget.choices);
    _covers = widget.coverUpdates?.listen(_onCover, onError: (_) {});
  }

  void _onCover(BandDiscoverChoice updated) {
    final next = applyDiscoverCoverUpdate(_choices, updated);
    if (identical(next, _choices) || !mounted) return;
    setState(() => _choices = next);
  }

  @override
  void dispose() {
    unawaited(_covers?.cancel() ?? Future<void>.value());
    _logos.clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final maCount = _choices.where((c) => c.source != 'musicbrainz').length;
    final mbCount = _choices.length - maCount;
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
              'Metal Archives $maCount, MusicBrainz $mbCount. '
              'Pick the booked band.',
              style: const TextStyle(color: AppColors.label, fontSize: 13),
            ),
            if (widget.warning.trim().isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                widget.warning.trim(),
                style: const TextStyle(color: Color(0xFFFFB86B), fontSize: 13),
              ),
            ],
            const SizedBox(height: 12),
            Expanded(
              child: ListView.separated(
                addAutomaticKeepAlives: true,
                itemCount: _choices.length,
                separatorBuilder: (context, index) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final choice = _choices[index];
                  final id = choice.musicBrainzUrl.isNotEmpty
                      ? choice.musicBrainzUrl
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

/// Bytes for logos already shown in this chooser. Cleared when it closes.
class _ChooserLogoMemory {
  final _bytes = <String, Uint8List>{};

  Uint8List? operator [](String url) => _bytes[url];

  void put(String url, Uint8List bytes) {
    _bytes[url] = bytes;
  }

  void clear() => _bytes.clear();
}

class _ChoiceLogo extends StatefulWidget {
  const _ChoiceLogo({required this.url, required this.logos, this.loadLogo});

  final String url;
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
        resolvePreviewImageUrl(widget.url)) {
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
    _load(resolved);
  }

  Future<void> _load(String url) async {
    final request = ++_request;
    final raw = widget.loadLogo == null
        ? await LogoFetcher.fetchBytes(url)
        : await widget.loadLogo!(url);
    if (!mounted || request != _request) return;
    // Metal Archives logos use black as the page background. Album covers
    // from Cover Art Archive are real pictures and must stay intact.
    final processed = raw == null
        ? null
        : (LogoFetcher.isMetalArchivesHost(url)
              ? (knockoutPureBlackPreview(raw) ?? raw)
              : raw);
    if (processed != null) widget.logos.put(url, processed);
    setState(() {
      _loading = false;
      _bytes = processed;
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    Widget child;
    if (_loading) {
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
