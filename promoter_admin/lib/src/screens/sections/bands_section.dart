import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:promoter_admin/src/models/festival_workspace.dart';
import 'package:promoter_admin/src/services/artists_export/artist_export_entry.dart';
import 'package:promoter_admin/src/services/band_discover_service.dart';
import 'package:promoter_admin/src/services/day_date_alignment.dart';
import 'package:promoter_admin/src/services/description_link_markup.dart';
import 'package:promoter_admin/src/services/description_map_service.dart';
import 'package:promoter_admin/src/services/dropbox_api.dart';
import 'package:promoter_admin/src/services/http_fetch.dart';
import 'package:promoter_admin/src/services/lineup_service.dart';
import 'package:promoter_admin/src/services/youtube_url.dart';
import 'package:promoter_admin/src/services/location_parse.dart';
import 'package:promoter_admin/src/theme/app_theme.dart';
import 'package:promoter_admin/src/widgets/admin_list_filter_field.dart';
import 'package:promoter_admin/src/widgets/admin_table_cells.dart';
import 'package:promoter_admin/src/widgets/app_shell.dart';
import 'package:promoter_admin/src/widgets/band_discover_choice_dialog.dart';
import 'package:promoter_admin/src/widgets/centered_when_wrapped.dart';
import 'package:promoter_admin/src/widgets/compact_section_list.dart';
import 'package:promoter_admin/src/widgets/description_body_field.dart';
import 'package:promoter_admin/src/widgets/dropbox_folder_picker.dart';
import 'package:promoter_admin/src/widgets/export_artists_dialog.dart';
import 'package:promoter_admin/src/widgets/layout_breakpoints.dart';
import 'package:promoter_admin/src/widgets/portal_dropdown.dart';
import 'package:promoter_admin/src/widgets/schedule_vocabulary_dialog.dart';
import 'package:promoter_admin/src/widgets/url_image_preview.dart';
import 'package:url_launcher/url_launcher.dart';

class BandsSection extends StatefulWidget {
  const BandsSection({
    super.key,
    required this.workspace,
    required this.lineupService,
    required this.descriptionMapService,
    required this.dropboxApi,
    required this.tab,
    required this.onTabChanged,
    required this.onFormModeChanged,
    required this.dropboxConnected,
    required this.onConnectDropbox,
    required this.onWorkspaceChanged,
    this.onTestingDataChanged,
  });

  final FestivalWorkspace workspace;
  final LineupService lineupService;
  final DescriptionMapService descriptionMapService;
  final DropboxApi dropboxApi;
  final BandsTab tab;
  final ValueChanged<BandsTab> onTabChanged;
  final ValueChanged<bool> onFormModeChanged;
  final bool dropboxConnected;
  final Future<void> Function() onConnectDropbox;
  final Future<void> Function(FestivalWorkspace) onWorkspaceChanged;
  final VoidCallback? onTestingDataChanged;

  @override
  State<BandsSection> createState() => _BandsSectionState();
}

class _BandsSectionState extends State<BandsSection> {
  final _discover = BandDiscoverService();
  List<BandRow> _bands = [];
  String? _error;
  String? _message;
  String? _shareUrl;
  bool _loading = true;
  bool _saving = false;
  bool _discovering = false;
  String? _discoverStatus;
  String? _discoverWarnings;
  String? _discoverPickListUrl;
  String? _discoverPickListLabel;
  int? _editingIndex;
  bool _showDescription = false;
  bool _descriptionExists = false;
  DescriptionMapEntry? _descriptionEntry;
  bool _loadingDescriptionText = false;
  bool _descriptionLoadFailed = false;
  int _descriptionLoadGeneration = 0;

  final _name = TextEditingController();
  final _metalArchives = TextEditingController();
  final _musicBrainz = TextEditingController();
  final _latestAlbum = TextEditingController();
  final _site = TextEditingController();
  final _image = TextEditingController();
  final _youtube = TextEditingController();
  final _wikipedia = TextEditingController();
  final _country = TextEditingController();
  final _city = TextEditingController();
  final _state = TextEditingController();
  final _genre = TextEditingController();
  final _noteworthy = TextEditingController();
  final _priorYears = TextEditingController();
  final _description = TextEditingController();
  String _loadedDescriptionText = '';
  final _filter = TextEditingController();
  final _formScroll = ScrollController();

  /// One or more Day dropdown values (empty string = unset). Duplicates disallowed.
  List<String> _daySelections = [DropdownOptions.empty];

  /// Band name the current Metal Archives and MusicBrainz links belong to.
  /// A Discover after this name changes clears those links first.
  String _nameForCurrentLinks = '';

  bool get _isEditing => _editingIndex != null;
  bool get _useCityState => widget.workspace.useCityStateField;
  bool get _canEdit => widget.workspace.canEditBands;

  /// Approved Day labels from Settings (same list as Schedule Entry).
  List<String> get _approvedDays =>
      DayDateAlignment.meaningful(widget.workspace.days);

  /// Options for Day dropdown [index]: blank + approved labels not used elsewhere.
  List<String> _dayOptionsFor(int index) {
    final taken = <String>{
      for (var i = 0; i < _daySelections.length; i++)
        if (i != index && _daySelections[i].trim().isNotEmpty)
          _daySelections[i].trim(),
    };
    final available = [
      for (final day in _approvedDays)
        if (!taken.contains(day)) day,
    ];
    return DropdownOptions.withEmpty(available);
  }

  String get _joinedDayField => DayDateAlignment.joinDayTokens(
    _daySelections,
    preferredOrder: _approvedDays,
  );

  /// Keep chosen Days in Settings → Days order; trailing blank only when adding.
  void _syncDaySelectionsOrder({bool keepTrailingBlank = false}) {
    final ordered = DayDateAlignment.orderDayTokens(
      _daySelections,
      preferredOrder: _approvedDays,
    );
    if (ordered.isEmpty) {
      _daySelections = [DropdownOptions.empty];
      return;
    }
    _daySelections = [...ordered, if (keepTrailingBlank) DropdownOptions.empty];
  }

  void _setDaySelection(int index, String? value) {
    if (index < 0 || index >= _daySelections.length) return;
    final next = value ?? DropdownOptions.empty;
    if (next.trim().isNotEmpty) {
      for (var i = 0; i < _daySelections.length; i++) {
        if (i != index && _daySelections[i].trim() == next.trim()) {
          return;
        }
      }
    }
    setState(() {
      _daySelections[index] = next;
      _syncDaySelectionsOrder();
    });
  }

  void _addDaySelection() {
    if (!_canEdit || _approvedDays.isEmpty) return;
    final remaining = _approvedDays
        .where(
          (day) => !_daySelections.any((selected) => selected.trim() == day),
        )
        .toList();
    if (remaining.isEmpty) return;
    setState(() {
      _syncDaySelectionsOrder(keepTrailingBlank: true);
    });
  }

  void _removeDaySelection(int index) {
    if (!_canEdit || _daySelections.length <= 1) return;
    setState(() {
      _daySelections.removeAt(index);
      _syncDaySelectionsOrder();
    });
  }

  /// File order stays as entered; alphabetical is display-only.
  List<int> get _bandsDisplayOrder {
    final indices = <int>[
      for (var i = 0; i < _bands.length; i++)
        if (adminListQueryMatches(_filter.text, [
          _bands[i].name,
          _bands[i].country,
          _bands[i].genre,
          _bands[i].noteworthy,
          _bands[i].day,
        ]))
          i,
    ];
    indices.sort((a, b) {
      final byName = _bands[a].name.toLowerCase().compareTo(
        _bands[b].name.toLowerCase(),
      );
      if (byName != 0) return byName;
      return a.compareTo(b);
    });
    return indices;
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant BandsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tab != BandsTab.add && widget.tab == BandsTab.add) {
      // Opening form from list Add (unless already editing).
      if (_editingIndex == null) {
        _clearForm();
        _resetDescriptionState();
      }
    }
    if (widget.tab == BandsTab.list && oldWidget.tab != BandsTab.list) {
      _editingIndex = null;
      _resetDescriptionState();
    }
    if (!_sameDays(oldWidget.workspace.days, widget.workspace.days)) {
      _dropMissingDaySelections();
    }
  }

  bool _sameDays(List<String> left, List<String> right) {
    if (left.length != right.length) return false;
    for (var i = 0; i < left.length; i++) {
      if (left[i] != right[i]) return false;
    }
    return true;
  }

  void _dropMissingDaySelections() {
    final approved = {
      for (final day in DayDateAlignment.meaningful(widget.workspace.days)) day,
    };
    _daySelections = [
      for (final day in _daySelections)
        if (day.trim().isEmpty || approved.contains(day.trim())) day,
    ];
    _syncDaySelectionsOrder();
  }

  Future<void> _editDays() async {
    final edited = await showScheduleDaysDialog(
      context: context,
      days: widget.workspace.days,
      dates: widget.workspace.dates,
    );
    if (edited == null || !mounted) return;
    await widget.onWorkspaceChanged(
      widget.workspace.copyWith(days: edited.days, dates: edited.dates),
    );
    if (!mounted) return;
    setState(() {
      _dropMissingDaySelections();
      _message = 'Days saved to preferences.';
      _error = null;
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _metalArchives.dispose();
    _musicBrainz.dispose();
    _latestAlbum.dispose();
    _site.dispose();
    _image.dispose();
    _youtube.dispose();
    _wikipedia.dispose();
    _country.dispose();
    _city.dispose();
    _state.dispose();
    _genre.dispose();
    _noteworthy.dispose();
    _priorYears.dispose();
    _description.dispose();
    _filter.dispose();
    _formScroll.dispose();
    super.dispose();
  }

  /// The save button is at the bottom of the artist form. Scroll back to the
  /// error banner so a blocked save is visible without a manual scroll.
  void _showFormError(String message) {
    setState(() => _error = message);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_formScroll.hasClients) return;
      _formScroll.animateTo(
        0,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  void _clearForm() {
    _name.clear();
    _metalArchives.clear();
    _musicBrainz.clear();
    _latestAlbum.clear();
    _site.clear();
    _image.clear();
    _youtube.clear();
    _wikipedia.clear();
    _country.clear();
    _city.clear();
    _state.clear();
    _genre.clear();
    _noteworthy.clear();
    _priorYears.clear();
    _daySelections = [DropdownOptions.empty];
    _description.clear();
    _loadedDescriptionText = '';
    _nameForCurrentLinks = '';
    _discoverStatus = null;
    _discoverWarnings = null;
    _discoverPickListUrl = null;
    _discoverPickListLabel = null;
  }

  void _fillForm(BandRow band) {
    _name.text = band.name;
    _nameForCurrentLinks = band.name.trim();
    final storedLink = (band.fields['metalArchives'] ?? '').trim();
    if (bandLinkFieldForUrl(storedLink) == StoredBandLinkField.musicBrainz) {
      _metalArchives.clear();
      _musicBrainz.text = storedLink;
    } else {
      _metalArchives.text = storedLink;
      _musicBrainz.clear();
    }
    _latestAlbum.clear();
    _site.text = (band.fields['officalSite'] ?? '').trim();
    _image.text = displayShareUrl((band.fields['imageUrl'] ?? '').trim());
    _youtube.text = (band.fields['youtube'] ?? '').trim();
    _wikipedia.text = (band.fields['wikipedia'] ?? '').trim();
    _country.text = band.country;
    _city.text = (band.fields['city'] ?? '').trim();
    _state.text = _normalizedState((band.fields['state'] ?? '').trim());
    _genre.text = band.genre;
    _noteworthy.text = (band.fields['noteworthy'] ?? '').trim();
    _priorYears.text = (band.fields['priorYears'] ?? '').trim();
    final days = DayDateAlignment.orderDayTokens(
      DayDateAlignment.parseDayTokens(band.day),
      preferredOrder: _approvedDays,
    );
    _daySelections = days.isEmpty ? [DropdownOptions.empty] : [...days];
    _discoverStatus = null;
    _discoverWarnings = null;
    _discoverPickListUrl = null;
    _discoverPickListLabel = null;
  }

  String _normalizedState(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    return stateNameToCode(trimmed);
  }

  String _schemeStrippedImage(String raw) => stripHttpScheme(raw);

  /// Official site is stored without `http://` or `https://`.
  String _officialSiteForSave(String raw) {
    final site = stripHttpScheme(raw);
    return site;
  }

  /// Channel URLs need a query string so installed iOS apps do not 404.
  String _youtubeForSave(String raw) {
    final youtube = normalizeYoutubeUrlForInstalledIos(raw);
    return youtube;
  }

  String _normalizeBandImageUrl(String raw) {
    if (raw.isEmpty) return '';
    final lower = raw.toLowerCase();
    if (lower.contains('dropbox.com')) {
      var value = raw;
      if (!lower.startsWith('http://') && !lower.startsWith('https://')) {
        value = 'https://$value';
      }
      return normalizeDropboxUrl(value);
    }
    return raw;
  }

  void _resetDescriptionState() {
    _descriptionLoadGeneration++;
    _showDescription = false;
    _descriptionExists = false;
    _descriptionEntry = null;
    _loadingDescriptionText = false;
    _descriptionLoadFailed = false;
    _loadedDescriptionText = '';
    _description.clear();
  }

  Future<void> _loadDescriptionStatusForBand(String name) async {
    _resetDescriptionState();
    final generation = _descriptionLoadGeneration;
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    try {
      final entries = await widget.descriptionMapService.load(widget.workspace);
      if (!mounted || generation != _descriptionLoadGeneration) return;
      for (final entry in entries) {
        if (entry.band.toLowerCase() != trimmed.toLowerCase()) continue;
        if (entry.url.trim().isEmpty) continue;
        setState(() {
          _descriptionExists = true;
          _descriptionEntry = entry;
          _showDescription = true;
          _loadingDescriptionText = true;
          _descriptionLoadFailed = false;
        });
        await _loadDescriptionTextForEdit(generation);
        return;
      }
    } catch (_) {}
  }

  Future<void> _loadDescriptionTextForEdit(int generation) async {
    final entry = _descriptionEntry;
    if (entry == null || entry.url.trim().isEmpty) return;
    if (!mounted || generation != _descriptionLoadGeneration) return;
    setState(() {
      _loadingDescriptionText = true;
      _descriptionLoadFailed = false;
    });
    try {
      final text = await widget.descriptionMapService.loadDescriptionText(
        entry.url,
        mapDate: entry.date,
      );
      if (!mounted || generation != _descriptionLoadGeneration) return;
      setState(() {
        _description.text = text;
        _loadedDescriptionText = text;
        _loadingDescriptionText = false;
      });
    } catch (e) {
      if (!mounted || generation != _descriptionLoadGeneration) return;
      setState(() {
        _loadingDescriptionText = false;
        _descriptionLoadFailed = true;
      });
      _showFormError('Could not load the description: $e');
    }
  }

  void _toggleDescriptionSection(bool on) {
    setState(() {
      _showDescription = on;
    });
    if (on &&
        _descriptionExists &&
        _description.text.trim().isEmpty &&
        !_loadingDescriptionText) {
      _loadDescriptionTextForEdit(_descriptionLoadGeneration);
    }
  }

  Future<String?> _promptDescriptionFolder() {
    return showDropboxFolderPicker(
      context: context,
      dropboxApi: widget.dropboxApi,
      title: 'Where should descriptions be saved?',
    );
  }

  Future<({String? note, String? handoffLink})> _saveDescriptionChanges(
    String name,
  ) async {
    if (!_showDescription) return (note: null, handoffLink: null);

    final editingExisting = _descriptionExists && _descriptionEntry != null;
    if (editingExisting) {
      if (_loadingDescriptionText) {
        throw StateError('Description is still loading.');
      }
      if (_descriptionLoadFailed && _description.text.trim().isEmpty) {
        return (note: null, handoffLink: null);
      }
      if (!widget.workspace.canEditDescriptions) {
        throw StateError(
          'Description map write access is required to edit descriptions.',
        );
      }
      if (widget.workspace.descriptionMapUrl.trim().isEmpty) {
        throw StateError(
          'Description map URL is not configured — Load festival data in Settings.',
        );
      }

      final text = _description.text;
      if (text.trim().isEmpty) {
        throw StateError('Description text is required.');
      }
      if (descriptionTextUnchanged(_loadedDescriptionText, text)) {
        return (note: null, handoffLink: null);
      }
      final url = _descriptionEntry!.url.trim();
      if (url.isEmpty) {
        throw StateError('No description URL to update.');
      }
      final wrote = await widget.descriptionMapService
          .updateDescriptionTextInPlace(
            workspace: widget.workspace,
            labelName: name,
            shareUrl: url,
            text: text,
          );
      if (!wrote) return (note: null, handoffLink: null);
      return (note: ' Description updated.', handoffLink: null);
    }

    final descriptionText = _description.text.trim();
    if (descriptionText.isEmpty) {
      return (note: null, handoffLink: null);
    }

    if (widget.workspace.canEditDescriptions) {
      if (widget.workspace.descriptionMapUrl.trim().isEmpty) {
        throw StateError(
          'Description map URL is not configured — '
          'Load festival data in Settings, or hide the description section.',
        );
      }
      await widget.descriptionMapService.writeDescriptionAndUpsertMap(
        workspace: widget.workspace,
        labelName: name,
        text: descriptionText,
      );
      return (
        note: ' Description saved and added to the map.',
        handoffLink: null,
      );
    }

    final handoffLink = await widget.descriptionMapService
        .writeDescriptionFileForUser(
          labelName: name,
          text: descriptionText,
          promptForFolder: _promptDescriptionFolder,
        );
    return (
      note:
          ' Description file saved — copy the link below for the description admin.',
      handoffLink: handoffLink,
    );
  }

  /// MusicBrainz is not its own CSV column. The saved Metal Archives cell
  /// gets that URL when the Metal Archives field is blank. The fields
  /// themselves stay as the user left them.
  String _metalArchivesLinkForSave() {
    final metalArchives = _metalArchives.text.trim();
    final musicBrainz = _musicBrainz.text.trim();
    if (metalArchives.isEmpty && musicBrainz.isNotEmpty) {
      return musicBrainz;
    }
    return metalArchives;
  }

  BandRow _rowFromForm(String name) {
    final fields = <String, String>{
      'bandName': name,
      'officalSite': _officialSiteForSave(_site.text),
      'imageUrl': _normalizeBandImageUrl(_image.text.trim()),
      'youtube': _youtubeForSave(_youtube.text),
      'metalArchives': _metalArchivesLinkForSave(),
      'wikipedia': _wikipedia.text.trim(),
      'country': _country.text.trim(),
      'genre': _genre.text.trim(),
      'noteworthy': _noteworthy.text.trim(),
      'priorYears': _priorYears.text.trim(),
      'Day': _joinedDayField,
    };
    if (_useCityState) {
      fields['city'] = _city.text.trim();
      fields['state'] = _normalizedState(_state.text);
    }
    return BandRow(fields);
  }

  Future<void> _load({bool forceRefresh = false}) async {
    if (forceRefresh) {
      setState(() {
        _loading = true;
        _error = null;
      });
      try {
        final bands = await widget.lineupService.load(
          widget.workspace,
          forceRefresh: true,
        );
        if (!mounted) return;
        setState(() {
          _bands = bands;
          _loading = false;
        });
      } catch (e) {
        if (!mounted) return;
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
      return;
    }

    // Soft load: show local cache immediately; refresh expired/missing in background.
    setState(() => _error = null);
    try {
      final soft = await widget.lineupService.loadSoft(widget.workspace);
      if (!mounted) return;
      setState(() {
        _bands = soft.bands;
        _loading = false;
      });
      if (soft.shouldRefreshInBackground) {
        unawaited(_refreshInBackground());
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _refreshInBackground() async {
    try {
      final bands = await widget.lineupService.refreshInBackground(
        widget.workspace,
      );
      if (!mounted || bands == null) return;
      setState(() => _bands = bands);
    } catch (_) {
      // Keep showing stale/empty; user can tap Refresh.
    }
  }

  Future<void> _runDiscover() async {
    final band = _name.text.trim();
    // Old page links would make Discover reload the previous band.
    if (band.toLowerCase() != _nameForCurrentLinks.toLowerCase()) {
      _metalArchives.clear();
      _musicBrainz.clear();
      _nameForCurrentLinks = band;
    }
    final ma = _metalArchives.text.trim();
    final mb = _musicBrainz.text.trim();
    if (ma.isEmpty && mb.isEmpty && band.isEmpty) {
      setState(() {
        _discoverStatus =
            'Enter a Metal Archives URL, Bandcamp URL, MusicBrainz URL, or band name.';
        _discoverWarnings = null;
        _discoverPickListUrl = null;
        _discoverPickListLabel = null;
      });
      return;
    }
    setState(() {
      _discovering = true;
      _discoverWarnings = null;
      _discoverPickListUrl = null;
      _discoverPickListLabel = null;
      if (ma.isNotEmpty) {
        _discoverStatus = Platform.isIOS
            ? 'Querying Metal Archives (may take ~15–30s)…'
            : 'Querying Metal Archives…';
      } else if (mb.isNotEmpty) {
        _discoverStatus = 'Querying MusicBrainz…';
      } else {
        _discoverStatus =
            'Searching Metal Archives, Bandcamp, and MusicBrainz…';
      }
    });
    try {
      final result = await _discover.discover(
        metalArchivesUrl: ma,
        musicBrainzUrl: mb,
        bandName: band,
      );
      if (!mounted) {
        result.cancelCoverPreview();
        return;
      }
      if (result.needsChoice) {
        setState(() => _discovering = false);
        BandDiscoverChoice? choice;
        try {
          choice = await showBandDiscoverChoiceDialog(
            context: context,
            bandName: band,
            choices: result.choices,
            warning: result.warnings.join(' '),
            coverUpdates: result.coverUpdates,
            warningUpdates: result.warningUpdates,
          );
        } finally {
          result.cancelCoverPreview();
        }
        if (!mounted) return;
        if (choice == null) {
          setState(() {
            _discovering = false;
            _discoverStatus =
                'None of the matches were selected. Fill the form yourself, '
                'or paste a page URL and Discover again.';
            _discoverWarnings = result.warnings.isEmpty
                ? null
                : result.warnings.join(' ');
            _discoverPickListUrl = null;
            _discoverPickListLabel = null;
          });
          return;
        }
        final selected = choice;
        setState(() {
          _discovering = true;
          _discoverStatus =
              'Loading ${selected.name} from ${selected.sourceLabel}…';
          _discoverWarnings = null;
          _discoverPickListUrl = null;
          _discoverPickListLabel = null;
        });
        final picked = await _discover.discover(
          metalArchivesUrl: selected.source == 'metal_archives'
              ? selected.metalArchivesUrl
              : '',
          bandcampUrl: selected.source == 'bandcamp'
              ? selected.bandcampUrl
              : '',
          musicBrainzUrl: selected.source == 'musicbrainz'
              ? selected.musicBrainzUrl
              : '',
          bandName: selected.name,
        );
        if (!mounted) return;
        if (selected.source == 'bandcamp' &&
            selected.logoUrl.trim().isNotEmpty) {
          // The chooser logo is TheAudioDB when that service had one, and
          // the Bandcamp picture otherwise. The page image is often album art.
          picked.data['imageUrl'] = _schemeStrippedImage(selected.logoUrl);
        } else if ((picked.data['imageUrl'] ?? '').trim().isEmpty &&
            selected.logoUrl.trim().isNotEmpty) {
          picked.data['imageUrl'] = _schemeStrippedImage(selected.logoUrl);
        }
        _showDiscoverResult(picked);
        return;
      }
      if (!result.ok) {
        setState(() {
          _discovering = false;
          _discoverStatus = result.error;
          _discoverWarnings = result.warnings.isEmpty
              ? null
              : result.warnings.join(' ');
          _discoverPickListUrl = result.pickListUrl.isEmpty
              ? null
              : result.pickListUrl;
          _discoverPickListLabel = result.pickListLabel.isEmpty
              ? null
              : result.pickListLabel;
        });
        return;
      }
      _showDiscoverResult(result);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _discovering = false;
        _discoverStatus = 'Request failed: $e';
        _discoverPickListUrl = null;
        _discoverPickListLabel = null;
      });
    }
  }

  void _showDiscoverResult(DiscoverResult result) {
    if (!result.ok) {
      setState(() {
        _discovering = false;
        _discoverStatus = result.error;
        _discoverWarnings = result.warnings.isEmpty
            ? null
            : result.warnings.join(' ');
        _discoverPickListUrl = result.pickListUrl.isEmpty
            ? null
            : result.pickListUrl;
        _discoverPickListLabel = result.pickListLabel.isEmpty
            ? null
            : result.pickListLabel;
      });
      return;
    }
    void fill(TextEditingController c, String key) {
      final v = result.data[key];
      if (v != null) c.text = v;
    }

    fill(_name, 'bandName');
    fill(_metalArchives, 'metalArchives');
    fill(_musicBrainz, 'musicBrainz');
    _nameForCurrentLinks = _name.text.trim();
    fill(_latestAlbum, 'latestAlbum');
    fill(_site, 'officalSite');
    fill(_image, 'imageUrl');
    fill(_youtube, 'youtube');
    fill(_wikipedia, 'wikipedia');
    fill(_country, 'country');
    fill(_genre, 'genre');
    if (_useCityState) {
      fill(_city, 'city');
      final stateRaw = result.data['state'];
      if (stateRaw != null && stateRaw.trim().isNotEmpty) {
        _state.text = _normalizedState(stateRaw);
      }
    }

    setState(() {
      _discovering = false;
      _discoverStatus = 'Populated from ${result.source}.';
      _discoverWarnings = result.warnings.isEmpty
          ? null
          : result.warnings.join(' ');
      _discoverPickListUrl = null;
      _discoverPickListLabel = null;
    });
  }

  Future<void> _saveBand() async {
    if (!_canEdit) return;
    final name = _name.text.trim();
    if (name.isEmpty) {
      _showFormError('Artist name is required.');
      return;
    }
    final existing = LineupService.bandNamed(
      _bands,
      name,
      exceptIndex: _editingIndex,
    );
    if (existing != null) {
      _showFormError(
        '“${existing.name}” is already in the lineup. '
        'Edit that artist instead of saving another record with the same name.',
      );
      return;
    }
    if (!widget.dropboxConnected) {
      await widget.onConnectDropbox();
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
      _message = null;
    });
    try {
      final updated = List<BandRow>.from(_bands);
      final row = _rowFromForm(name);
      final editIdx = _editingIndex;
      if (editIdx != null && editIdx >= 0 && editIdx < updated.length) {
        updated[editIdx] = row;
      } else {
        updated.add(row);
      }
      // Keep file order as entered; alphabetical sorting is display-only.
      final saved = await widget.lineupService.save(widget.workspace, updated);

      final descriptionResult = await _saveDescriptionChanges(name);
      final descriptionNote = descriptionResult.note ?? '';
      final handoffLink = descriptionResult.handoffLink;

      _clearForm();
      setState(() {
        _bands = saved;
        _saving = false;
        _editingIndex = null;
        _resetDescriptionState();
        _shareUrl = handoffLink != null ? displayShareUrl(handoffLink) : null;
        _message = editIdx != null
            ? 'Updated “$name” in Testing artists.$descriptionNote'
            : 'Saved “$name” to Testing artists.$descriptionNote';
      });
      widget.onTabChanged(BandsTab.list);
      widget.onTestingDataChanged?.call();
    } catch (e) {
      setState(() => _saving = false);
      _showFormError(e.toString());
    }
  }

  void _startAdd() {
    if (!_canEdit) return;
    setState(() {
      _editingIndex = null;
      _resetDescriptionState();
      _error = null;
      _clearForm();
    });
    widget.onFormModeChanged(false);
    widget.onTabChanged(BandsTab.add);
  }

  void _startEdit(int index) {
    if (!_canEdit) return;
    final band = _bands[index];
    setState(() {
      _editingIndex = index;
      _resetDescriptionState();
      _error = null;
      _fillForm(band);
    });
    _loadDescriptionStatusForBand(band.name);
    widget.onFormModeChanged(true);
    widget.onTabChanged(BandsTab.add);
  }

  Future<void> _deleteBand(int index) async {
    if (!_canEdit) return;
    final band = _bands[index];
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.panel,
        title: const Text('Remove band'),
        content: Text('Remove ${band.name} from the artists list?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    if (!widget.dropboxConnected) {
      await widget.onConnectDropbox();
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final updated = List<BandRow>.from(_bands)..removeAt(index);
      final saved = await widget.lineupService.save(widget.workspace, updated);
      setState(() {
        _bands = saved;
        _saving = false;
        _message = 'Removed “${band.name}” from Testing artists.';
      });
      widget.onTestingDataChanged?.call();
    } catch (e) {
      setState(() {
        _saving = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.accent),
      );
    }

    if (widget.tab == BandsTab.add) {
      return _buildForm();
    }
    return _buildList();
  }

  Widget _buildList() {
    final order = _bandsDisplayOrder;
    final filtering = _filter.text.trim().isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_message != null) StatusBanner(text: _message!),
        if (_error != null) StatusBanner(text: _error!, isError: true),
        if (_shareUrl != null)
          Container(
            margin: const EdgeInsets.only(bottom: 16),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF1A2430),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFF6B8CFF)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Share this URL with whoever maintains the description map:',
                  style: TextStyle(color: AppColors.label),
                ),
                const SizedBox(height: 6),
                SelectableText(
                  displayShareUrl(_shareUrl!),
                  style: const TextStyle(color: AppColors.heading),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () async {
                    final url = displayShareUrl(_shareUrl!);
                    await Clipboard.setData(ClipboardData(text: url));
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('URL copied to clipboard')),
                    );
                  },
                  child: const Text('Copy URL'),
                ),
              ],
            ),
          ),
        if (!_canEdit)
          const Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: StatusBanner(
              text:
                  'View only — no Dropbox write access to the artists list. '
                  'Add, Edit, and Delete are disabled.',
            ),
          ),
        if (_saving) const LinearProgressIndicator(color: AppColors.accent),
        Expanded(
          child: PortalPanel(
            padding: listPanelPadding(context),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.workspace.bandListUrl.isNotEmpty)
                  Padding(
                    padding: EdgeInsets.only(
                      bottom: listPanelSectionGap(context),
                    ),
                    child: Text(
                      'Reading from: ${displayShareUrl(widget.workspace.bandListUrl)}',
                      style: TextStyle(
                        color: AppColors.muted,
                        fontSize: isCompactLayout(context) ? 12 : 13,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                Row(
                  children: [
                    Flexible(
                      fit: FlexFit.loose,
                      child: FilledButton(
                        onPressed: _canEdit ? _startAdd : null,
                        child: const Text(
                          'Add artist',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Flexible(
                      child: AdminListFilterField(
                        controller: _filter,
                        hintText: 'Filter artists',
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Flexible(
                      fit: FlexFit.loose,
                      child: OutlinedButton.icon(
                        onPressed: _bands.isEmpty
                            ? null
                            : () => showArtistsExportDialog(
                                context,
                                workspace: widget.workspace,
                                bands: _bands,
                                dropboxApi: widget.dropboxApi,
                                dropboxConnected: widget.dropboxConnected,
                              ),
                        icon: const Icon(Icons.ios_share_outlined, size: 18),
                        label: const Text('Export…'),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: listPanelSectionGap(context)),
                Expanded(
                  child: _bands.isEmpty
                      ? const Text(
                          'No artists in the Testing lineup yet.',
                          style: TextStyle(color: AppColors.muted),
                        )
                      : order.isEmpty
                      ? const Text(
                          'No artists match that filter.',
                          style: TextStyle(color: AppColors.muted),
                        )
                      : isTruncatedListLayout(context)
                      ? _buildCompactBandsList(order)
                      : LayoutBuilder(
                          builder: (context, constraints) {
                            final duoPortrait = isUnfoldedDuoPortrait(context);
                            return AdminListTableFrame(
                              viewportWidth: constraints.maxWidth,
                              duoPortrait: duoPortrait,
                              child: DataTable(
                                columnSpacing: 14,
                                horizontalMargin: 8,
                                headingRowHeight: 40,
                                dataRowMinHeight: 40,
                                dataRowMaxHeight: adminTableRowHeight,
                                dividerThickness: 1,
                                border: TableBorder(
                                  horizontalInside: BorderSide(
                                    color: AppColors.panelBorder.withValues(
                                      alpha: 0.85,
                                    ),
                                  ),
                                  verticalInside: BorderSide(
                                    color: AppColors.panelBorder.withValues(
                                      alpha: 0.55,
                                    ),
                                  ),
                                ),
                                headingRowColor: WidgetStateProperty.all(
                                  const Color(0xFF222222),
                                ),
                                columns: [
                                  DataColumn(
                                    columnWidth: adminTableWideFlexColumn,
                                    label: Text('Band'),
                                  ),
                                  if (!duoPortrait)
                                    DataColumn(
                                      columnWidth: adminTableFlexColumn,
                                      label: const Text('Country'),
                                    ),
                                  if (!duoPortrait)
                                    DataColumn(
                                      columnWidth: adminTableWideFlexColumn,
                                      label: Text('Genre'),
                                    ),
                                  DataColumn(
                                    columnWidth: duoPortrait
                                        ? adminTableShortDayColumn
                                        : adminTableFlexColumn,
                                    label: Text('Day'),
                                  ),
                                  if (!duoPortrait)
                                    DataColumn(
                                      columnWidth: adminTableWideFlexColumn,
                                      label: const Text('Noteworthy'),
                                    ),
                                  DataColumn(
                                    columnWidth: adminTableActionsColumn,
                                    label: adminTableActionsHeading(),
                                  ),
                                ],
                                rows: [
                                  for (final i in order)
                                    DataRow(
                                      cells: [
                                        DataCell(
                                          adminTableText(_bands[i].name),
                                        ),
                                        if (!duoPortrait)
                                          DataCell(
                                            adminTableText(_bands[i].country),
                                          ),
                                        if (!duoPortrait)
                                          DataCell(
                                            adminTableText(_bands[i].genre),
                                          ),
                                        DataCell(
                                          adminTableText(
                                            DayDateAlignment.displayDayTokens(
                                              _bands[i].day,
                                              preferredOrder: _approvedDays,
                                            ),
                                            maxLines: duoPortrait ? 1 : null,
                                            overflow: duoPortrait
                                                ? TextOverflow.ellipsis
                                                : null,
                                          ),
                                        ),
                                        if (!duoPortrait)
                                          DataCell(
                                            adminTableText(
                                              _bands[i].noteworthy,
                                            ),
                                          ),
                                        DataCell(
                                          adminTableActionsCell([
                                            OutlinedButton(
                                              style: OutlinedButton.styleFrom(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 12,
                                                      vertical: 8,
                                                    ),
                                                minimumSize: Size.zero,
                                                tapTargetSize:
                                                    MaterialTapTargetSize
                                                        .shrinkWrap,
                                              ),
                                              onPressed: !_canEdit || _saving
                                                  ? null
                                                  : () => _startEdit(i),
                                              child: const Text('Edit'),
                                            ),
                                            OutlinedButton(
                                              style: OutlinedButton.styleFrom(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 12,
                                                      vertical: 8,
                                                    ),
                                                minimumSize: Size.zero,
                                                tapTargetSize:
                                                    MaterialTapTargetSize
                                                        .shrinkWrap,
                                              ),
                                              onPressed: !_canEdit || _saving
                                                  ? null
                                                  : () => _deleteBand(i),
                                              child: const Text('Delete'),
                                            ),
                                          ]),
                                        ),
                                      ],
                                    ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
                SectionRefreshFooter(
                  label: filtering
                      ? '${order.length} of ${_bands.length} artist(s) — Refresh'
                      : '${_bands.length} artist(s) — Refresh',
                  onRefresh: () => _load(forceRefresh: true),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCompactBandsList(List<int> order) {
    final actionStyle = compactListActionStyle();
    return CompactSectionList(
      children: [
        for (final i in order)
          CompactSectionListRow(
            title: _bands[i].name,
            actions: [
              OutlinedButton(
                style: actionStyle,
                onPressed: !_canEdit || _saving ? null : () => _startEdit(i),
                child: const Text('Edit'),
              ),
              OutlinedButton(
                style: actionStyle,
                onPressed: !_canEdit || _saving ? null : () => _deleteBand(i),
                child: const Text('Delete'),
              ),
            ],
          ),
      ],
    );
  }

  Widget _buildDescriptionSection() {
    final hasExisting = _descriptionExists;
    return FormRow(
      label: 'Description',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: _showDescription,
            onChanged: (v) => _toggleDescriptionSection(v ?? false),
            title: Text(
              hasExisting ? 'Description' : 'Add description',
              style: const TextStyle(color: AppColors.heading, fontSize: 15),
            ),
            activeColor: AppColors.accent,
          ),
          if (!_showDescription)
            HintText(
              hasExisting
                  ? 'Unchecking hides the description. It stays saved.'
                  : (widget.workspace.canEditDescriptions
                        ? 'Check to add a description here, or use the '
                              'Descriptions section — both update the same map.'
                        : 'Check to add a description file here (handoff link '
                              'shown after save), or use the Descriptions section.'),
            ),
          if (_showDescription) ...[
            const SizedBox(height: 6),
            if (_loadingDescriptionText)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(
                  child: CircularProgressIndicator(color: AppColors.accent),
                ),
              )
            else
              DescriptionBodyField(
                controller: _description,
                maxLines: 12,
                minLines: 8,
                hintText: 'Band description text…',
              ),
            HintText(
              hasExisting
                  ? 'Edits here update the same description as the '
                        'Descriptions section.'
                  : (widget.workspace.canEditDescriptions
                        ? 'Writes the description file and adds it to the '
                              'description map automatically.'
                        : 'Saves to your Dropbox folder; you will get a link to '
                              'share with the description admin.'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildForm() {
    return SingleChildScrollView(
      controller: _formScroll,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      child: PortalPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_error != null) StatusBanner(text: _error!, isError: true),
            if (_message != null) StatusBanner(text: _message!),
            if (!widget.dropboxConnected)
              const StatusBanner(
                text: 'Connect Dropbox in Settings to save artists.',
                isError: true,
              ),
            UrlImagePreview(controller: _image),
            FormRow(
              label: 'Artist name',
              requiredField: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(controller: _name),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: _discovering ? null : _runDiscover,
                    child: Text(_discovering ? 'Discovering…' : 'Discover'),
                  ),
                  if (_discoverStatus != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      _discoverStatus!,
                      style: TextStyle(
                        color: _discoverStatus!.startsWith('Populated')
                            ? AppColors.successText
                            : AppColors.muted,
                        fontSize: 13,
                      ),
                    ),
                  ],
                  if (_discoverPickListUrl != null) ...[
                    const SizedBox(height: 4),
                    TextButton(
                      onPressed: () async {
                        final uri = Uri.tryParse(_discoverPickListUrl!);
                        if (uri == null) return;
                        await launchUrl(
                          uri,
                          mode: LaunchMode.externalApplication,
                        );
                      },
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        foregroundColor: AppColors.accent,
                      ),
                      child: Text(
                        _discoverPickListLabel ?? 'Open search results',
                        style: const TextStyle(
                          fontSize: 13,
                          decoration: TextDecoration.underline,
                        ),
                      ),
                    ),
                  ],
                  if (_discoverWarnings != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      _discoverWarnings!,
                      style: const TextStyle(
                        color: Color(0xFFFFB86B),
                        fontSize: 13,
                      ),
                    ),
                  ],
                  const HintText(
                    'Standard: type the band name, click Discover, then verify. '
                    'Discover checks Metal Archives, Bandcamp, and MusicBrainz '
                    'at the same time. If several bands share that name, the '
                    'list puts Metal Archives first, then Bandcamp, then '
                    'MusicBrainz. Pick one from the list '
                    '(logo, city, country, and genre), or choose None of the '
                    'above and fill the form yourself. You can always edit or '
                    'replace any field by hand.',
                  ),
                ],
              ),
            ),
            FormRow(
              label: 'Metal Archives',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: _metalArchives,
                    decoration: const InputDecoration(
                      hintText: 'https://www.metal-archives.com/bands/...',
                    ),
                  ),
                  const HintText(
                    'Optional. Band page URL; stored with https://. '
                    'Discover uses this when provided.',
                  ),
                ],
              ),
            ),
            FormRow(
              label: 'MusicBrainz',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: _musicBrainz,
                    decoration: const InputDecoration(
                      hintText: 'https://musicbrainz.org/artist/...',
                    ),
                  ),
                  const HintText(
                    'Artist page URL. If Metal Archives is empty, this URL is saved in that CSV column.',
                  ),
                ],
              ),
            ),
            FormRow(
              label: 'Latest album',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(controller: _latestAlbum),
                  const HintText(
                    'Optional. From discography; used for YouTube search only '
                    '(not saved to CSV).',
                  ),
                ],
              ),
            ),
            FormRow(
              label: 'Official site',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(controller: _site),
                  const HintText('Stored without https://.'),
                ],
              ),
            ),
            FormRow(
              label: 'Image URL',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(controller: _image),
                  const HintText('Stored without https://.'),
                ],
              ),
            ),
            FormRow(
              label: 'YouTube',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(controller: _youtube),
                  const HintText(
                    'Search URL; stored with https://. Filled by Discover. Channel links get ?hl=en so current iOS apps can open them.',
                  ),
                ],
              ),
            ),
            FormRow(
              label: 'Wikipedia',
              child: TextField(controller: _wikipedia),
            ),
            FormRow(
              label: 'Country',
              child: TextField(controller: _country),
            ),
            if (_useCityState) ...[
              FormRow(
                label: 'City',
                child: TextField(controller: _city),
              ),
              FormRow(
                label: 'State',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: _state,
                      textCapitalization: TextCapitalization.characters,
                      inputFormatters: [LengthLimitingTextInputFormatter(32)],
                      onEditingComplete: () {
                        final normalized = _normalizedState(_state.text);
                        if (normalized != _state.text) {
                          _state.text = normalized;
                          _state.selection = TextSelection.collapsed(
                            offset: normalized.length,
                          );
                        }
                      },
                    ),
                    const HintText(
                      'Optional. Two-letter US state code (e.g. CA). '
                      'Full names from Discover are converted automatically.',
                    ),
                  ],
                ),
              ),
            ],
            FormRow(
              label: 'Genre',
              child: TextField(controller: _genre),
            ),
            FormRow(
              label: 'Noteworthy',
              child: TextField(controller: _noteworthy, maxLines: 3),
            ),
            FormRow(
              label: 'Prior years',
              child: TextField(controller: _priorYears),
            ),
            FormRow(
              label: 'Day',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < _daySelections.length; i++) ...[
                    if (i > 0) const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: PortalStringDropdown(
                            value: _daySelections[i],
                            items: _dayOptionsFor(i),
                            enabled: _canEdit && _approvedDays.isNotEmpty,
                            onChanged: _canEdit && _approvedDays.isNotEmpty
                                ? (v) => _setDaySelection(i, v)
                                : null,
                          ),
                        ),
                        if (_canEdit && _daySelections.length > 1) ...[
                          const SizedBox(width: 4),
                          IconButton(
                            tooltip: 'Remove day',
                            onPressed: () => _removeDaySelection(i),
                            icon: const Icon(Icons.remove_circle_outline),
                          ),
                        ],
                        if (_canEdit &&
                            i == _daySelections.length - 1 &&
                            _daySelections[i].trim().isNotEmpty &&
                            _daySelections
                                    .where((d) => d.trim().isNotEmpty)
                                    .length <
                                _approvedDays.length) ...[
                          const SizedBox(width: 4),
                          IconButton(
                            tooltip: 'Add another day',
                            onPressed: _addDaySelection,
                            icon: const Icon(Icons.add_circle_outline),
                          ),
                        ],
                        if (i == 0) ...[
                          const SizedBox(width: 8),
                          TextButton(
                            onPressed: _canEdit ? _editDays : null,
                            child: const Text('Edit days'),
                          ),
                        ],
                      ],
                    ),
                  ],
                  HintText(
                    _approvedDays.isEmpty
                        ? 'No Day choices yet. Use Edit days to add Day labels, '
                              'or add them under Settings (Days).'
                        : 'Optional. Choices come from the same Days list as '
                              'Schedule Entry. Use Edit days to add or change '
                              'Day labels. Use + when a band plays more than '
                              'one day (stored as Day 1;Day 2).',
                  ),
                ],
              ),
            ),
            _buildDescriptionSection(),
            const SizedBox(height: 8),
            CenteredWhenWrapped(
              spacing: 10,
              runSpacing: 10,
              children: [
                FilledButton(
                  onPressed: !_canEdit || _saving ? null : _saveBand,
                  child: Text(
                    _saving
                        ? 'Saving…'
                        : (_isEditing ? 'Save changes' : 'Save to Testing'),
                  ),
                ),
                OutlinedButton(
                  onPressed: () {
                    setState(() {
                      _editingIndex = null;
                      _resetDescriptionState();
                      _clearForm();
                    });
                    widget.onTabChanged(BandsTab.list);
                  },
                  child: const Text('Cancel'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
