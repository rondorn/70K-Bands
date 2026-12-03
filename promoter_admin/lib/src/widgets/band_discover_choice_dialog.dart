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
}) {
  return showDialog<BandDiscoverChoice>(
    context: context,
    builder: (context) => BandDiscoverChoiceDialog(
      bandName: bandName,
      choices: choices,
      warning: warning,
    ),
  );
}

class BandDiscoverChoiceDialog extends StatelessWidget {
  const BandDiscoverChoiceDialog({
    super.key,
    required this.bandName,
    required this.choices,
    this.warning = '',
  });

  final String bandName;
  final List<BandDiscoverChoice> choices;
  final String warning;

  @override
  Widget build(BuildContext context) {
    final maCount = choices.where((c) => c.source != 'musicbrainz').length;
    final mbCount = choices.length - maCount;
    final height = MediaQuery.sizeOf(context).height * 0.62;
    return AlertDialog(
      backgroundColor: AppColors.panel,
      title: Text('Which $bandName?'),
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
            if (warning.trim().isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                warning.trim(),
                style: const TextStyle(color: Color(0xFFFFB86B), fontSize: 13),
              ),
            ],
            const SizedBox(height: 12),
            Expanded(
              child: ListView.separated(
                itemCount: choices.length,
                separatorBuilder: (context, index) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final choice = choices[index];
                  return _ChoiceCard(
                    choice: choice,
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
  const _ChoiceCard({required this.choice, required this.onTap});

  final BandDiscoverChoice choice;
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
                _ChoiceLogo(url: choice.logoUrl),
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

class _ChoiceLogo extends StatefulWidget {
  const _ChoiceLogo({required this.url});

  final String url;

  @override
  State<_ChoiceLogo> createState() => _ChoiceLogoState();
}

class _ChoiceLogoState extends State<_ChoiceLogo> {
  Uint8List? _bytes;
  var _loading = false;

  @override
  void initState() {
    super.initState();
    final url = resolvePreviewImageUrl(widget.url);
    if (url.isEmpty) return;
    _loading = true;
    _load(url);
  }

  Future<void> _load(String url) async {
    final raw = await LogoFetcher.fetchBytes(url);
    if (!mounted) return;
    final processed = raw == null
        ? null
        : (knockoutPureBlackPreview(raw) ?? raw);
    setState(() {
      _loading = false;
      _bytes = processed;
    });
  }

  @override
  Widget build(BuildContext context) {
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
