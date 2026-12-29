import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:promoter_admin/src/models/attendee_schedule_prompt.dart';
import 'package:promoter_admin/src/models/festival_workspace.dart';
import 'package:promoter_admin/src/services/day_date_alignment.dart';
import 'package:promoter_admin/src/services/description_link_markup.dart';
import 'package:promoter_admin/src/services/description_map_service.dart';
import 'package:promoter_admin/src/services/emergency_local_mode_support.dart';
import 'package:promoter_admin/src/services/dropbox_api.dart';
import 'package:promoter_admin/src/services/http_fetch.dart';
import 'package:promoter_admin/src/services/lineup_service.dart';
import 'package:promoter_admin/src/services/pointer_service.dart';
import 'package:promoter_admin/src/services/schedule_qr/schedule_qr_poster_pdf.dart';
import 'package:promoter_admin/src/services/schedule_service.dart';
import 'package:promoter_admin/src/services/schedule_staging.dart';
import 'package:promoter_admin/src/services/schedule_validation.dart';
import 'package:promoter_admin/src/services/umc_schedule_import.dart';
import 'package:promoter_admin/src/theme/app_theme.dart';
import 'package:promoter_admin/src/widgets/admin_list_filter_field.dart';
import 'package:promoter_admin/src/widgets/admin_table_cells.dart';
import 'package:promoter_admin/src/widgets/app_shell.dart';
import 'package:promoter_admin/src/widgets/centered_when_wrapped.dart';
import 'package:promoter_admin/src/widgets/compact_section_list.dart';
import 'package:promoter_admin/src/widgets/description_body_field.dart';
import 'package:promoter_admin/src/widgets/dropbox_folder_picker.dart';
import 'package:promoter_admin/src/widgets/export_schedule_dialog.dart';
import 'package:promoter_admin/src/widgets/layout_breakpoints.dart';
import 'package:promoter_admin/src/widgets/portal_dropdown.dart';
import 'package:promoter_admin/src/widgets/schedule_running_order_preview.dart';
import 'package:promoter_admin/src/widgets/schedule_vocabulary_dialog.dart';
import 'package:promoter_admin/src/widgets/umc_schedule_import_dialog.dart';
import 'package:promoter_admin/src/widgets/url_image_preview.dart';

class ScheduleSection extends StatefulWidget {
  const ScheduleSection({
    super.key,
    required this.workspace,
    required this.scheduleService,
    required this.lineupService,
    required this.descriptionMapService,
    required this.dropboxApi,
    required this.tab,
    required this.onTabChanged,
    required this.dropboxConnected,
    required this.onConnectDropbox,
    required this.onWorkspaceChanged,
    this.onTestingDataChanged,
  });

  final FestivalWorkspace workspace;
  final ScheduleService scheduleService;
  final LineupService lineupService;
  final DescriptionMapService descriptionMapService;
  final DropboxApi dropboxApi;
  final ScheduleTab tab;
  final ValueChanged<ScheduleTab> onTabChanged;
  final bool dropboxConnected;
  final Future<void> Function() onConnectDropbox;
  final Future<void> Function(FestivalWorkspace) onWorkspaceChanged;
  final VoidCallback? onTestingDataChanged;

  @override
  State<ScheduleSection> createState() => _ScheduleSectionState();
}

class _ScheduleSectionState extends State<ScheduleSection> {
  List<ScheduleEvent> _events = [];
  List<String> _bandNames = [];
  String? _error;
  String? _message;
  String? _shareUrl;
  bool _loading = true;

  /// True only while validating / writing description / writing local staging.
  /// Dropbox sync runs in the background and must not block Add.
  bool _committing = false;

  /// Keys for events not yet on Dropbox (vs last synced snapshot).
  Set<String> _outstandingKeys = {};

  /// Keys that flipped from outstanding → synced on the latest sync notify.
  Set<String> _justSyncedKeys = {};

  int? _editingIndex;

  /// File index of the event shown in the bottom “last saved” confirmation.
  int? _lastSavedIndex;
  ScheduleEvent? _lastSavedEvent;

  bool get _isEditing => _editingIndex != null;
  bool get _canEdit => widget.workspace.canEditSchedule;

  AttendeeSchedulePrompt? _attendeePrompt;
  bool _attendeePromptBusy = false;
  bool _attendeePromptReadFailed = false;
  int _attendeePromptLoadEpoch = 0;
  int _attendeePromptWriteEpoch = 0;

  bool get _umcImportAvailable =>
      _canEdit &&
      widget.workspace.umcApiEnabled &&
      widget.workspace.umcScheduleApiUrl.trim().isNotEmpty;

  String? _band;
  String? _type;
  String? _venue;
  String? _day;
  String? _date;
  String _startHour = '12';
  String _startMin = '00';
  String _endHour = '13';
  String _endMin = '00';
  String _length = '60';
  bool _verifyBypass = false;
  final _notes = TextEditingController();
  final _descriptionText = TextEditingController();
  final _imageUrl = TextEditingController();
  final _filter = TextEditingController();
  String _loadedDescriptionText = '';
  String _loadedDescriptionUrl = '';
  String _loadedDescriptionLabel = '';
  bool _loadingEventDescription = false;
  bool _descriptionLoadFailed = false;
  int _descriptionLoadGeneration = 0;

  bool get _isNonBand =>
      ScheduleValidation.isNonBandEventType((_type ?? '').trim());

  bool get _ownsEventDescription =>
      ScheduleValidation.ownsStandaloneDescription((_type ?? '').trim());

  static String _nonBandHelp(String type) {
    switch (type.trim()) {
      case 'Special Event':
        return 'Special Events are official festival activities that are not '
            'band performances (Best Tattoo Contest, organizer speech, etc.). '
            'Enter the event title and optional image. Band Name is not used.';
      case 'Unofficial Event':
        return 'Unofficial Events are fan-run or unofficial happenings '
            '(pre-parties, meetups, etc.). Enter the event title and optional '
            'image. Band Name is not used.';
      default:
        return '';
    }
  }

  bool get _lengthActive {
    final t = _length.trim();
    return t.isNotEmpty && int.tryParse(t) != null;
  }

  /// File order stays as entered; this is display-only chronological order.
  List<int> get _eventsDisplayOrder {
    final indices = <int>[
      for (var i = 0; i < _events.length; i++)
        if (_eventMatchesFilter(_events[i])) i,
    ];
    indices.sort((a, b) {
      final ea = _events[a];
      final eb = _events[b];
      final byDate = _dateSortKey(ea.date).compareTo(_dateSortKey(eb.date));
      if (byDate != 0) return byDate;
      final byStart = _timeSortKey(
        ea.startTime,
      ).compareTo(_timeSortKey(eb.startTime));
      if (byStart != 0) return byStart;
      return a.compareTo(b);
    });
    return indices;
  }

  bool _eventMatchesFilter(ScheduleEvent event) {
    return adminListQueryMatches(_filter.text, [
      event.band,
      event.location,
      event.date,
      event.day,
      event.startTime,
      event.endTime,
      event.type,
    ]);
  }

  static int _dateSortKey(String raw) {
    final parts = raw.trim().split(RegExp(r'[/-]'));
    if (parts.length < 3) return 0;
    final a = int.tryParse(parts[0]) ?? 0;
    final b = int.tryParse(parts[1]) ?? 0;
    final c = int.tryParse(parts[2]) ?? 0;
    // Prefer M/D/Y (US festival CSVs); if first part looks like a year, use Y/M/D.
    if (a >= 1000) return a * 10000 + b * 100 + c;
    return c * 10000 + a * 100 + b;
  }

  static int _timeSortKey(String raw) {
    final parts = raw.trim().split(':');
    final h = parts.isNotEmpty ? (int.tryParse(parts[0].trim()) ?? 0) : 0;
    final m = parts.length > 1 ? (int.tryParse(parts[1].trim()) ?? 0) : 0;
    return h * 60 + m;
  }

  @override
  void initState() {
    super.initState();
    widget.scheduleService.addSyncListener(_onSyncStatus);
    _load();
    unawaited(_loadAttendeePrompt());
  }

  @override
  void didUpdateWidget(ScheduleSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.workspace.testingPointerUrl !=
            widget.workspace.testingPointerUrl ||
        oldWidget.workspace.emergencyLocalMode !=
            widget.workspace.emergencyLocalMode) {
      unawaited(_loadAttendeePrompt());
    }
    if (oldWidget.workspace != widget.workspace) {
      _day = DropdownOptions.pick(_day, _days);
      _applyDateFromDayAndStart();
    }
  }

  @override
  void dispose() {
    widget.scheduleService.removeSyncListener(_onSyncStatus);
    _notes.dispose();
    _descriptionText.dispose();
    _imageUrl.dispose();
    _filter.dispose();
    super.dispose();
  }

  void _onSyncStatus() {
    if (!mounted) return;
    unawaited(_refreshOutstanding());
  }

  Future<void> _refreshOutstanding() async {
    try {
      final next = await widget.scheduleService.outstandingEventKeys(
        widget.workspace,
      );
      if (!mounted) return;
      final previous = _outstandingKeys;
      final justSynced = previous.difference(next);
      setState(() {
        _outstandingKeys = next;
        if (justSynced.isNotEmpty &&
            widget.scheduleService.syncStatus.state ==
                ScheduleSyncState.synced) {
          _justSyncedKeys = justSynced;
        } else if (next.isEmpty &&
            widget.scheduleService.syncStatus.state ==
                ScheduleSyncState.synced) {
          // Keep brief "Synced" flash for rows that cleared.
          if (justSynced.isNotEmpty) {
            _justSyncedKeys = justSynced;
          }
        }
        if (next.isNotEmpty) {
          // Still outstanding — don't keep stale just-synced for those keys.
          _justSyncedKeys = _justSyncedKeys.difference(next);
        }
      });
    } catch (_) {
      if (mounted) setState(() {});
    }
  }

  bool _isOutstanding(ScheduleEvent event) =>
      _outstandingKeys.contains(ScheduleService.eventKey(event));

  bool _wasJustSynced(ScheduleEvent event) =>
      _justSyncedKeys.contains(ScheduleService.eventKey(event));

  List<String> get _venues =>
      DropdownOptions.withEmpty(widget.workspace.venues);

  List<String> get _days => DropdownOptions.withEmpty(widget.workspace.days);

  List<String> get _types => DropdownOptions.withEmpty(
    ScheduleValidation.withDefaultEventTypes(widget.workspace.eventTypes),
  );

  List<String> get _bandOptions => DropdownOptions.withEmpty(_bandNames);

  List<String> get _hourOptions =>
      DropdownOptions.withEmpty(ScheduleService.hours);

  List<String> get _minOptions =>
      DropdownOptions.withEmpty(ScheduleService.mins);

  List<String> get _lengthOptions => DropdownOptions.withEmpty(
    ScheduleService.lengths.where((l) => l.trim().isNotEmpty),
  );

  Future<void> _load({bool forceRefresh = false}) async {
    if (forceRefresh) {
      setState(() {
        _loading = true;
        _error = null;
      });
      try {
        final sync = widget.scheduleService.syncStatus;
        final hasLocalPending =
            sync.state == ScheduleSyncState.pending ||
            sync.state == ScheduleSyncState.syncing ||
            sync.pendingCount > 0;

        final List<ScheduleEvent> events;
        if (!hasLocalPending) {
          events = await widget.scheduleService.reloadFromPublished(
            widget.workspace,
            forceRefresh: true,
          );
        } else {
          events = await widget.scheduleService.load(widget.workspace);
        }

        List<String> bands = [];
        try {
          final lineup = await widget.lineupService.load(
            widget.workspace,
            forceRefresh: true,
          );
          bands = lineup.map((b) => b.name).where((n) => n.isNotEmpty).toList();
        } catch (_) {}

        await _applyLoadedSchedule(
          events: events,
          bands: bands,
          forceRefreshPendingMessage: hasLocalPending,
        );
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
      final soft = await widget.scheduleService.loadSoft(widget.workspace);
      var bands = <String>[];
      var refreshLineup = false;
      try {
        final lineupSoft = await widget.lineupService.loadSoft(
          widget.workspace,
        );
        refreshLineup = lineupSoft.shouldRefreshInBackground;
        bands = lineupSoft.bands
            .map((b) => b.name)
            .where((n) => n.isNotEmpty)
            .toList();
      } catch (_) {}

      await _applyLoadedSchedule(events: soft.events, bands: bands);
      if (soft.shouldRefreshInBackground || refreshLineup) {
        unawaited(
          _refreshScheduleInBackground(
            refreshSchedule: soft.shouldRefreshInBackground,
            refreshLineup: refreshLineup,
            events: soft.events,
            bands: bands,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _applyLoadedSchedule({
    required List<ScheduleEvent> events,
    required List<String> bands,
    bool forceRefreshPendingMessage = false,
  }) async {
    // Seed vocabulary from the schedule only when Settings lists are empty.
    var ws = widget.workspace;
    final needVenues = DayDateAlignment.meaningful(ws.venues).isEmpty;
    final needDates = DayDateAlignment.meaningful(ws.dates).isEmpty;
    final needDays = DayDateAlignment.meaningful(ws.days).isEmpty;
    final needTypes = DayDateAlignment.meaningful(ws.eventTypes).isEmpty;
    if (needVenues || needDates || needDays || needTypes) {
      final hints = ScheduleService.hintsFromEvents(events);
      ws = PointerService.mergeScheduleVocabulary(
        workspace: ws,
        venues: hints.venues,
        dates: hints.dates,
        days: hints.days,
        eventTypes: hints.eventTypes,
      );
      await widget.onWorkspaceChanged(ws);
    }

    if (!mounted) return;
    setState(() {
      _events = events;
      _bandNames = bands;
      _band = DropdownOptions.empty;
      _type = DropdownOptions.empty;
      _venue = DropdownOptions.empty;
      _day = DropdownOptions.empty;
      _date = DropdownOptions.empty;
      _startHour = DropdownOptions.pick('12', _hourOptions);
      _startMin = DropdownOptions.pick('00', _minOptions);
      _length = DropdownOptions.pick('60', _lengthOptions);
      _applyLengthToEnd();
      _loading = false;
      if (forceRefreshPendingMessage) {
        _message =
            'Refreshed lineup; schedule kept local because unsynced edits '
            'are still pending. Sync or discard those first to reload from Dropbox.';
      }
    });
    await _refreshOutstanding();
  }

  Future<void> _refreshScheduleInBackground({
    required bool refreshSchedule,
    required bool refreshLineup,
    required List<ScheduleEvent> events,
    required List<String> bands,
  }) async {
    var nextEvents = events;
    var nextBands = bands;
    try {
      if (refreshSchedule) {
        final refreshed = await widget.scheduleService.refreshInBackground(
          widget.workspace,
        );
        if (refreshed != null) nextEvents = refreshed;
      }
      if (refreshLineup) {
        final refreshed = await widget.lineupService.refreshInBackground(
          widget.workspace,
        );
        if (refreshed != null) {
          nextBands = refreshed
              .map((b) => b.name)
              .where((n) => n.isNotEmpty)
              .toList();
        }
      }
      if (!mounted) return;

      var ws = widget.workspace;
      final needVenues = DayDateAlignment.meaningful(ws.venues).isEmpty;
      final needDates = DayDateAlignment.meaningful(ws.dates).isEmpty;
      final needDays = DayDateAlignment.meaningful(ws.days).isEmpty;
      final needTypes = DayDateAlignment.meaningful(ws.eventTypes).isEmpty;
      if (needVenues || needDates || needDays || needTypes) {
        final hints = ScheduleService.hintsFromEvents(nextEvents);
        ws = PointerService.mergeScheduleVocabulary(
          workspace: ws,
          venues: hints.venues,
          dates: hints.dates,
          days: hints.days,
          eventTypes: hints.eventTypes,
        );
        await widget.onWorkspaceChanged(ws);
      }

      if (!mounted) return;
      setState(() {
        _events = nextEvents;
        _bandNames = nextBands;
      });
      await _refreshOutstanding();
    } catch (_) {
      // Keep showing stale/empty; user can tap Refresh.
    }
  }

  /// Convenience only: when length is a number, fill end from start + length.
  /// Manual end edits are fine; length is not the source of truth on save.
  void _applyLengthToEnd() {
    if (!_lengthActive) return;
    final sh = int.tryParse(_startHour.trim()) ?? 0;
    final sm = int.tryParse(_startMin.trim()) ?? 0;
    final len = int.tryParse(_length.trim()) ?? 0;
    final total = sh * 60 + sm + len;
    final eh = ((total ~/ 60) % 24).toString().padLeft(2, '0');
    final em = (total % 60).toString().padLeft(2, '0');
    _endHour = DropdownOptions.pick(eh, _hourOptions);
    // Prefer an exact min option; if missing (odd length), keep computed text
    // by picking closest existing or falling back to empty-first list.
    if (_minOptions.contains(em)) {
      _endMin = em;
    } else {
      _endMin = DropdownOptions.pick(em, _minOptions);
    }
  }

  /// Fill Date from ordered Days/Dates + rollover. Date is display-only.
  void _applyDateFromDayAndStart() {
    final resolved = DayDateAlignment.resolveDate(
      days: widget.workspace.days,
      dates: widget.workspace.dates,
      day: _day ?? '',
      startHour: _startHour,
      startMin: _startMin,
      rolloverTime: widget.workspace.dateRolloverTime,
    );
    _date = (resolved == null || resolved.trim().isEmpty)
        ? DropdownOptions.empty
        : resolved;
  }

  Future<void> _editLocations() async {
    final venues = await showScheduleLocationsDialog(
      context: context,
      venues: widget.workspace.venues,
    );
    if (venues == null || !mounted) return;
    await widget.onWorkspaceChanged(widget.workspace.copyWith(venues: venues));
    if (!mounted) return;
    setState(() {
      _venue = DropdownOptions.pick(_venue, DropdownOptions.withEmpty(venues));
      _message = 'Locations saved to preferences.';
      _error = null;
    });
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
      _day = DropdownOptions.pick(_day, DropdownOptions.withEmpty(edited.days));
      _applyDateFromDayAndStart();
      _message = 'Days saved to preferences.';
      _error = null;
    });
  }

  void _onDayChanged(String? v) {
    setState(() {
      _day = v;
      _applyDateFromDayAndStart();
    });
  }

  void _onStartHourChanged(String? v) {
    setState(() {
      _startHour = v ?? DropdownOptions.empty;
      // Mirror web: if hour is set and min is blank, default min to 00.
      if (_startHour.trim().isNotEmpty && _startMin.trim().isEmpty) {
        _startMin = DropdownOptions.pick('00', _minOptions);
      }
      _applyLengthToEnd();
      _applyDateFromDayAndStart();
    });
  }

  void _onStartMinChanged(String? v) {
    setState(() {
      _startMin = v ?? DropdownOptions.empty;
      _applyLengthToEnd();
      _applyDateFromDayAndStart();
    });
  }

  void _onLengthChanged(String? v) {
    setState(() {
      _length = v ?? DropdownOptions.empty;
      _applyLengthToEnd();
    });
  }

  /// After a successful add/update: stay on entry, clear band/notes/description,
  /// keep type/venue/day/date/times for the next event on the same stage.
  void _prepareNextEntry({
    required ScheduleEvent saved,
    required int savedIndex,
    required bool wasUpdate,
    String extraMessage = '',
  }) {
    _committing = false;
    _editingIndex = null;
    _lastSavedIndex = savedIndex;
    _lastSavedEvent = saved;
    var msg = wasUpdate
        ? 'Updated ${saved.band} at ${saved.startTime}.'
        : 'Added ${saved.band} at ${saved.startTime}.';
    if (extraMessage.isNotEmpty) msg = '$msg $extraMessage';
    _message = msg;
    _error = null;
    _band = DropdownOptions.empty;
    _notes.clear();
    _resetEventDescription();
    _imageUrl.clear();
    // Keep _type, _venue, _day, _date, start/end/length as-is.
  }

  int _indexOfMergeEvent(List<ScheduleEvent> events, ScheduleEvent target) {
    final key = ScheduleStagingCoordinator.mergeEventKeyFromRow(target.asRow());
    final index = events.indexWhere(
      (e) => ScheduleStagingCoordinator.mergeEventKeyFromRow(e.asRow()) == key,
    );
    if (index >= 0) return index;
    return events.isEmpty ? 0 : events.length - 1;
  }

  Future<void> _saveEvent() async {
    if (!_canEdit) return;
    if (!widget.dropboxConnected) {
      await widget.onConnectDropbox();
      return;
    }
    final type = (_type ?? '').trim();
    final nonBand = ScheduleValidation.isNonBandEventType(type);

    late final String band;
    late final String notes;
    late final String imageUrl;
    var descriptionUrl = '';

    if (nonBand) {
      // Event title is entered in the Notes/Event title field → Band column.
      band = _notes.text.trim();
      notes = '';
      final rawImage = _imageUrl.text.trim();
      imageUrl = rawImage.isEmpty ? '' : normalizeDropboxUrl(rawImage);
    } else {
      band = (_band ?? '').trim();
      notes = _notes.text.trim();
      imageUrl = '';
    }

    if (band.isEmpty) {
      setState(
        () => _error = nonBand
            ? 'Event title is required.'
            : 'Band name is required.',
      );
      return;
    }
    if (_startHour.trim().isEmpty || _startMin.trim().isEmpty) {
      setState(() => _error = 'Start time is required.');
      return;
    }
    final start = '$_startHour:$_startMin';
    _applyDateFromDayAndStart();
    // End time is the real data point (length is only a convenience filler).
    final endHour = _endHour.trim();
    final endMin = _endMin.trim();
    final end = (endHour.isEmpty || endMin.isEmpty) ? '' : '$endHour:$endMin';

    final descriptionBody = _descriptionText.text;
    final descriptionChanged = !descriptionTextUnchanged(
      _loadedDescriptionText,
      descriptionBody,
    );
    final ownsDescription = ScheduleValidation.ownsStandaloneDescription(type);

    setState(() {
      _committing = true;
      _error = null;
      _message = null;
    });

    try {
      if (ownsDescription && _loadingEventDescription) {
        throw StateError('Description is still loading.');
      }
      if (ownsDescription && _descriptionLoadFailed && descriptionChanged) {
        throw StateError(
          'The description could not be loaded, so it was not saved.',
        );
      }
      if (nonBand && !ownsDescription && descriptionBody.trim().isNotEmpty) {
        final canEditMap = widget.workspace.canEditDescriptions;
        if (canEditMap) {
          if (widget.workspace.descriptionMapUrl.trim().isEmpty) {
            throw StateError(
              'Description map URL is not configured — '
              'Load festival data in Settings, or clear the description text.',
            );
          }
          descriptionUrl = await widget.descriptionMapService
              .writeDescriptionAndUpsertMap(
                workspace: widget.workspace,
                labelName: band,
                text: descriptionBody.trim(),
              );
        } else {
          descriptionUrl = await widget.descriptionMapService
              .writeDescriptionFileForUser(
                labelName: band,
                text: descriptionBody.trim(),
                promptForFolder: () => showDropboxFolderPicker(
                  context: context,
                  dropboxApi: widget.dropboxApi,
                  title: 'Where should descriptions be saved?',
                ),
              );
        }
      }

      final event = ScheduleEvent(
        band: band,
        location: (_venue ?? '').trim(),
        date: (_date ?? '').trim().isEmpty
            ? ''
            : DayDateAlignment.normalizeDate((_date ?? '').trim()),
        day: (_day ?? '').trim(),
        startTime: start,
        endTime: end,
        type: type,
        descriptionUrl: descriptionUrl.trim(),
        notes: notes,
        imageUrl: imageUrl,
      );

      final editIdx = _editingIndex;
      final existing = <ScheduleEvent>[
        for (var i = 0; i < _events.length; i++)
          if (editIdx == null || i != editIdx) _events[i],
      ];
      final validationErrors = ScheduleValidation.validateEvent(
        event: event,
        existing: existing,
        verifyBypass: _verifyBypass,
      );
      if (validationErrors.isNotEmpty) {
        setState(() {
          _committing = false;
          _error = validationErrors.join('\n');
          _message = null;
        });
        return;
      }

      final updated = List<ScheduleEvent>.from(_events);
      final wasUpdate =
          editIdx != null && editIdx >= 0 && editIdx < updated.length;

      var savedDescriptionUrl = wasUpdate
          ? updated[editIdx].descriptionUrl
          : event.descriptionUrl;
      var descriptionNote = '';
      if (ownsDescription &&
          descriptionChanged &&
          descriptionBody.trim().isNotEmpty) {
        final sameLabel =
            _loadedDescriptionLabel.toLowerCase() == band.toLowerCase();
        if (sameLabel &&
            _loadedDescriptionUrl.isNotEmpty &&
            widget.workspace.canEditDescriptions) {
          final wrote = await widget.descriptionMapService
              .updateDescriptionTextInPlace(
                workspace: widget.workspace,
                labelName: band,
                shareUrl: _loadedDescriptionUrl,
                text: descriptionBody,
              );
          if (wrote) {
            if (savedDescriptionUrl.trim().isEmpty) {
              savedDescriptionUrl = _loadedDescriptionUrl;
            }
            descriptionNote = 'Description updated.';
          }
        } else if (widget.workspace.canEditDescriptions) {
          if (widget.workspace.descriptionMapUrl.trim().isEmpty) {
            throw StateError(
              'Description map URL is not configured — '
              'Load festival data in Settings, or clear the description text.',
            );
          }
          savedDescriptionUrl = await widget.descriptionMapService
              .writeDescriptionAndUpsertMap(
                workspace: widget.workspace,
                labelName: band,
                text: descriptionBody,
              );
          descriptionNote = 'Description saved and added to the map.';
        } else {
          savedDescriptionUrl = await widget.descriptionMapService
              .writeDescriptionFileForUser(
                labelName: band,
                text: descriptionBody,
                promptForFolder: () => showDropboxFolderPicker(
                  context: context,
                  dropboxApi: widget.dropboxApi,
                  title: 'Where should descriptions be saved?',
                ),
              );
          descriptionNote =
              'Description file saved — copy the link below for the description admin.';
        }
      }

      // Unofficial events still keep a blank edit from wiping a stored URL.
      // Owned descriptions keep the row URL whenever the text is unchanged.
      ScheduleEvent toSave = event;
      if (wasUpdate &&
          ((nonBand &&
                  !ownsDescription &&
                  descriptionBody.trim().isEmpty &&
                  updated[editIdx].descriptionUrl.trim().isNotEmpty) ||
              ownsDescription)) {
        toSave = ScheduleEvent(
          band: event.band,
          location: event.location,
          date: event.date,
          day: event.day,
          startTime: event.startTime,
          endTime: event.endTime,
          type: event.type,
          descriptionUrl: savedDescriptionUrl.trim(),
          notes: event.notes,
          imageUrl: event.imageUrl,
        );
      } else if (ownsDescription && savedDescriptionUrl.trim().isNotEmpty) {
        toSave = ScheduleEvent(
          band: event.band,
          location: event.location,
          date: event.date,
          day: event.day,
          startTime: event.startTime,
          endTime: event.endTime,
          type: event.type,
          descriptionUrl: savedDescriptionUrl,
          notes: event.notes,
          imageUrl: event.imageUrl,
        );
      }

      if (wasUpdate) {
        updated[editIdx] = toSave;
      } else {
        updated.add(toSave);
      }
      final saved = await widget.scheduleService.save(
        widget.workspace,
        updated,
      );
      final savedIndex = _indexOfMergeEvent(saved, toSave);
      if (ownsDescription) {
        descriptionUrl = savedDescriptionUrl;
      }
      final wroteDescription = ownsDescription
          ? descriptionNote.isNotEmpty
          : descriptionBody.trim().isNotEmpty;
      final handoffLink =
          wroteDescription &&
              !widget.workspace.canEditDescriptions &&
              descriptionUrl.trim().isNotEmpty
          ? descriptionUrl.trim()
          : null;
      setState(() {
        _events = saved;
        _shareUrl = handoffLink != null ? displayShareUrl(handoffLink) : null;
        _prepareNextEntry(
          saved: toSave,
          savedIndex: savedIndex,
          wasUpdate: wasUpdate,
          extraMessage: ownsDescription
              ? descriptionNote
              : (descriptionBody.trim().isEmpty
                    ? ''
                    : (widget.workspace.canEditDescriptions
                          ? 'Description saved and added to the map.'
                          : 'Description file saved — copy the link below for the description admin.')),
        );
      });
      await _refreshOutstanding();
      widget.onTestingDataChanged?.call();
    } catch (e) {
      setState(() {
        _committing = false;
        _error = e.toString();
      });
    }
  }

  void _cancelEdit() {
    setState(() {
      _editingIndex = null;
      _band = DropdownOptions.empty;
      _notes.clear();
      _resetEventDescription();
      _imageUrl.clear();
      _error = null;
      _message = null;
      // Keep type/venue/day/date/times so the next entry stays sticky.
    });
  }

  void _startEdit(int index) {
    if (!_canEdit) return;
    final e = _events[index];
    final startParts = e.startTime.split(':');
    final hour = startParts.isNotEmpty ? startParts[0].padLeft(2, '0') : '';
    final min = startParts.length > 1 ? startParts[1].padLeft(2, '0') : '';
    final endParts = e.endTime.split(':');
    final endHour = endParts.isNotEmpty ? endParts[0].padLeft(2, '0') : '';
    final endMin = endParts.length > 1 ? endParts[1].padLeft(2, '0') : '';
    final nonBand = ScheduleValidation.isNonBandEventType(e.type);

    // Ensure band appears in dropdown even if not in lineup.
    final bands = List<String>.from(_bandNames);
    if (!nonBand && e.band.isNotEmpty && !bands.contains(e.band)) {
      bands.add(e.band);
      bands.sort();
    }

    setState(() {
      _editingIndex = index;
      _bandNames = bands;
      _type = DropdownOptions.pick(e.type, _types);
      _venue = DropdownOptions.pick(e.location, _venues);
      _day = DropdownOptions.pick(e.day, _days);
      _startHour = DropdownOptions.pick(hour, _hourOptions);
      _startMin = DropdownOptions.pick(min, _minOptions);
      _endHour = DropdownOptions.pick(endHour, _hourOptions);
      _endMin = DropdownOptions.pick(endMin, _minOptions);
      _applyDateFromDayAndStart();
      // Like the web modify form: leave length blank so stored end time wins.
      _length = DropdownOptions.empty;
      if (nonBand) {
        _band = DropdownOptions.empty;
        _notes.text = e.band.trim();
        final imageRaw = e.imageUrl.trim();
        _imageUrl.text = imageRaw.isEmpty || imageRaw == ' '
            ? ''
            : displayShareUrl(imageRaw);
        _resetEventDescription();
      } else {
        _band = DropdownOptions.pick(e.band, DropdownOptions.withEmpty(bands));
        _notes.text = e.notes.trim();
        _imageUrl.clear();
        _resetEventDescription();
      }
      _error = null;
    });
    if (ScheduleValidation.ownsStandaloneDescription(e.type)) {
      unawaited(_loadEventDescription(e.band));
    }
    widget.onTabChanged(ScheduleTab.entry);
  }

  void _resetEventDescription() {
    _descriptionLoadGeneration++;
    _descriptionText.clear();
    _loadedDescriptionText = '';
    _loadedDescriptionUrl = '';
    _loadedDescriptionLabel = '';
    _loadingEventDescription = false;
    _descriptionLoadFailed = false;
  }

  Future<void> _loadEventDescription(String label) async {
    final generation = ++_descriptionLoadGeneration;
    final name = label.trim();
    _loadedDescriptionText = '';
    _loadedDescriptionUrl = '';
    _loadedDescriptionLabel = name;
    if (name.isEmpty) {
      if (mounted) {
        setState(() {
          _descriptionText.clear();
          _loadingEventDescription = false;
          _descriptionLoadFailed = false;
        });
      }
      return;
    }
    if (mounted) {
      setState(() {
        _loadingEventDescription = true;
        _descriptionLoadFailed = false;
      });
    }
    try {
      final entries = await widget.descriptionMapService.load(widget.workspace);
      if (!mounted || generation != _descriptionLoadGeneration) return;
      DescriptionMapEntry? match;
      for (final entry in entries) {
        if (entry.band.toLowerCase() != name.toLowerCase()) continue;
        if (entry.url.trim().isEmpty) continue;
        match = entry;
        break;
      }
      if (match == null) {
        setState(() {
          _descriptionText.clear();
          _loadedDescriptionText = '';
          _loadedDescriptionUrl = '';
          _loadingEventDescription = false;
          _descriptionLoadFailed = false;
        });
        return;
      }
      final text = await widget.descriptionMapService.loadDescriptionText(
        match.url,
        mapDate: match.date,
      );
      if (!mounted || generation != _descriptionLoadGeneration) return;
      final editing = descriptionTextForEditing(text);
      setState(() {
        _descriptionText.text = editing;
        _loadedDescriptionText = editing;
        _loadedDescriptionUrl = match!.url.trim();
        _loadedDescriptionLabel = name;
        _loadingEventDescription = false;
        _descriptionLoadFailed = false;
      });
    } catch (e) {
      if (!mounted || generation != _descriptionLoadGeneration) return;
      setState(() {
        _loadingEventDescription = false;
        _descriptionLoadFailed = true;
        _error = 'Could not load the description: $e';
      });
    }
  }

  Future<void> _deleteEvent(int index) async {
    if (!_canEdit) return;
    final e = _events[index];
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.panel,
        title: const Text('Remove event'),
        content: Text('Remove ${e.band} (${e.startTime}) from the schedule?'),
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
      _committing = true;
      _error = null;
    });
    try {
      final editingEvent =
          (_editingIndex != null &&
              _editingIndex! >= 0 &&
              _editingIndex! < _events.length)
          ? _events[_editingIndex!]
          : null;
      final updated = List<ScheduleEvent>.from(_events)..removeAt(index);
      final saved = await widget.scheduleService.save(
        widget.workspace,
        updated,
      );
      setState(() {
        _events = saved;
        _committing = false;
        _message = 'Removed “${e.band}” from Testing schedule.';
        if (_lastSavedEvent != null) {
          final last = _lastSavedEvent!;
          final lastKey = ScheduleStagingCoordinator.mergeEventKeyFromRow(
            last.asRow(),
          );
          final lastIdx = saved.indexWhere(
            (event) =>
                ScheduleStagingCoordinator.mergeEventKeyFromRow(
                  event.asRow(),
                ) ==
                lastKey,
          );
          if (lastIdx >= 0) {
            _lastSavedIndex = lastIdx;
          } else {
            _lastSavedIndex = null;
            _lastSavedEvent = null;
          }
        }
        if (_editingIndex == index) {
          _editingIndex = null;
          _band = DropdownOptions.empty;
          _notes.clear();
        } else if (editingEvent != null) {
          _editingIndex = _indexOfMergeEvent(saved, editingEvent);
        }
      });
      await _refreshOutstanding();
      widget.onTestingDataChanged?.call();
    } catch (err) {
      setState(() {
        _committing = false;
        _error = err.toString();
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
    if (widget.tab == ScheduleTab.view) {
      return _buildView();
    }
    if (widget.tab == ScheduleTab.stats) {
      return _buildStats();
    }
    if (widget.tab == ScheduleTab.preview) {
      return _buildPreview();
    }
    return _buildEntry();
  }

  Future<void> _openExportDialog() async {
    var qrCodeSupported = false;
    var guideUrl = '';
    try {
      final pointerUrl = widget.workspace.testingPointerUrl.trim();
      if (pointerUrl.isNotEmpty) {
        final pointer = await widget.lineupService.pointerService.fetchPointer(
          pointerUrl,
        );
        qrCodeSupported = pointer.qrCodeSupport;
        guideUrl = pointer.scheduleQRGuideURL;
      }
    } catch (_) {}

    if (qrCodeSupported && guideUrl.trim().isEmpty) {
      guideUrl = scheduleQrDefaultGuideUrl;
    }

    var bandNamesForQr = <String>[];
    try {
      var ws = widget.workspace;
      var url = ws.bandListUrl.trim();
      if (url.isEmpty) {
        ws = await widget.lineupService.pointerService.applyTestingPointer(ws);
        url = ws.bandListUrl.trim();
      }
      if (url.isNotEmpty) {
        bandNamesForQr = await widget.lineupService.pointerService
            .fetchLineupNamesForQr(url);
      }
    } catch (_) {}

    if (!mounted) return;
    await showScheduleExportDialog(
      context,
      workspace: widget.workspace,
      events: _events,
      qrCodeSupported: qrCodeSupported,
      bandNamesForQr: bandNamesForQr,
      scheduleQrGuideUrl: guideUrl,
    );
  }

  Future<void> _importFromUmc() async {
    if (!_umcImportAvailable || _committing) return;
    if (!widget.dropboxConnected && !widget.workspace.usesEmergencyLocalMode) {
      await widget.onConnectDropbox();
      return;
    }
    final url = widget.workspace.umcScheduleApiUrl.trim();
    setState(() {
      _committing = true;
      _error = null;
      _message = null;
    });
    late final UmcImportPlan plan;
    try {
      final body = await fetchUmcScheduleJson(url);
      plan = planUmcScheduleImport(jsonText: body, local: _events);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _committing = false;
        _error = 'UMC import failed: $e';
      });
      return;
    }
    if (!mounted) return;
    setState(() => _committing = false);
    final apply = await showUmcScheduleImportDialog(
      context: context,
      plan: plan,
    );
    if (!apply || !mounted) return;

    setState(() {
      _committing = true;
      _error = null;
    });
    try {
      final next = applyUmcImportPlan(_events, plan);
      final saved = await widget.scheduleService.save(widget.workspace, next);
      if (!mounted) return;
      setState(() {
        _events = saved;
        _committing = false;
        _editingIndex = null;
        _message =
            'UMC import added ${plan.adds.length} and removed ${plan.deletes.length}.';
      });
      await _refreshOutstanding();
      widget.onTestingDataChanged?.call();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _committing = false;
        _error = 'UMC import failed: $e';
      });
    }
  }

  Widget _syncStatusBar() {
    final sync = widget.scheduleService.syncStatus;
    if (!sync.shouldShowBanner) {
      return const SizedBox.shrink();
    }
    final isError = sync.state == ScheduleSyncState.error;
    final compact = isCompactLayout(context);
    final showAction = isError || sync.state == ScheduleSyncState.pending;
    final banner = StatusBanner(text: sync.label, isError: isError);
    final action = showAction
        ? OutlinedButton(
            onPressed: _committing
                ? null
                : () async {
                    try {
                      await widget.scheduleService.flushSync(widget.workspace);
                      widget.onTestingDataChanged?.call();
                    } catch (e) {
                      if (!mounted) return;
                      setState(() {});
                    }
                  },
            child: Text(isError ? 'Retry sync' : 'Sync now'),
          )
        : null;

    return Padding(
      padding: EdgeInsets.only(bottom: compact ? 8 : 10),
      child: compact
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                banner,
                if (action != null) ...[
                  const SizedBox(height: 8),
                  Align(alignment: Alignment.centerLeft, child: action),
                ],
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: banner),
                if (action != null) ...[const SizedBox(width: 8), action],
              ],
            ),
    );
  }

  Widget _syncChipFor(ScheduleEvent event) {
    final outstanding = _isOutstanding(event);
    final justSynced = _wasJustSynced(event);
    final showSyncedColumn =
        _outstandingKeys.isNotEmpty || _justSyncedKeys.isNotEmpty;

    if (!showSyncedColumn) {
      return const Text(
        'Synced',
        style: TextStyle(color: AppColors.muted, fontSize: 12),
      );
    }

    if (outstanding) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: const Color(0xFF3D2E14),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: const Color(0xFFE6A23C)),
        ),
        child: const Text(
          'Pending',
          style: TextStyle(
            color: Color(0xFFFFD280),
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
    }

    return Text(
      justSynced ? 'Synced just now' : 'Synced',
      style: TextStyle(
        color: justSynced ? AppColors.successText : AppColors.muted,
        fontSize: 12,
        fontWeight: justSynced ? FontWeight.w600 : FontWeight.normal,
      ),
    );
  }

  bool get _attendeePromptEnabled =>
      _attendeePrompt != null &&
      widget.workspace.canEditPointers &&
      !_attendeePromptBusy &&
      widget.dropboxConnected &&
      !widget.workspace.usesEmergencyLocalMode &&
      widget.workspace.testingPointerUrl.trim().isNotEmpty;

  String get _attendeePromptHint {
    if (widget.workspace.usesEmergencyLocalMode) {
      return 'Unavailable in local file mode.';
    }
    if (widget.workspace.testingPointerUrl.trim().isEmpty) {
      return 'Set a Testing link in Settings to change the attendee prompt.';
    }
    if (_attendeePrompt == null && !_attendeePromptReadFailed) {
      return 'Reading the Testing pointer…';
    }
    if (_attendeePromptReadFailed) {
      return 'Could not read the Testing pointer.';
    }
    if (!widget.dropboxConnected) {
      return 'Connect Dropbox in Settings to change the attendee prompt.';
    }
    if (!widget.workspace.canEditPointers) {
      return 'No write access to the Testing pointer.';
    }
    return AttendeeSchedulePrompt.hint;
  }

  Future<void> _loadAttendeePrompt() async {
    final loadEpoch = ++_attendeePromptLoadEpoch;
    final writeEpoch = _attendeePromptWriteEpoch;
    final url = widget.workspace.testingPointerUrl.trim();
    if (url.isEmpty || widget.workspace.usesEmergencyLocalMode) {
      if (!mounted || loadEpoch != _attendeePromptLoadEpoch) return;
      if (writeEpoch != _attendeePromptWriteEpoch) return;
      setState(() {
        _attendeePromptReadFailed = false;
        if (url.isEmpty) _attendeePrompt = null;
      });
      return;
    }

    try {
      final pointer = await widget.lineupService.pointerService.fetchPointer(
        url,
      );
      if (!mounted || loadEpoch != _attendeePromptLoadEpoch) return;
      if (writeEpoch != _attendeePromptWriteEpoch) return;
      setState(() {
        _attendeePrompt = AttendeeSchedulePrompt.fromPointer(pointer);
        _attendeePromptReadFailed = false;
      });
    } catch (_) {
      if (!mounted || loadEpoch != _attendeePromptLoadEpoch) return;
      if (writeEpoch != _attendeePromptWriteEpoch) return;
      setState(() => _attendeePromptReadFailed = true);
    }
  }

  Future<void> _setAttendeePrompt(AttendeeSchedulePrompt next) async {
    if (_attendeePromptBusy || next == _attendeePrompt) return;
    if (!widget.workspace.canEditPointers ||
        !widget.dropboxConnected ||
        widget.workspace.usesEmergencyLocalMode) {
      return;
    }
    final url = normalizeDropboxUrl(widget.workspace.testingPointerUrl.trim());
    if (url.isEmpty) return;

    final previous = _attendeePrompt;
    final writeEpoch = ++_attendeePromptWriteEpoch;
    setState(() {
      _attendeePrompt = next;
      _attendeePromptBusy = true;
      _error = null;
    });
    try {
      final text = await fetchUrlText(url, forceRefresh: true);
      final rewritten = next.applyToPointerText(text);
      if (rewritten != text) {
        await widget.dropboxApi.uploadTextInPlace(url, rewritten);
      }
      if (!mounted || writeEpoch != _attendeePromptWriteEpoch) return;
      setState(() {
        _message =
            'Saved on the Testing pointer. Publish to Production when attendees should see it.';
      });
      widget.onTestingDataChanged?.call();
    } catch (e) {
      if (!mounted || writeEpoch != _attendeePromptWriteEpoch) return;
      setState(() {
        _attendeePrompt = previous;
        _error = 'Could not update the attendee schedule prompt: $e';
      });
    } finally {
      if (mounted && writeEpoch == _attendeePromptWriteEpoch) {
        setState(() => _attendeePromptBusy = false);
      }
    }
  }

  Widget _attendeePromptButton() {
    final enabled = _attendeePromptEnabled;
    final label = _attendeePrompt?.label ?? 'Attendee prompt';
    return Tooltip(
      message: _attendeePromptHint,
      child: AbsorbPointer(
        absorbing: !enabled,
        child: MenuAnchor(
          alignmentOffset: const Offset(0, 4),
          menuChildren: [
            for (final option in AttendeeSchedulePrompt.values)
              MenuItemButton(
                onPressed: () => unawaited(_setAttendeePrompt(option)),
                leadingIcon: option == _attendeePrompt
                    ? const Icon(Icons.check, size: 18)
                    : const SizedBox(width: 18),
                child: Text(option.label),
              ),
          ],
          builder: (context, controller, child) {
            return OutlinedButton.icon(
              onPressed: !enabled
                  ? null
                  : () {
                      if (controller.isOpen) {
                        controller.close();
                      } else {
                        controller.open();
                      }
                    },
              icon: const Icon(Icons.campaign_outlined, size: 18),
              label: Text(label),
            );
          },
        ),
      ),
    );
  }

  Widget _buildView() {
    final order = _eventsDisplayOrder;
    final filtering = _filter.text.trim().isNotEmpty;
    final highlightSync =
        _outstandingKeys.isNotEmpty || _justSyncedKeys.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_message != null) StatusBanner(text: _message!),
        if (_error != null) StatusBanner(text: _error!, isError: true),
        if (!_canEdit)
          const Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: StatusBanner(
              text:
                  'View only — no Dropbox write access to the schedule. '
                  'Edit and Delete are disabled.',
            ),
          ),
        if (_committing) const LinearProgressIndicator(color: AppColors.accent),
        Expanded(
          child: PortalPanel(
            padding: listPanelPadding(context),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _syncStatusBar(),
                Row(
                  children: [
                    Flexible(
                      child: AdminListFilterField(
                        controller: _filter,
                        hintText: 'Filter events',
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Flexible(
                      fit: FlexFit.loose,
                      child: CenteredWhenWrapped(
                        spacing: 8,
                        children: [
                          if (_umcImportAvailable)
                            OutlinedButton.icon(
                              onPressed: _committing ? null : _importFromUmc,
                              icon: const Icon(
                                Icons.download_outlined,
                                size: 18,
                              ),
                              label: const Text('UMC import'),
                            ),
                          _attendeePromptButton(),
                          OutlinedButton.icon(
                            onPressed: _events.isEmpty
                                ? null
                                : () => _openExportDialog(),
                            icon: const Icon(
                              Icons.ios_share_outlined,
                              size: 18,
                            ),
                            label: const Text('Export…'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                SizedBox(height: listPanelSectionGap(context)),
                if (widget.workspace.scheduleUrl.isNotEmpty)
                  Padding(
                    padding: EdgeInsets.only(
                      bottom: listPanelSectionGap(context),
                    ),
                    child: Text(
                      'Working copy synced to: '
                      '${displayShareUrl(widget.workspace.scheduleUrl)}',
                      style: TextStyle(
                        color: AppColors.muted,
                        fontSize: isCompactLayout(context) ? 12 : 13,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                Expanded(
                  child: _events.isEmpty
                      ? const Text(
                          'No schedule events yet.',
                          style: TextStyle(color: AppColors.muted),
                        )
                      : order.isEmpty
                      ? const Text(
                          'No events match that filter.',
                          style: TextStyle(color: AppColors.muted),
                        )
                      : isTruncatedListLayout(context)
                      ? _buildCompactScheduleList(order)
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
                                  if (!duoPortrait)
                                    DataColumn(
                                      columnWidth: adminTableIntrinsicColumn,
                                      label: Text('Sync'),
                                    ),
                                  DataColumn(
                                    columnWidth: adminTableWideFlexColumn,
                                    label: Text('Band'),
                                  ),
                                  DataColumn(
                                    columnWidth: adminTableWideFlexColumn,
                                    label: Text('Location'),
                                  ),
                                  if (!duoPortrait)
                                    DataColumn(
                                      columnWidth: adminTableIntrinsicColumn,
                                      label: Text('Date'),
                                    ),
                                  DataColumn(
                                    columnWidth: adminTableIntrinsicColumn,
                                    label: Text('Day'),
                                  ),
                                  DataColumn(
                                    columnWidth: adminTableIntrinsicColumn,
                                    label: Text('Start'),
                                  ),
                                  if (!duoPortrait) ...[
                                    DataColumn(
                                      columnWidth: adminTableIntrinsicColumn,
                                      label: Text('End'),
                                    ),
                                    DataColumn(
                                      columnWidth: adminTableIntrinsicColumn,
                                      label: Text('Type'),
                                    ),
                                  ],
                                  DataColumn(
                                    columnWidth: adminTableActionsColumn,
                                    label: adminTableActionsHeading(),
                                  ),
                                ],
                                rows: [
                                  for (final i in order)
                                    DataRow(
                                      color: WidgetStateProperty.resolveWith((
                                        _,
                                      ) {
                                        if (!highlightSync) return null;
                                        if (_isOutstanding(_events[i])) {
                                          return const Color(0xFF33280F);
                                        }
                                        if (_wasJustSynced(_events[i])) {
                                          return const Color(0xFF1A2E1A);
                                        }
                                        return null;
                                      }),
                                      cells: [
                                        if (!duoPortrait)
                                          DataCell(_syncChipFor(_events[i])),
                                        DataCell(
                                          adminTableText(_events[i].band),
                                        ),
                                        DataCell(
                                          adminTableText(_events[i].location),
                                        ),
                                        if (!duoPortrait)
                                          DataCell(
                                            adminTableText(
                                              _events[i].date,
                                              maxWidth: 88,
                                            ),
                                          ),
                                        DataCell(
                                          adminTableText(
                                            _events[i].day,
                                            maxWidth: 72,
                                          ),
                                        ),
                                        DataCell(
                                          adminTableText(
                                            _events[i].startTime,
                                            maxWidth: 64,
                                          ),
                                        ),
                                        if (!duoPortrait) ...[
                                          DataCell(
                                            adminTableText(
                                              _events[i].endTime,
                                              maxWidth: 64,
                                            ),
                                          ),
                                          DataCell(
                                            adminTableText(
                                              _events[i].type,
                                              maxWidth: 100,
                                            ),
                                          ),
                                        ],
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
                                              onPressed:
                                                  !_canEdit || _committing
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
                                              onPressed:
                                                  !_canEdit || _committing
                                                  ? null
                                                  : () => _deleteEvent(i),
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
                      ? '${order.length} of ${_events.length} event(s) — Refresh'
                      : '${_events.length} event(s) — Refresh',
                  onRefresh: () => _load(forceRefresh: true),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCompactScheduleList(List<int> order) {
    final actionStyle = compactListActionStyle();
    return CompactSectionList(
      children: [
        for (final i in order)
          CompactSectionListRow(
            title: _events[i].band,
            subtitle: _compactScheduleSubtitle(_events[i]),
            actions: [
              OutlinedButton(
                style: actionStyle,
                onPressed: !_canEdit || _committing
                    ? null
                    : () => _startEdit(i),
                child: const Text('Edit'),
              ),
              OutlinedButton(
                style: actionStyle,
                onPressed: !_canEdit || _committing
                    ? null
                    : () => _deleteEvent(i),
                child: const Text('Delete'),
              ),
            ],
          ),
      ],
    );
  }

  String _compactScheduleSubtitle(ScheduleEvent event) {
    final parts = <String>[
      if (event.day.trim().isNotEmpty) event.day.trim(),
      if (event.location.trim().isNotEmpty) event.location.trim(),
    ];
    return parts.join(' · ');
  }

  Widget _buildPreview() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_error != null) StatusBanner(text: _error!, isError: true),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _syncStatusBar(),
              Expanded(
                child: ScheduleRunningOrderPreview(
                  workspace: widget.workspace,
                  events: _events,
                ),
              ),
              SectionRefreshFooter(
                label: '${_events.length} event(s) — Refresh',
                onRefresh: () => _load(forceRefresh: true),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildStats() {
    final typeCols = ScheduleValidation.statsTypeColumns(
      configuredTypes: widget.workspace.eventTypes,
      events: _events,
    );
    final bands = ScheduleValidation.statsBandRows(
      lineupNames: _bandNames,
      events: _events,
    );
    final stats = ScheduleValidation.buildStats(_events);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_error != null) StatusBanner(text: _error!, isError: true),
        Expanded(
          child: PortalPanel(
            padding: listPanelPadding(context),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '${_events.length} total events — counts by band and event type '
                  '(use this to confirm each band has the expected shows / meet & greets).',
                  style: TextStyle(
                    color: AppColors.muted,
                    fontSize: isCompactLayout(context) ? 12 : 13,
                  ),
                ),
                SizedBox(height: listPanelSectionGap(context)),
                Expanded(
                  child: bands.isEmpty
                      ? const Text(
                          'No artists or schedule events to summarize yet.',
                          style: TextStyle(color: AppColors.muted),
                        )
                      : isTruncatedListLayout(context) ||
                            isUnfoldedDuoPortrait(context)
                      ? _buildCompactStatsList(bands, typeCols, stats)
                      : LayoutBuilder(
                          builder: (context, constraints) {
                            return AdminListTableFrame(
                              viewportWidth: constraints.maxWidth,
                              duoPortrait: false,
                              child: DataTable(
                                columnSpacing: 18,
                                horizontalMargin: 8,
                                headingRowHeight: 40,
                                dataRowMinHeight: 36,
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
                                  for (final t in typeCols)
                                    DataColumn(
                                      columnWidth: adminTableIntrinsicColumn,
                                      label: Text(t),
                                    ),
                                ],
                                rows: [
                                  for (final band in bands)
                                    DataRow(
                                      cells: [
                                        DataCell(adminTableText(band)),
                                        for (final t in typeCols)
                                          DataCell(
                                            Text(
                                              '${stats[band]?[t] ?? 0}',
                                              style: TextStyle(
                                                color:
                                                    (stats[band]?[t] ?? 0) == 0
                                                    ? AppColors.muted
                                                    : AppColors.heading,
                                                fontWeight:
                                                    (stats[band]?[t] ?? 0) > 0
                                                    ? FontWeight.w600
                                                    : FontWeight.w400,
                                              ),
                                            ),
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
                  label: '${_events.length} event(s) — Refresh',
                  onRefresh: () => _load(forceRefresh: true),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCompactStatsList(
    List<String> bands,
    List<String> typeCols,
    Map<String, Map<String, int>> stats,
  ) {
    return CompactSectionList(
      children: [
        for (final band in bands)
          CompactSectionListRow(
            title: band,
            subtitle: typeCols
                .map((t) => '$t: ${stats[band]?[t] ?? 0}')
                .join(' · '),
            actions: const [],
          ),
      ],
    );
  }

  Widget _buildEntry() {
    return SingleChildScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      child: PortalPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _syncStatusBar(),
            if (_error != null) StatusBanner(text: _error!, isError: true),
            if (_message != null) StatusBanner(text: _message!),
            if (_shareUrl != null) ...[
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
                          const SnackBar(
                            content: Text('URL copied to clipboard'),
                          ),
                        );
                      },
                      child: const Text('Copy URL'),
                    ),
                  ],
                ),
              ),
            ],
            if (!widget.dropboxConnected)
              const StatusBanner(
                text: 'Connect Dropbox in Settings to save the schedule.',
                isError: true,
              ),
            if (_isNonBand) UrlImagePreview(controller: _imageUrl),
            if (!_isNonBand)
              FormRow(
                label: 'Band Name',
                requiredField: true,
                child: PortalStringDropdown(
                  value: _band,
                  items: _bandOptions,
                  onChanged: (v) {
                    setState(() => _band = v);
                    if (_ownsEventDescription && !_isNonBand) {
                      unawaited(_loadEventDescription(v ?? ''));
                    }
                  },
                  emptyLabel: '—',
                  labelBuilder: (b) => b.isEmpty
                      ? (_bandNames.isEmpty ? '— load lineup first —' : '—')
                      : b,
                ),
              ),
            if (_isNonBand)
              FormRow(
                label: 'Event title',
                requiredField: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: _notes,
                      maxLines: 1,
                      decoration: const InputDecoration(
                        hintText: 'e.g. Best Tattoo Contest',
                      ),
                    ),
                    const HintText(
                      'This becomes the schedule row name (Band column).',
                    ),
                  ],
                ),
              ),
            FormRow(
              label: 'Event Type',
              requiredField: true,
              child: PortalStringDropdown(
                value: _type,
                items: _types,
                onChanged: (v) {
                  final next = v ?? DropdownOptions.empty;
                  final wasNonBand = ScheduleValidation.isNonBandEventType(
                    (_type ?? '').trim(),
                  );
                  final nowNonBand = ScheduleValidation.isNonBandEventType(
                    next.trim(),
                  );
                  final wasOwned = _ownsEventDescription;
                  String? loadLabel;
                  setState(() {
                    _type = next;
                    if (wasNonBand && !nowNonBand) {
                      _imageUrl.clear();
                      _notes.clear();
                    } else if (!wasNonBand && nowNonBand) {
                      _band = DropdownOptions.empty;
                      _notes.clear();
                    }
                    if (wasOwned && !_ownsEventDescription) {
                      _resetEventDescription();
                    } else if (!wasOwned && _ownsEventDescription) {
                      loadLabel = nowNonBand
                          ? _notes.text.trim()
                          : (_band ?? '').trim();
                    }
                  });
                  if (loadLabel != null) {
                    unawaited(_loadEventDescription(loadLabel!));
                  }
                },
              ),
            ),
            if (_isNonBand) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  _nonBandHelp((_type ?? '').trim()),
                  style: const TextStyle(color: AppColors.muted, fontSize: 13),
                ),
              ),
              FormRow(
                label: 'Image URL',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: _imageUrl,
                      decoration: const InputDecoration(
                        hintText: 'https://www.dropbox.com/…?raw=1',
                      ),
                    ),
                    const HintText(shareUrlNormalizationHint),
                  ],
                ),
              ),
            ],
            if (_ownsEventDescription)
              FormRow(
                label: 'Description',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DescriptionBodyField(
                      controller: _descriptionText,
                      maxLines: 6,
                      minLines: 4,
                      hintText: 'Plain-text description for the app…',
                    ),
                    if (_loadingEventDescription)
                      const HintText('Loading description…'),
                    const HintText(
                      'Saved with the description map only when this text '
                      'has changed.',
                    ),
                  ],
                ),
              ),
            FormRow(
              label: 'Venue',
              requiredField: true,
              child: _dropdownWithEdit(
                dropdown: PortalStringDropdown(
                  value: _venue,
                  items: _venues,
                  onChanged: (v) => setState(() => _venue = v),
                ),
                editLabel: 'Edit locations',
                onEdit: _editLocations,
              ),
            ),
            FormRow(
              label: 'Day',
              requiredField: true,
              child: _dropdownWithEdit(
                dropdown: PortalStringDropdown(
                  key: const Key('schedule-entry-day'),
                  value: _day,
                  items: _days,
                  onChanged: _onDayChanged,
                ),
                editLabel: 'Edit days',
                onEdit: _editDays,
              ),
            ),
            FormRow(
              label: 'Date',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  InputDecorator(
                    key: const Key('schedule-entry-date'),
                    decoration: const InputDecoration(),
                    child: Text(
                      (_date ?? '').trim().isEmpty ? '—' : _date!.trim(),
                      style: TextStyle(
                        color: (_date ?? '').trim().isEmpty
                            ? AppColors.muted
                            : AppColors.heading,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text(
                      'Shown from Day and start time. Change Day or start '
                      'time to update it.',
                      style: TextStyle(color: AppColors.muted, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
            FormRow(
              label: 'Start Time',
              requiredField: true,
              child: Row(
                children: [
                  Expanded(
                    child: PortalStringDropdown(
                      key: const Key('schedule-entry-start-hour'),
                      value: _startHour,
                      items: _hourOptions,
                      onChanged: _onStartHourChanged,
                      decoration: const InputDecoration(labelText: 'Hour'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: PortalStringDropdown(
                      value: _startMin,
                      items: _minOptions,
                      onChanged: _onStartMinChanged,
                      decoration: const InputDecoration(labelText: 'Min'),
                    ),
                  ),
                ],
              ),
            ),
            FormRow(
              label: 'Event Length',
              child: PortalStringDropdown(
                value: _length,
                items: _lengthOptions,
                onChanged: _onLengthChanged,
                labelBuilder: (L) =>
                    L.trim().isEmpty ? '— (manual end time)' : '$L min',
              ),
            ),
            FormRow(
              label: 'End Time',
              child: Row(
                children: [
                  Expanded(
                    child: PortalStringDropdown(
                      value: _endHour,
                      items: _hourOptions,
                      onChanged: (v) =>
                          setState(() => _endHour = v ?? DropdownOptions.empty),
                      decoration: const InputDecoration(labelText: 'Hour'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: PortalStringDropdown(
                      value: _endMin,
                      items: _minOptions,
                      onChanged: (v) =>
                          setState(() => _endMin = v ?? DropdownOptions.empty),
                      decoration: const InputDecoration(labelText: 'Min'),
                    ),
                  ),
                ],
              ),
            ),
            if (!_isNonBand)
              FormRow(
                label: 'Notes',
                child: TextField(controller: _notes, maxLines: 2),
              ),
            FormRow(
              label: 'Verify bypass',
              child: CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                controlAffinity: ListTileControlAffinity.leading,
                value: _verifyBypass,
                onChanged: (v) => setState(() => _verifyBypass = v ?? false),
                title: const Text(
                  'Skip validation',
                  style: TextStyle(color: AppColors.heading),
                ),
                subtitle: const Text(
                  'Rules catch double-bookings and odd show lengths — '
                  'bypass when you intentionally need an exception.',
                  style: TextStyle(color: AppColors.muted, fontSize: 12),
                ),
              ),
            ),
            const SizedBox(height: 8),
            CenteredWhenWrapped(
              spacing: 10,
              runSpacing: 10,
              children: [
                FilledButton(
                  onPressed: !_canEdit || _committing ? null : _saveEvent,
                  child: Text(
                    _committing
                        ? 'Saving…'
                        : (_isEditing ? 'Save changes' : 'Add event'),
                  ),
                ),
                OutlinedButton(
                  onPressed: _isEditing
                      ? _cancelEdit
                      : () => widget.onTabChanged(ScheduleTab.view),
                  child: Text(_isEditing ? 'Cancel edit' : 'View schedule'),
                ),
              ],
            ),
            if (_lastSavedEvent != null) ...[
              const SizedBox(height: 20),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFF1F3D1F),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFF33CC33)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Last saved entry',
                      style: TextStyle(
                        color: Color(0xFF99FF99),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _lastSavedEvent!.band,
                      style: const TextStyle(
                        color: AppColors.heading,
                        fontWeight: FontWeight.w600,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${_lastSavedEvent!.location}  ·  ${_lastSavedEvent!.day}  ·  ${_lastSavedEvent!.date}\n'
                      '${_lastSavedEvent!.startTime} – ${_lastSavedEvent!.endTime}'
                      '${_lastSavedEvent!.type.trim().isEmpty ? '' : '  ·  ${_lastSavedEvent!.type}'}',
                      style: const TextStyle(color: AppColors.label),
                    ),
                    const SizedBox(height: 12),
                    CenteredWhenWrapped(
                      spacing: 10,
                      runSpacing: 8,
                      children: [
                        OutlinedButton(
                          onPressed:
                              !_canEdit ||
                                  _committing ||
                                  _lastSavedIndex == null
                              ? null
                              : () => _startEdit(_lastSavedIndex!),
                          child: const Text('Edit last entry'),
                        ),
                        TextButton(
                          onPressed: () => setState(() {
                            _lastSavedEvent = null;
                            _lastSavedIndex = null;
                            _message = null;
                          }),
                          child: const Text('Dismiss'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _dropdownWithEdit({
    required Widget dropdown,
    required String editLabel,
    required Future<void> Function() onEdit,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: dropdown),
        const SizedBox(width: 8),
        TextButton(onPressed: _canEdit ? onEdit : null, child: Text(editLabel)),
      ],
    );
  }
}
