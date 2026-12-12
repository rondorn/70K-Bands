import 'package:flutter/material.dart';
import 'package:promoter_admin/src/models/festival_workspace.dart';
import 'package:promoter_admin/src/services/artists_export/artist_poster.dart';
import 'package:promoter_admin/src/services/artists_export/artist_poster_store.dart';
import 'package:promoter_admin/src/services/artists_export/logo_fetcher.dart';
import 'package:promoter_admin/src/services/artists_export/poster_html_exporter.dart';
import 'package:promoter_admin/src/services/dropbox_api.dart';
import 'package:promoter_admin/src/services/emergency_local_mode_support.dart';
import 'package:promoter_admin/src/services/export_file_saver.dart';
import 'package:promoter_admin/src/theme/app_theme.dart';
import 'package:promoter_admin/src/widgets/artist_poster_board.dart';
import 'package:promoter_admin/src/widgets/layout_breakpoints.dart';

Future<void> showArtistsExportDialog(
  BuildContext context, {
  required FestivalWorkspace workspace,
  required List<BandRow> bands,
  required DropboxApi dropboxApi,
  required bool dropboxConnected,
}) async {
  final result = await showDialog<_ArtistsExportResult>(
    context: context,
    builder: (_) => ExportArtistsDialog(
      workspace: workspace,
      bands: bands,
      dropboxApi: dropboxApi,
      dropboxConnected: dropboxConnected,
    ),
  );
  if (result == null || !context.mounted) return;
  final savedNote = result.remembered
      ? (result.savedLocally ? ' Order saved next to the artists file.' : '')
      : ' The lineup choice was not saved.';
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(
        'Exported ${result.artistCount} artist(s) to ${result.path}$savedNote',
      ),
    ),
  );
}

class ExportArtistsDialog extends StatefulWidget {
  const ExportArtistsDialog({
    super.key,
    required this.workspace,
    required this.bands,
    required this.dropboxApi,
    required this.dropboxConnected,
  });

  final FestivalWorkspace workspace;
  final List<BandRow> bands;
  final DropboxApi dropboxApi;
  final bool dropboxConnected;

  @override
  State<ExportArtistsDialog> createState() => _ExportArtistsDialogState();
}

class _ExportArtistsDialogState extends State<ExportArtistsDialog> {
  ArtistPosterLayout _layout = ArtistPosterLayout.alphabetical;
  ArtistPosterMeta _saved = ArtistPosterMeta.empty;
  bool _loading = true;
  bool _saving = false;
  String? _status;
  String? _error;

  ArtistPosterStore get _store => ArtistPosterStore(widget.dropboxApi);

  bool get _canPersist {
    if (widget.workspace.usesEmergencyLocalMode) {
      return widget.workspace.emergencyLocalPaths.artistsCsv.trim().isNotEmpty;
    }
    return widget.dropboxConnected &&
        widget.workspace.bandListUrl.trim().isNotEmpty;
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!_canPersist) {
      setState(() => _loading = false);
      return;
    }
    try {
      final saved = await _store.load(widget.workspace);
      if (!mounted) return;
      setState(() {
        _saved = saved;
        _layout = saved.layout;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = _cleanError(error);
      });
    }
  }

  Rect? _shareOrigin() {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  Future<void> _export() async {
    final shareOrigin = _shareOrigin();
    setState(() {
      _saving = true;
      _error = null;
      _status = null;
    });
    try {
      var plan = ArtistPosterPlan.build(
        saved: _saved,
        layout: _layout,
        bands: widget.bands,
        settingsDays: widget.workspace.days,
      );
      if (_layout == ArtistPosterLayout.dayCustom) {
        if (!mounted) return;
        final arranged = await showArtistPosterBoard(
          context: context,
          meta: plan.meta,
          logoUrls: {
            for (final band in widget.bands)
              if (band.name.trim().isNotEmpty)
                band.name.trim().toLowerCase(): (band.fields['imageUrl'] ?? '')
                    .trim(),
          },
        );
        if (arranged == null) {
          if (mounted) {
            setState(() {
              _saving = false;
              _status = null;
            });
          }
          return;
        }
        plan = ArtistPosterPlan.build(
          saved: arranged,
          layout: ArtistPosterLayout.dayCustom,
          bands: widget.bands,
          settingsDays: widget.workspace.days,
        );
      }
      if (plan.sections.every((section) => section.lines.isEmpty)) {
        setState(() {
          _saving = false;
          _status = null;
          _error = 'There are no artists to export.';
        });
        return;
      }

      var remembered = false;
      final localMode = widget.workspace.usesEmergencyLocalMode;
      if (_canPersist) {
        if (mounted) {
          setState(
            () => _status = localMode
                ? 'Saving lineup order next to the artists file…'
                : 'Saving lineup order…',
          );
        }
        await _store.save(widget.workspace, plan.meta);
        remembered = true;
        _saved = plan.meta;
      }

      if (mounted) setState(() => _status = 'Loading logos…');
      final sections = await PosterHtmlExporter.withBandLogos(
        plan.sections,
      );
      if (mounted) setState(() => _status = 'Building lineup…');
      final festivalLogoUrl = widget.workspace.festivalLogoUrl.trim();
      final festivalLogo = await LogoFetcher.fetchBytes(festivalLogoUrl);
      final bytes = PosterHtmlExporter.build(
        sections: sections,
        festivalName: widget.workspace.displayName,
        year: widget.workspace.eventYear,
        festivalLogoBytes: festivalLogo,
        festivalLogoMimeType: logoMimeType(festivalLogoUrl),
      );

      if (mounted) setState(() => _status = 'Saving…');
      final suggestedName =
          '${_safeName(widget.workspace.displayName)}'
          '${widget.workspace.eventYear.trim().isEmpty ? '' : '-${widget.workspace.eventYear.trim()}'}'
          '-lineup.html';
      final saved = await saveExportBytes(
        bytes: bytes,
        suggestedName: suggestedName,
        extension: 'html',
        mimeType: 'text/html',
        typeLabel: 'HTML document',
        sharePositionOrigin: shareOrigin,
      );
      if (!mounted) return;
      if (saved == null) {
        setState(() {
          _saving = false;
          _status = null;
        });
        return;
      }
      Navigator.of(context).pop(
        _ArtistsExportResult(
          path: saved.snackbarLocation,
          artistCount: plan.sections.fold<int>(
            0,
            (sum, section) => sum + section.lines.length,
          ),
          remembered: remembered,
          savedLocally: localMode && remembered,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _status = null;
        _error = _cleanError(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.bands
        .where((band) => band.name.trim().isNotEmpty)
        .length;
    return AlertDialog(
      title: const Text('Export lineup'),
      content: SizedBox(
        width: dialogContentWidth(context, desktop: 520),
        child: _loading
            ? const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(
                  child: CircularProgressIndicator(color: AppColors.accent),
                ),
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Export $count artist(s) as a text lineup. '
                    'Band pictures are not included.',
                    style: const TextStyle(
                      color: AppColors.muted,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 12),
                  RadioGroup<ArtistPosterLayout>(
                    groupValue: _layout,
                    onChanged: _saving
                        ? (_) {}
                        : (value) {
                            if (value == null) return;
                            setState(() => _layout = value);
                          },
                    child: Column(
                      children: [
                        for (final choice in _choices)
                          RadioListTile<ArtistPosterLayout>(
                            contentPadding: EdgeInsets.zero,
                            dense: true,
                            value: choice.layout,
                            title: Text(choice.title),
                            subtitle: Text(
                              choice.detail,
                              style: const TextStyle(
                                color: AppColors.muted,
                                fontSize: 12,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (widget.workspace.usesEmergencyLocalMode) ...[
                    const SizedBox(height: 8),
                    Text(
                      _canPersist
                          ? 'Local File Mode saves this order next to the artists file.'
                          : 'Set the artists CSV path to remember this order.',
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontSize: 12,
                      ),
                    ),
                  ] else if (!_canPersist) ...[
                    const SizedBox(height: 8),
                    const Text(
                      'Connect Dropbox to remember this choice and the custom '
                      'order in the artists folder.',
                      style: TextStyle(color: AppColors.muted, fontSize: 12),
                    ),
                  ],
                  if (_status != null) ...[
                    const SizedBox(height: 14),
                    Text(
                      _status!,
                      style: const TextStyle(color: AppColors.muted),
                    ),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _error!,
                      style: const TextStyle(color: AppColors.errorText),
                    ),
                  ],
                ],
              ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving || _loading ? null : _export,
          child: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(
                  _layout == ArtistPosterLayout.dayCustom
                      ? 'Arrange and export…'
                      : 'Export',
                ),
        ),
      ],
    );
  }

  static const _choices = [
    (
      layout: ArtistPosterLayout.alphabetical,
      title: 'Alphabetical',
      detail: 'One list, A to Z. Every name is the same size.',
    ),
    (
      layout: ArtistPosterLayout.dayAlphabetical,
      title: 'Day + alphabetical',
      detail: 'Grouped by day. Alphabetical within each day.',
    ),
    (
      layout: ArtistPosterLayout.dayCustom,
      title: 'Day + custom order',
      detail:
          'Grouped by day. You set the order and the Headliner, Support, or Opener size.',
    ),
  ];

  static String _safeName(String value) {
    final cleaned = value
        .trim()
        .replaceAll(RegExp(r'[^\w\s\-]+'), '')
        .replaceAll(RegExp(r'\s+'), '-');
    return cleaned.isEmpty ? 'festival' : cleaned.toLowerCase();
  }

  static String _cleanError(Object error) {
    final text = error.toString();
    const badState = 'Bad state: ';
    if (text.startsWith(badState)) return text.substring(badState.length);
    return text.startsWith('Exception: ') ? text.substring(11) : text;
  }
}

class _ArtistsExportResult {
  const _ArtistsExportResult({
    required this.path,
    required this.artistCount,
    required this.remembered,
    required this.savedLocally,
  });

  final String path;
  final int artistCount;
  final bool remembered;
  final bool savedLocally;
}
