import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:promoter_admin/src/models/emergency_local_paths.dart';
import 'package:promoter_admin/src/models/festival_workspace.dart';
import 'package:promoter_admin/src/models/dropbox_folder_access.dart';
import 'package:promoter_admin/src/screens/festival_setup_choice.dart';
import 'package:promoter_admin/src/services/dropbox_api.dart';
import 'package:promoter_admin/src/services/dropbox_folder_access_service.dart';
import 'package:promoter_admin/src/services/festival_create_service.dart';
import 'package:promoter_admin/src/services/festival_setup_service.dart';
import 'package:promoter_admin/src/services/festival_year_service.dart';
import 'package:promoter_admin/src/models/publish_status.dart';
import 'package:promoter_admin/src/services/pointer_service.dart';
import 'package:promoter_admin/src/services/promote_service.dart';
import 'package:promoter_admin/src/services/publish_status_service.dart';
import 'package:promoter_admin/src/services/day_date_alignment.dart';
import 'package:promoter_admin/src/services/description_map_service.dart';
import 'package:promoter_admin/src/services/desktop_update_stub.dart'
    if (dart.library.io) 'package:promoter_admin/src/services/desktop_update.dart';
import 'package:promoter_admin/src/services/http_fetch.dart';
import 'package:promoter_admin/src/services/emergency_local_mode_support.dart';
import 'package:promoter_admin/src/services/local_content_store.dart';
import 'package:promoter_admin/src/services/artists_export/logo_cache.dart';
import 'package:promoter_admin/src/services/lineup_service.dart';
import 'package:promoter_admin/src/services/schedule_service.dart';
import 'package:promoter_admin/src/services/schedule_validation.dart';
import 'package:promoter_admin/src/services/report_discovery_service.dart';
import 'package:promoter_admin/src/theme/app_theme.dart';
import 'package:promoter_admin/src/widgets/app_version_footer.dart';
import 'package:promoter_admin/src/widgets/emergency_local_mode_panel.dart';
import 'package:promoter_admin/src/widgets/app_shell.dart';
import 'package:promoter_admin/src/widgets/centered_when_wrapped.dart';
import 'package:promoter_admin/src/widgets/folder_access_dialog.dart';
import 'package:promoter_admin/src/widgets/layout_breakpoints.dart';
import 'package:promoter_admin/src/widgets/portal_dropdown.dart';
import 'package:promoter_admin/src/widgets/request_access_dialog.dart';
import 'package:promoter_admin/src/widgets/recent_alerts_list.dart';
import 'package:promoter_admin/src/widgets/schedule_vocabulary_dialog.dart';
import 'package:promoter_admin/src/widgets/url_image_preview.dart';

class SettingsSection extends StatefulWidget {
  const SettingsSection({
    super.key,
    required this.workspace,
    required this.festivalChoices,
    required this.activeFestivalId,
    required this.pointerService,
    required this.dropboxApi,
    required this.scheduleService,
    required this.lineupService,
    required this.descriptionMapService,
    required this.dropboxConnected,
    required this.dropboxLabel,
    required this.dropboxConnecting,
    required this.showPromote,
    required this.publishStatus,
    required this.publishStatusService,
    required this.onShowPromote,
    required this.onWorkspaceChanged,
    required this.onSwitchFestival,
    required this.onAddFestival,
    required this.onDeleteFestival,
    required this.onConnectDropbox,
    required this.onDisconnectDropbox,
  });

  final FestivalWorkspace workspace;
  final List<({String id, String name})> festivalChoices;
  final String activeFestivalId;
  final PointerService pointerService;
  final DropboxApi dropboxApi;
  final ScheduleService scheduleService;
  final LineupService lineupService;
  final DescriptionMapService descriptionMapService;
  final bool dropboxConnected;
  final String dropboxLabel;
  final bool dropboxConnecting;
  final bool showPromote;
  final PublishStatusSnapshot publishStatus;
  final PublishStatusService publishStatusService;
  final ValueChanged<bool> onShowPromote;
  final Future<void> Function(FestivalWorkspace) onWorkspaceChanged;
  final Future<void> Function(String festivalId) onSwitchFestival;
  final Future<void> Function(FestivalWorkspace workspace) onAddFestival;
  final Future<void> Function(String festivalId) onDeleteFestival;
  final Future<void> Function() onConnectDropbox;
  final Future<void> Function() onDisconnectDropbox;

  @override
  State<SettingsSection> createState() => _SettingsSectionState();
}

class _SettingsSectionState extends State<SettingsSection> {
  late final DropboxFolderAccessService _folderAccessService =
      DropboxFolderAccessService(widget.dropboxApi);

  late final TextEditingController _name;
  late final TextEditingController _testing;
  late final TextEditingController _production;
  late final TextEditingController _alertFolder;
  late final TextEditingController _reportsFolder;
  late final TextEditingController _venues;
  final _daysEditorKey = GlobalKey<ScheduleDaysEditorState>();
  late String _dateRollover;
  late final TextEditingController _eventTypes;
  late final TextEditingController _festivalLogo;
  late bool _canEditBands;
  late bool _canEditSchedule;
  late bool _canEditDescriptions;
  late bool _canEditPointers;
  late bool _canEditAlerts;
  late bool _canViewReports;
  late bool _useCityStateField;
  late bool _umcApiEnabled;
  late bool _confidentialTesting;
  late final TextEditingController _umcScheduleApiUrl;
  String? _status;
  String? _error;
  bool _busy = false;

  /// Revealed by tapping the Data files label five times (or always when override active).
  bool _showDemoYearControls = false;
  int _dataFilesLabelTapCount = 0;
  DateTime? _dataFilesLabelTapAt;
  List<String> _demoYears = const [];
  bool _loadingDemoYears = false;
  DataFileShareStatus? _shareStatus;

  bool _emergencyLocalMode = false;
  EmergencyLocalPaths _emergencyLocalPaths = const EmergencyLocalPaths();

  @override
  void initState() {
    super.initState();
    _emergencyLocalMode = widget.workspace.emergencyLocalMode;
    _emergencyLocalPaths = widget.workspace.emergencyLocalPaths;
    _name = TextEditingController(text: widget.workspace.festivalName);
    _testing = TextEditingController(
      text: displayShareUrl(widget.workspace.testingPointerUrl),
    );
    _production = TextEditingController(
      text: displayShareUrl(widget.workspace.productionPointerUrl),
    );
    _alertFolder = TextEditingController(
      text: displayShareUrl(widget.workspace.alertFolderUrl),
    );
    _reportsFolder = TextEditingController(
      text: displayShareUrl(widget.workspace.reportsFolderUrl),
    );
    _venues = TextEditingController(text: widget.workspace.venues.join('\n'));
    _dateRollover = DayDateAlignment.normalizeRolloverChoice(
      widget.workspace.dateRolloverTime,
    );
    _eventTypes = TextEditingController(
      text: ScheduleValidation.withDefaultEventTypes(
        widget.workspace.eventTypes,
      ).join('\n'),
    );
    _festivalLogo = TextEditingController(
      text: displayShareUrl(widget.workspace.festivalLogoUrl),
    );
    _canEditBands = widget.workspace.canEditBands;
    _canEditSchedule = widget.workspace.canEditSchedule;
    _canEditDescriptions = widget.workspace.canEditDescriptions;
    _canEditPointers = widget.workspace.canEditPointers;
    _canEditAlerts = widget.workspace.canEditAlerts;
    _canViewReports = widget.workspace.canViewReports;
    _useCityStateField = widget.workspace.useCityStateField;
    _umcApiEnabled = widget.workspace.umcApiEnabled;
    _confidentialTesting = widget.workspace.confidentialTesting;
    _umcScheduleApiUrl = TextEditingController(
      text: widget.workspace.umcScheduleApiUrl,
    );
    for (final c in [
      _name,
      _testing,
      _production,
      _alertFolder,
      _reportsFolder,
      _venues,
      _eventTypes,
      _festivalLogo,
      _umcScheduleApiUrl,
    ]) {
      c.addListener(_onFormChanged);
    }
    if (widget.workspace.hasDataSourceYearOverride) {
      _showDemoYearControls = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _ensureDemoYearsLoaded();
      });
    }
  }

  void _onFormChanged() {
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(covariant SettingsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.workspace != widget.workspace) {
      _syncControllersFromWorkspace();
      if (!_sameStringList(oldWidget.workspace.days, widget.workspace.days) ||
          !_sameStringList(oldWidget.workspace.dates, widget.workspace.dates)) {
        _daysEditorKey.currentState?.replace(
          widget.workspace.days,
          widget.workspace.dates,
        );
      }
    }
  }

  void _syncControllersFromWorkspace() {
    final w = widget.workspace;
    if (_name.text != w.festivalName) _name.text = w.festivalName;
    if (_testing.text != displayShareUrl(w.testingPointerUrl)) {
      _testing.text = displayShareUrl(w.testingPointerUrl);
    }
    if (_production.text != displayShareUrl(w.productionPointerUrl)) {
      _production.text = displayShareUrl(w.productionPointerUrl);
    }
    if (_alertFolder.text != displayShareUrl(w.alertFolderUrl)) {
      _alertFolder.text = displayShareUrl(w.alertFolderUrl);
    }
    if (_reportsFolder.text != displayShareUrl(w.reportsFolderUrl)) {
      _reportsFolder.text = displayShareUrl(w.reportsFolderUrl);
    }
    final v = w.venues.join('\n');
    if (_venues.text != v) _venues.text = v;
    final roll = DayDateAlignment.normalizeRolloverChoice(w.dateRolloverTime);
    if (_dateRollover != roll) _dateRollover = roll;
    final t = ScheduleValidation.withDefaultEventTypes(w.eventTypes).join('\n');
    if (_eventTypes.text != t) _eventTypes.text = t;
    if (_festivalLogo.text != displayShareUrl(w.festivalLogoUrl)) {
      _festivalLogo.text = displayShareUrl(w.festivalLogoUrl);
    }
    _canEditBands = w.canEditBands;
    _canEditSchedule = w.canEditSchedule;
    _canEditDescriptions = w.canEditDescriptions;
    _canEditPointers = w.canEditPointers;
    _canEditAlerts = w.canEditAlerts;
    _canViewReports = w.canViewReports;
    _useCityStateField = w.useCityStateField;
    _umcApiEnabled = w.umcApiEnabled;
    _confidentialTesting = w.confidentialTesting;
    if (_umcScheduleApiUrl.text != w.umcScheduleApiUrl) {
      _umcScheduleApiUrl.text = w.umcScheduleApiUrl;
    }
    _emergencyLocalMode = w.emergencyLocalMode;
    _emergencyLocalPaths = w.emergencyLocalPaths;
    if (w.hasDataSourceYearOverride) {
      _showDemoYearControls = true;
    }
  }

  @override
  void dispose() {
    for (final c in [
      _name,
      _testing,
      _production,
      _alertFolder,
      _reportsFolder,
      _venues,
      _eventTypes,
      _festivalLogo,
      _umcScheduleApiUrl,
    ]) {
      c.removeListener(_onFormChanged);
      c.dispose();
    }
    super.dispose();
  }

  List<String> _lines(String text) => text
      .split('\n')
      .map((s) => s.trimRight())
      .where((s) => s.isNotEmpty || s == ' ')
      .toList();

  static bool _sameStringList(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// True when the form differs from the last-saved workspace config.
  bool get _hasUnsavedChanges {
    final d = _draft();
    final w = widget.workspace;
    final baselineRollover = DayDateAlignment.normalizeRolloverChoice(
      w.dateRolloverTime,
    );
    final baselineTypes = ScheduleValidation.withDefaultEventTypes(
      w.eventTypes,
    );
    final baselineDays = DayDateAlignment.normalizeDays(w.days);
    final baselineDates = DayDateAlignment.normalizeDates(w.dates);
    final baselineLogo = normalizeDropboxUrl(w.festivalLogoUrl.trim());

    return d.festivalName != w.festivalName.trim() ||
        d.testingPointerUrl != w.testingPointerUrl.trim() ||
        d.productionPointerUrl != w.productionPointerUrl.trim() ||
        d.alertFolderUrl != w.alertFolderUrl.trim() ||
        d.reportsFolderUrl != w.reportsFolderUrl.trim() ||
        d.festivalLogoUrl != baselineLogo ||
        !_sameStringList(d.venues, w.venues) ||
        !_sameStringList(d.dates, baselineDates) ||
        !_sameStringList(d.days, baselineDays) ||
        (_daysEditorKey.currentState?.hasPendingFirstDay ?? false) ||
        d.dateRolloverTime != baselineRollover ||
        !_sameStringList(d.eventTypes, baselineTypes) ||
        d.canEditBands != w.canEditBands ||
        d.canEditSchedule != w.canEditSchedule ||
        d.canEditDescriptions != w.canEditDescriptions ||
        d.canEditPointers != w.canEditPointers ||
        d.canEditAlerts != w.canEditAlerts ||
        d.canViewReports != w.canViewReports ||
        d.useCityStateField != w.useCityStateField ||
        d.umcApiEnabled != w.umcApiEnabled ||
        d.umcScheduleApiUrl != w.umcScheduleApiUrl.trim() ||
        d.confidentialTesting != w.confidentialTesting ||
        d.emergencyLocalMode != w.emergencyLocalMode ||
        d.emergencyLocalPaths != w.emergencyLocalPaths;
  }

  bool get _canSaveConfiguration => !_busy && _hasUnsavedChanges;

  FestivalWorkspace _draft() {
    final editor = _daysEditorKey.currentState;
    final days =
        editor?.draftDays ??
        DayDateAlignment.normalizeDays(widget.workspace.days);
    final dates =
        editor?.draftDates ??
        DayDateAlignment.normalizeDates(widget.workspace.dates);
    final roll = DayDateAlignment.normalizeRolloverChoice(_dateRollover);
    return widget.workspace.copyWith(
      id: widget.workspace.id.isEmpty
          ? widget.activeFestivalId
          : widget.workspace.id,
      festivalName: _name.text.trim(),
      testingPointerUrl: normalizeDropboxUrl(_testing.text.trim()),
      productionPointerUrl: normalizeDropboxUrl(_production.text.trim()),
      alertFolderUrl: normalizeDropboxUrl(_alertFolder.text.trim()),
      reportsFolderUrl: normalizeDropboxUrl(_reportsFolder.text.trim()),
      festivalLogoUrl: normalizeDropboxUrl(_festivalLogo.text.trim()),
      venues: _lines(_venues.text),
      dates: dates,
      days: days,
      dateRolloverTime: roll,
      eventTypes: ScheduleValidation.withDefaultEventTypes(
        _lines(_eventTypes.text),
      ),
      canEditBands: _canEditBands,
      canEditSchedule: _canEditSchedule,
      canEditDescriptions: _canEditDescriptions,
      canEditPointers: _canEditPointers,
      canEditAlerts: _canEditAlerts,
      canViewReports: _canViewReports,
      useCityStateField: _useCityStateField,
      umcApiEnabled: _umcApiEnabled,
      umcScheduleApiUrl: _umcScheduleApiUrl.text.trim(),
      confidentialTesting: _confidentialTesting,
      emergencyLocalMode: _emergencyLocalMode,
      emergencyLocalPaths: _emergencyLocalPaths,
    );
  }

  FestivalWorkspace _applyEmergencyEditFlags(FestivalWorkspace draft) {
    if (!draft.usesEmergencyLocalMode) return draft;
    return draft.copyWith(
      canEditBands: draft.emergencyLocalPaths.artistsCsv.trim().isNotEmpty,
      canEditSchedule: draft.emergencyLocalPaths.scheduleCsv.trim().isNotEmpty,
      canEditDescriptions: draft.emergencyLocalPaths.descriptionMapCsv
          .trim()
          .isNotEmpty,
      canEditAlerts: draft.emergencyLocalPaths.alertsDir.trim().isNotEmpty,
      allowCustomAlerts: draft.emergencyLocalPaths.alertsDir.trim().isNotEmpty,
      canEditPointers: false,
      canViewReports: false,
    );
  }

  Future<FestivalWorkspace> _probeAccess(FestivalWorkspace workspace) async {
    if (!widget.dropboxConnected) return workspace;
    return FestivalCreateService.probeFullWorkspaceAccess(
      workspace,
      widget.dropboxApi,
    );
  }

  Future<FestivalWorkspace> _applyReportDiscovery(
    FestivalWorkspace workspace, {
    bool forceRefresh = false,
  }) async {
    if (!widget.dropboxConnected) return workspace;
    return ReportDiscoveryService.apply(
      workspace,
      widget.dropboxApi,
      forceRefresh: forceRefresh,
    );
  }

  bool _isFolderAccessKindConfigured(FestivalAccessFolderKind kind) {
    switch (kind) {
      case FestivalAccessFolderKind.alerts:
        return widget.workspace.alertFolderUrl.trim().isNotEmpty ||
            widget.workspace.alertFilesFolderPath.trim().isNotEmpty;
      case FestivalAccessFolderKind.master:
        return widget.workspace.testingPointerUrl.trim().isNotEmpty ||
            widget.workspace.productionPointerUrl.trim().isNotEmpty ||
            widget.workspace.masterFilesFolderPath.trim().isNotEmpty;
      case FestivalAccessFolderKind.artists:
        return widget.workspace.bandListUrl.trim().isNotEmpty ||
            widget.workspace.artistFilesFolderPath.trim().isNotEmpty;
      case FestivalAccessFolderKind.schedule:
        return widget.workspace.scheduleUrl.trim().isNotEmpty ||
            widget.workspace.scheduleFilesFolderPath.trim().isNotEmpty;
      case FestivalAccessFolderKind.descriptions:
        return widget.workspace.descriptionMapUrl.trim().isNotEmpty ||
            widget.workspace.descriptionFilesFolderPath.trim().isNotEmpty;
      case FestivalAccessFolderKind.reports:
        return widget.workspace.reportsFolderUrl.trim().isNotEmpty ||
            widget.workspace.reportFilesFolderPath.trim().isNotEmpty;
    }
  }

  List<FestivalAccessFolderKind> _manageableFolderAccessKinds() {
    return FestivalAccessFolderKind.values
        .where(_isFolderAccessKindConfigured)
        .where(
          (kind) => _folderAccessService.isOwnerFor(widget.workspace, kind),
        )
        .toList();
  }

  String _accessSummary(FestivalWorkspace w) {
    final parts = <String>[];
    parts.add(w.canEditBands ? 'Artists ✓' : 'Artists ✗');
    parts.add(w.canEditSchedule ? 'Schedule ✓' : 'Schedule ✗');
    parts.add(w.canEditDescriptions ? 'Descriptions ✓' : 'Descriptions ✗');
    parts.add(w.canEditPointers ? 'Links ✓' : 'Links ✗');
    if (w.alertFolderUrl.trim().isNotEmpty) {
      parts.add(w.canEditAlerts ? 'Alerts ✓' : 'Alerts ✗');
    }
    if (w.reportsFolderUrl.trim().isNotEmpty) {
      parts.add(w.canViewReports ? 'Reports ✓' : 'Reports ✗');
    }
    return parts.join(' · ');
  }

  /// When an alert folder URL is set, require Dropbox write access before saving.
  Future<FestivalWorkspace> _verifyAlertFolderAccess(
    FestivalWorkspace draft,
  ) async {
    if (draft.usesEmergencyLocalMode) {
      final dir = draft.emergencyLocalPaths.alertsDir.trim();
      if (dir.isEmpty) {
        return draft.copyWith(canEditAlerts: false, allowCustomAlerts: false);
      }
      final check = await LocalContentStore.checkPath(dir, directory: true);
      if (!check.writable) {
        throw StateError('Alerts folder is not writable: ${check.summary}');
      }
      return draft.copyWith(canEditAlerts: true, allowCustomAlerts: true);
    }
    final folder = draft.alertFolderUrl.trim();
    if (folder.isEmpty) {
      return draft.copyWith(canEditAlerts: false, alertFilesFolderPath: '');
    }
    if (!widget.dropboxConnected) {
      throw StateError(
        'Connect Dropbox to verify write access on the alert folder before saving.',
      );
    }
    final canWrite = await widget.dropboxApi.canWriteFolderShareUrl(folder);
    if (!canWrite) {
      throw StateError(
        'No Dropbox write access to the alert folder. '
        'Ask the folder owner to grant edit access, then try Save again.',
      );
    }
    String alertPath = draft.alertFilesFolderPath;
    try {
      alertPath = await widget.dropboxApi.resolveApiPath(folder);
    } catch (_) {}
    return draft.copyWith(canEditAlerts: true, alertFilesFolderPath: alertPath);
  }

  /// Persist form draft only when Days/Dates counts align (1:1 + extra date).
  void _syncNormalizedDayDateFields(FestivalWorkspace draft) {
    _daysEditorKey.currentState?.replace(draft.days, draft.dates);
    final roll = DayDateAlignment.normalizeRolloverChoice(
      draft.dateRolloverTime,
    );
    if (_dateRollover != roll) _dateRollover = roll;
  }

  String _cleanError(Object e) {
    final s = e.toString();
    if (s.startsWith('Bad state: ')) return s.substring('Bad state: '.length);
    if (s.startsWith('Exception: ')) return s.substring('Exception: '.length);
    return s;
  }

  Future<FestivalWorkspace> _draftReadyToPersist() async {
    final collected = _daysEditorKey.currentState?.collect();
    if (_daysEditorKey.currentState != null && collected == null) {
      throw StateError(
        _daysEditorKey.currentState?.error ??
            'Days and Dates could not be saved.',
      );
    }
    final draft =
        (collected == null
                ? _draft()
                : _draft().copyWith(
                    days: collected.days,
                    dates: collected.dates,
                  ))
            .withMissingOvernightDate();
    _syncNormalizedDayDateFields(draft);

    final errors = DayDateAlignment.validateLists(
      days: draft.days,
      dates: draft.dates,
    );
    if (errors.isNotEmpty) {
      throw StateError(errors.join('\n'));
    }
    return draft;
  }

  Future<void> _showAlignmentError(String message) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.panel,
        title: const Text('Days / Dates not aligned'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
      _status = null;
    });
    try {
      final before = widget.workspace;
      var draft = await _draftReadyToPersist();
      draft = _applyEmergencyEditFlags(draft);

      final confidentialChanged =
          draft.confidentialTesting != before.confidentialTesting;
      if (!draft.usesEmergencyLocalMode &&
          draft.testingPointerUrl.isNotEmpty &&
          (draft.bandListUrl.isEmpty || confidentialChanged)) {
        if (draft.productionPointerUrl.isNotEmpty) {
          draft = await widget.pointerService.applyPointers(draft);
        } else {
          draft = await widget.pointerService.applyTestingPointer(draft);
        }
        // Pointer load may refresh Days/Dates — require alignment again.
        DayDateAlignment.requireAlignedLists(
          days: draft.days,
          dates: draft.dates,
        );
        _syncNormalizedDayDateFields(draft);
        if (widget.dropboxConnected) {
          draft = await _probeAccess(draft);
        }
      }
      draft = await _verifyAlertFolderAccess(draft);
      if (!draft.usesEmergencyLocalMode && widget.dropboxConnected) {
        draft = await _probeAccess(draft);
      }
      await _purgeScheduleCacheIfVocabChanged(before, draft);
      await widget.onWorkspaceChanged(draft);
      if (!mounted) return;
      setState(() {
        _canEditBands = draft.canEditBands;
        _canEditSchedule = draft.canEditSchedule;
        _canEditDescriptions = draft.canEditDescriptions;
        _canEditPointers = draft.canEditPointers;
        _canEditAlerts = draft.canEditAlerts;
        _canViewReports = draft.canViewReports;
        _error = null;
        final vocabNote = _scheduleVocabChanged(before, draft)
            ? ' Schedule menus will use the updated venues / days / dates / types.'
            : '';
        _status = draft.usesEmergencyLocalMode
            ? 'Local File Mode configuration saved.$vocabNote'
            : draft.alertFolderUrl.trim().isEmpty
            ? 'Configuration saved.$vocabNote'
            : 'Configuration saved. Alert folder write access verified.$vocabNote';
        _busy = false;
      });
    } catch (e) {
      final message = _cleanError(e);
      setState(() {
        _error = message;
        _status = null;
        _busy = false;
      });
      final isAlign =
          message.contains('1:1 with one extra Date') ||
          message.contains('consecutive calendar') ||
          message.contains('unique dates');
      if (isAlign) {
        await _showAlignmentError(message);
      }
    }
  }

  Future<void> _switchFestival(String? festivalId) async {
    if (festivalId == null || festivalId == widget.activeFestivalId) return;
    setState(() {
      _busy = true;
      _error = null;
      _status = 'Switching festival…';
    });
    try {
      // Save current form before switching so edits aren't lost.
      final draft = await _draftReadyToPersist();
      await widget.onWorkspaceChanged(draft);
      await widget.onSwitchFestival(festivalId);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _status = 'Switched festival.';
      });
    } catch (e) {
      final message = _cleanError(e);
      setState(() {
        _busy = false;
        _error = message;
        _status = null;
      });
      final isAlign =
          message.contains('1:1 with one extra Date') ||
          message.contains('consecutive calendar') ||
          message.contains('unique dates');
      if (isAlign) {
        await _showAlignmentError(message);
      }
    }
  }

  FestivalSetupService get _festivalSetup => FestivalSetupService(
    pointerService: widget.pointerService,
    dropboxApi: widget.dropboxApi,
  );

  Future<void> _exportFestivalSetup() async {
    final exportWorkspace = widget.workspace.copyWith(
      canEditPointers: _canEditPointers,
    );
    if (!FestivalSetupService.canExportToMasterFolder(exportWorkspace)) {
      setState(() {
        _error =
            'Export requires Dropbox write access to the festival’s master '
            'pointer folder (same place as the Testing link). '
            'Ask the primary festival administrator to share that folder with you.';
        _status = null;
      });
      return;
    }

    var includeReports = false;
    var includeAlerts = false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          backgroundColor: AppColors.panel,
          title: const Text('Export festival setup'),
          content: SizedBox(
            width: dialogContentWidth(context, desktop: 440),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Saves a setup file to Dropbox next to the Testing and '
                  'Production pointer files, then copies the share link to your '
                  'clipboard so you can send it to a helper.\n\n'
                  'It includes Testing/Production links, venues, days, dates, '
                  'event types, other schedule vocabulary, and your Dropbox '
                  'email so helpers can request write access. Anyone with the '
                  'link can use these settings in the admin app — only share '
                  'with people you trust.',
                ),
                const SizedBox(height: 12),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: includeReports,
                  onChanged: (v) => setLocal(() {
                    includeReports = v ?? false;
                  }),
                  title: const Text(
                    'Include Reports folder link',
                    style: TextStyle(color: AppColors.heading, fontSize: 14),
                  ),
                  subtitle: const Text(
                    'Only for helpers who should open the Reports section.',
                    style: TextStyle(color: AppColors.muted, fontSize: 12),
                  ),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: includeAlerts,
                  onChanged: (v) => setLocal(() {
                    includeAlerts = v ?? false;
                  }),
                  title: const Text(
                    'Include Alerts folder link',
                    style: TextStyle(color: AppColors.heading, fontSize: 14),
                  ),
                  subtitle: const Text(
                    'Only for helpers who should send push announcements.',
                    style: TextStyle(color: AppColors.muted, fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Export to Dropbox'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _busy = true;
      _error = null;
      _status = 'Saving festival setup to Dropbox…';
    });
    try {
      final draft = await _draftReadyToPersist();
      await widget.onWorkspaceChanged(draft);
      final exported = await _festivalSetup.exportToDropboxMaster(
        draft.copyWith(canEditPointers: _canEditPointers),
        includeReports: includeReports,
        includeAlerts: includeAlerts,
      );
      if (exported.accessContactEmail.trim().isNotEmpty) {
        await widget.onWorkspaceChanged(
          draft.copyWith(accessContactEmail: exported.accessContactEmail),
        );
      }
      await Clipboard.setData(ClipboardData(text: exported.shareUrl));
      if (!mounted) return;
      setState(() {
        _busy = false;
        _status =
            'Festival setup saved to Dropbox as ${exported.fileName} '
            '(next to the pointer files). The share link is on your clipboard — '
            'paste it to send to your helper.\n\n'
            '${exported.shareUrl}';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = _cleanError(e);
        _status = null;
      });
    }
  }

  Future<void> _updateFestivalFromSetupLink() async {
    final url = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.panel,
        title: const Text('Update from setup link'),
        content: SizedBox(
          width: dialogContentWidth(context, desktop: 520),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Replace this festival’s configuration (“${widget.workspace.displayName}”) '
                'with a setup file. Testing/Production links, venues, days, dates, '
                'event types, and other package fields are updated.\n\n'
                'Reports and Alerts folder links are only changed if the setup file '
                'includes them. Local File Mode paths are kept.',
                style: const TextStyle(color: AppColors.muted, fontSize: 13),
              ),
              const SizedBox(height: 16),
              JoinFestivalSetupForm(
                submitLabel: 'Update festival',
                onSubmit: (u) => Navigator.pop(context, u),
                onBack: () => Navigator.pop(context),
              ),
            ],
          ),
        ),
      ),
    );
    if (url == null || url.trim().isEmpty || !mounted) return;

    setState(() {
      _busy = true;
      _error = null;
      _status = 'Updating festival from setup link…';
    });
    try {
      final updated = await _festivalSetup.updateFromUrl(
        url.trim(),
        current: widget.workspace,
        dropboxConnected: widget.dropboxConnected,
      );
      await widget.onWorkspaceChanged(updated);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _status =
            'Updated “${updated.festivalName}” from setup link'
            '${updated.eventYear.trim().isEmpty ? '' : ' (year ${updated.eventYear})'}.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = _cleanError(e);
        _status = null;
      });
    }
  }

  Future<void> _addFestival() async {
    final choice = await showAddFestivalSetupDialog(
      context: context,
      dropboxConnected: widget.dropboxConnected,
    );
    if (choice == null || !mounted) return;

    setState(() {
      _busy = true;
      _error = null;
      _status = switch (choice) {
        AddFestivalFromSetupLink() => 'Loading festival setup…',
        AddFestivalFromCreateForm(:final result) =>
          result.createPointerFiles
              ? 'Creating festival on Dropbox…'
              : 'Loading festival from links…',
      };
    });
    try {
      final draft = await _draftReadyToPersist();
      await widget.onWorkspaceChanged(draft);
      late final FestivalWorkspace created;
      var createdFromScratch = false;
      switch (choice) {
        case AddFestivalFromSetupLink(:final setupUrl):
          created = await _festivalSetup.importFromUrl(
            setupUrl,
            dropboxConnected: widget.dropboxConnected,
          );
        case AddFestivalFromCreateForm(:final result):
          if (result.createPointerFiles && !widget.dropboxConnected) {
            throw StateError(
              'Connect Dropbox before creating new festival links and data files.',
            );
          }
          if (result.createPointerFiles) {
            createdFromScratch = true;
            created = await FestivalCreateService(widget.dropboxApi)
                .createFestival(
                  festivalName: result.name,
                  eventYear: result.eventYear,
                  filePrefix: result.filePrefix,
                );
          } else {
            created = await _festivalSetup.materializeManualLinks(
              festivalName: result.name,
              testingPointerUrl: result.testingPointerUrl,
              productionPointerUrl: result.productionPointerUrl,
              reportsFolderUrl: result.reportsFolderUrl,
              alertFolderUrl: result.alertFolderUrl,
              dropboxConnected: widget.dropboxConnected,
            );
          }
      }
      await widget.onAddFestival(created);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _status = createdFromScratch
            ? 'Created “${created.festivalName}” with split Dropbox folders '
                  '(artist, schedule, description, and alert). '
                  'Testing and Production links are ready — send them to your '
                  'app developer if needed. '
                  'Set message_queue.config.yaml dropbox_dir to '
                  '${FestivalCreateService.localAlertSyncPathHint(created.festivalName)}.'
            : 'Added “${created.festivalName}”'
                  '${created.eventYear.trim().isEmpty ? '' : ' (year ${created.eventYear})'}.';
      });
    } catch (e) {
      setState(() {
        _busy = false;
        _error = _cleanError(e);
        _status = null;
      });
    }
  }

  Future<void> _deleteActiveFestival() async {
    if (widget.festivalChoices.length <= 1) {
      setState(() => _error = 'Cannot delete the only festival configuration.');
      return;
    }
    final name = widget.workspace.displayName;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.panel,
        title: const Text('Delete festival config'),
        content: Text(
          'Remove “$name” from this app? '
          'Dropbox data files are not deleted — only this local configuration.',
        ),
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
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onDeleteFestival(widget.activeFestivalId);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _status = 'Deleted festival config “$name”.';
      });
    } catch (e) {
      setState(() {
        _busy = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _loadFromPointer() async {
    setState(() {
      _busy = true;
      _error = null;
      _status = 'Loading festival data…';
    });
    try {
      final before = _draft();
      var updated = await widget.pointerService.applyPointers(
        before,
        forceRefresh: true,
      );
      if (widget.dropboxConnected) {
        setState(() => _status = 'Checking Dropbox write access…');
        updated = await _probeAccess(updated);
        setState(() => _status = 'Scanning reports folder…');
        updated = await _applyReportDiscovery(updated);
      }
      await widget.onWorkspaceChanged(updated);
      widget.publishStatusService.bind(
        workspace: updated,
        dropboxConnected: widget.dropboxConnected,
      );
      if (!mounted) return;
      DataFileShareStatus? shareStatus;
      try {
        shareStatus = await PromoteService(
          pointerService: widget.pointerService,
          dropboxApi: widget.dropboxApi,
        ).inspectDataFileSharing(updated);
      } catch (_) {
        shareStatus = null;
      }
      if (!mounted) return;
      final filled = <String>[];
      final kept = <String>[];
      void track(String label, List<String> was, List<String> now) {
        final had = DayDateAlignment.meaningful(was).isNotEmpty;
        final has = DayDateAlignment.meaningful(now).isNotEmpty;
        if (!had && has) {
          filled.add(label);
        } else if (had) {
          kept.add(label);
        }
      }

      track('venues', before.venues, updated.venues);
      track('days', before.days, updated.days);
      track('dates', before.dates, updated.dates);
      track('event types', before.eventTypes, updated.eventTypes);

      final alignNotes = DayDateAlignment.validateLists(
        days: updated.days,
        dates: updated.dates,
      );
      final vocabBits = <String>[];
      if (filled.isNotEmpty) {
        vocabBits.add('filled empty ${filled.join(', ')}');
      }
      if (kept.isNotEmpty) {
        vocabBits.add('kept existing ${kept.join(', ')}');
      }
      final shareBits = <String>[];
      if (shareStatus?.artistsShared == true) {
        shareBits.add('artists shared with Production (live)');
      }
      if (shareStatus?.mapShared == true) {
        shareBits.add('description map shared with Production (live)');
      }
      if (shareStatus?.scheduleShared == true) {
        shareBits.add('SCHEDULE shared — fix before Publish');
      }
      setState(() {
        _shareStatus = shareStatus;
        _canEditBands = updated.canEditBands;
        _canEditSchedule = updated.canEditSchedule;
        _canEditDescriptions = updated.canEditDescriptions;
        _canEditPointers = updated.canEditPointers;
        _canEditAlerts = updated.canEditAlerts;
        _canViewReports = updated.canViewReports;
        _status =
            'Loaded testing data files + production vocabulary '
            '(year ${updated.eventYear}). '
            '${updated.venues.where((v) => v.trim().isNotEmpty).length} venues, '
            '${updated.dates.where((d) => d.trim().isNotEmpty).length} dates, '
            '${updated.days.where((d) => d.trim().isNotEmpty).length} days, '
            '${updated.eventTypes.length} event types'
            '${vocabBits.isEmpty ? '' : ' — ${vocabBits.join('; ')}'}'
            '${shareBits.isEmpty ? '' : ' — ${shareBits.join('; ')}'}. '
            '${widget.dropboxConnected ? 'Access: ${_accessSummary(updated)}.' : 'Connect Dropbox to detect write access.'}'
            '${alignNotes.isEmpty ? '' : ' Day/Date lists need a fix before Save: ${alignNotes.first}'}';
        _busy = false;
      });
    } catch (e) {
      setState(() {
        _error = _cleanError(e);
        _status = null;
        _busy = false;
      });
    }
  }

  Future<void> _createAlertFolder() async {
    if (!widget.dropboxConnected || _busy) return;
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() {
        _error = 'Set a festival name before creating an alert folder.';
        _status = null;
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _status = 'Creating alert folder on Dropbox…';
    });
    try {
      final alert = await FestivalCreateService(
        widget.dropboxApi,
      ).bootstrapAlertFolder(name);
      _alertFolder.text = alert.shareUrl;
      var draft = _draft().copyWith(
        alertFolderUrl: alert.shareUrl,
        alertFilesFolderPath: alert.path,
        canEditAlerts: true,
        ownsAlertFilesFolder: true,
      );
      await widget.onWorkspaceChanged(draft);
      if (!mounted) return;
      setState(() {
        _canEditAlerts = true;
        _busy = false;
        _status =
            'Created ${FestivalCreateService.alertFilesFolderForName(name)}. '
            'Point message_queue.config.yaml dropbox_dir at '
            '${FestivalCreateService.localAlertSyncPathHint(name)}.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = _cleanError(e);
        _status = null;
      });
    }
  }

  Future<void> _grantFolderAccess(FestivalAccessFolderKind kind) async {
    if (!widget.dropboxConnected || _busy) return;
    var workspace = await _probeAccess(_draft());
    await widget.onWorkspaceChanged(workspace);
    if (!mounted) return;
    if (!_folderAccessService.isOwnerFor(workspace, kind)) {
      setState(() {
        _error =
            'Only the ${kind.settingsLabel.toLowerCase()} folder owner can grant access.';
        _status = null;
      });
      return;
    }
    await showGrantFolderAccessDialog(
      context: context,
      accessService: _folderAccessService,
      workspace: workspace,
      kind: kind,
    );
  }

  Future<void> _viewFolderMembers(FestivalAccessFolderKind kind) async {
    if (!widget.dropboxConnected || _busy) return;
    var workspace = await _probeAccess(_draft());
    await widget.onWorkspaceChanged(workspace);
    if (!mounted) return;
    if (!_folderAccessService.isOwnerFor(workspace, kind)) {
      setState(() {
        _error =
            'Only the ${kind.settingsLabel.toLowerCase()} folder owner can view members.';
        _status = null;
      });
      return;
    }
    await showFolderMembersDialog(
      context: context,
      accessService: _folderAccessService,
      workspace: workspace,
      kind: kind,
    );
  }

  Future<void> _refreshAccess() async {
    if (!widget.dropboxConnected) {
      setState(() {
        _error = 'Connect Dropbox first to detect write access.';
        _status = null;
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _status = 'Checking Dropbox write access…';
    });
    try {
      final updated = await _applyReportDiscovery(await _probeAccess(_draft()));
      await widget.onWorkspaceChanged(updated);
      if (!mounted) return;
      setState(() {
        _canEditBands = updated.canEditBands;
        _canEditSchedule = updated.canEditSchedule;
        _canEditDescriptions = updated.canEditDescriptions;
        _canEditPointers = updated.canEditPointers;
        _canEditAlerts = updated.canEditAlerts;
        _canViewReports = updated.canViewReports;
        _status =
            'Write access: ${_accessSummary(updated)}. '
            'Admin sections without access are hidden.';
        _busy = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
        _status = null;
        _busy = false;
      });
    }
  }

  bool _sameVocabList(List<String> a, List<String> b) {
    final aa = DayDateAlignment.meaningful(a);
    final bb = DayDateAlignment.meaningful(b);
    if (aa.length != bb.length) return false;
    for (var i = 0; i < aa.length; i++) {
      if (aa[i] != bb[i]) return false;
    }
    return true;
  }

  bool _scheduleVocabChanged(
    FestivalWorkspace before,
    FestivalWorkspace after,
  ) {
    return !_sameVocabList(before.venues, after.venues) ||
        !_sameVocabList(before.days, after.days) ||
        !_sameVocabList(before.dates, after.dates) ||
        !_sameVocabList(before.eventTypes, after.eventTypes) ||
        before.dateRolloverTime.trim() != after.dateRolloverTime.trim();
  }

  /// Drop cached schedule bodies so Entry menus reload from updated prefs.
  Future<void> _purgeScheduleCacheIfVocabChanged(
    FestivalWorkspace before,
    FestivalWorkspace after,
  ) async {
    if (!_scheduleVocabChanged(before, after)) return;
    final url = after.scheduleUrl.trim();
    if (url.isNotEmpty) {
      await UrlTextCache.invalidate(url);
    }
  }

  void _onDataFilesLabelTap() {
    final now = DateTime.now();
    final at = _dataFilesLabelTapAt;
    if (at == null || now.difference(at) > const Duration(seconds: 2)) {
      _dataFilesLabelTapCount = 1;
    } else {
      _dataFilesLabelTapCount++;
    }
    _dataFilesLabelTapAt = now;
    if (_dataFilesLabelTapCount < 5) return;
    _dataFilesLabelTapCount = 0;
    setState(() => _showDemoYearControls = true);
    _ensureDemoYearsLoaded();
  }

  Future<void> _ensureDemoYearsLoaded() async {
    if (_loadingDemoYears) return;
    final draft = _draft();
    if (draft.testingPointerUrl.trim().isEmpty &&
        draft.productionPointerUrl.trim().isEmpty) {
      return;
    }
    setState(() => _loadingDemoYears = true);
    try {
      final years = await widget.pointerService.listDataSourceYears(draft);
      if (!mounted) return;
      setState(() {
        _demoYears = years;
        _loadingDemoYears = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingDemoYears = false;
        _error = _cleanError(e);
      });
    }
  }

  Future<void> _setDemoDataYear(String? year) async {
    final target = (year ?? '').trim();
    setState(() {
      _busy = true;
      _error = null;
      _status = target.isEmpty
          ? 'Restoring Testing Current data…'
          : 'Switching data source to $target…';
    });
    try {
      final draft = _draft();
      final updated = target.isEmpty
          ? await widget.pointerService.clearDataSourceYearOverride(
              draft,
              forceRefresh: true,
            )
          : await widget.pointerService.applyDataSourceYear(
              draft,
              target,
              forceRefresh: true,
            );
      // Past-year CDN archives are usually not Dropbox-writable; refresh probe.
      final probed = widget.dropboxConnected
          ? await _probeAccess(updated)
          : updated;
      await widget.onWorkspaceChanged(probed);
      if (!mounted) return;
      setState(() {
        _canEditBands = probed.canEditBands;
        _canEditSchedule = probed.canEditSchedule;
        _canEditDescriptions = probed.canEditDescriptions;
        _canEditPointers = probed.canEditPointers;
        _canEditAlerts = probed.canEditAlerts;
        _canViewReports = probed.canViewReports;
        _status = target.isEmpty
            ? 'Restored Testing Current (year ${probed.eventYear}).'
            : 'Demo/test data source: $target '
                  '(pointer Current remains ${probed.eventYear}). '
                  'Publish is disabled until you switch back to Current. '
                  'Load festival data also restores Current.';
        _busy = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = _cleanError(e);
        _status = null;
        _busy = false;
      });
    }
  }

  Future<void> _refreshShareStatus(FestivalWorkspace workspace) async {
    try {
      final status = await PromoteService(
        pointerService: widget.pointerService,
        dropboxApi: widget.dropboxApi,
      ).inspectDataFileSharing(workspace);
      if (!mounted) return;
      setState(() => _shareStatus = status);
    } catch (_) {
      if (!mounted) return;
      setState(() => _shareStatus = null);
    }
  }

  Future<void> _shareChannelWithProduction({
    required bool artists,
    required bool map,
  }) async {
    if (!widget.dropboxConnected || !_canEditPointers) return;
    setState(() {
      _busy = true;
      _error = null;
      _status = artists
          ? 'Pointing Testing artists at Production…'
          : 'Pointing Testing description map at Production…';
    });
    try {
      final yearService = FestivalYearService(widget.dropboxApi);
      var updated = await yearService.shareTestingChannelsWithProduction(
        workspace: _draft(),
        shareArtists: artists,
        shareMap: map,
      );
      if (widget.dropboxConnected) {
        updated = await _probeAccess(updated);
      }
      await widget.onWorkspaceChanged(updated);
      await _refreshShareStatus(updated);
      if (!mounted) return;
      setState(() {
        _canEditBands = updated.canEditBands;
        _canEditSchedule = updated.canEditSchedule;
        _canEditDescriptions = updated.canEditDescriptions;
        _canEditPointers = updated.canEditPointers;
        _busy = false;
        _status = artists
            ? 'Testing artists now share the Production file (edits are live).'
            : 'Testing description map now shares the Production file (edits are live).';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = _cleanError(e);
        _status = null;
      });
    }
  }

  Future<void> _unshareChannelFromProduction({
    required bool artists,
    required bool map,
  }) async {
    if (!widget.dropboxConnected || !_canEditPointers) return;
    setState(() {
      _busy = true;
      _error = null;
      _status = artists
          ? 'Creating separate Testing artists file…'
          : 'Creating separate Testing description map…';
    });
    try {
      final yearService = FestivalYearService(widget.dropboxApi);
      var updated = await yearService.unshareTestingChannelsFromProduction(
        workspace: _draft(),
        unshareArtists: artists,
        unshareMap: map,
      );
      if (widget.dropboxConnected) {
        updated = await _probeAccess(updated);
      }
      await widget.onWorkspaceChanged(updated);
      await _refreshShareStatus(updated);
      if (!mounted) return;
      setState(() {
        _canEditBands = updated.canEditBands;
        _canEditSchedule = updated.canEditSchedule;
        _canEditDescriptions = updated.canEditDescriptions;
        _canEditPointers = updated.canEditPointers;
        _busy = false;
        _status = artists
            ? 'Testing artists now use a separate *_test.csv file.'
            : 'Testing description map now uses a separate *_test.csv file.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = _cleanError(e);
        _status = null;
      });
    }
  }

  Future<void> _addNewYear() async {
    if (!widget.dropboxConnected || !_canEditPointers) return;

    final yearService = FestivalYearService(widget.dropboxApi);
    String? inferredFolder;
    try {
      inferredFolder = await yearService.inferFolderFromWorkspace(_draft());
    } catch (_) {
      inferredFolder = null;
    }

    if (!mounted) return;
    final draft = _draft();
    final currentYear = draft.eventYear.trim().isNotEmpty
        ? draft.eventYear.trim()
        : DateTime.now().year.toString();
    final result = await showDialog<_AddNewYearResult>(
      context: context,
      builder: (context) => _AddNewYearDialog(
        currentYear: currentYear,
        festivalName: draft.festivalName,
        initialFolder:
            inferredFolder ??
            FestivalCreateService.defaultFolderForName(draft.festivalName),
        initialPrefix: FestivalCreateService.defaultFilePrefix(
          draft.festivalName,
        ),
      ),
    );
    if (result == null || !mounted) return;

    setState(() {
      _busy = true;
      _error = null;
      _status = 'Adding year ${result.newYear}…';
    });
    try {
      await widget.onWorkspaceChanged(draft);
      var updated = await yearService.rollNewYear(
        workspace: draft,
        newYear: result.newYear,
        dropboxFolder: result.folder,
        filePrefix: result.filePrefix,
        shareArtistsWithProduction: result.shareArtistsWithProduction,
        shareMapWithProduction: result.shareMapWithProduction,
      );
      await widget.scheduleService.staging.clearForFestival(updated);
      if (updated.productionPointerUrl.trim().isNotEmpty) {
        try {
          updated = await widget.pointerService.applyPointers(updated);
        } catch (_) {
          // Derived URLs already set from roll; vocabulary load is best-effort.
        }
      }
      if (widget.dropboxConnected) {
        updated = await _probeAccess(updated);
      }
      await widget.onWorkspaceChanged(updated);
      if (!mounted) return;
      setState(() {
        _canEditBands = updated.canEditBands;
        _canEditSchedule = updated.canEditSchedule;
        _canEditDescriptions = updated.canEditDescriptions;
        _canEditPointers = updated.canEditPointers;
        _canEditAlerts = updated.canEditAlerts;
        _canViewReports = updated.canViewReports;
        _busy = false;
        _status =
            'Rolled Testing to ${updated.eventYear} '
            '(archived $currentYear on the Testing link). '
            'Production was not changed — Publish to Production when ready.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.toString();
        _status = null;
      });
    }
  }

  Future<void> _flushLogoCache() async {
    setState(() {
      _error = null;
      _status = null;
    });
    try {
      await LogoCache.flush();
      if (!mounted) return;
      setState(() => _status = 'Logo cache cleared.');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _status = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.showPromote) {
      if (widget.workspace.usesEmergencyLocalMode) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) widget.onShowPromote(false);
        });
      } else {
        return _PromotePanel(
          workspace: widget.workspace,
          dropboxApi: widget.dropboxApi,
          pointerService: widget.pointerService,
          scheduleService: widget.scheduleService,
          lineupService: widget.lineupService,
          descriptionMapService: widget.descriptionMapService,
          publishStatusService: widget.publishStatusService,
          publishStatus: widget.publishStatus,
          dropboxConnected: widget.dropboxConnected,
          onConnectDropbox: widget.onConnectDropbox,
          onBack: () => widget.onShowPromote(false),
        );
      }
    }

    final emergencyMode =
        emergencyLocalFileModeSupported && _emergencyLocalMode;

    return SingleChildScrollView(
      child: PortalPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.workspace.hasDataSourceYearOverride)
              StatusBanner(
                text:
                    'Demo/test mode: viewing archived year '
                    '${widget.workspace.dataSourceYearOverride} data. '
                    'Pointer Current is still ${widget.workspace.eventYear}. '
                    'Publish is blocked. Switch back to Current (or Load festival '
                    'data) before normal editing.',
                isError: true,
              ),
            if (_status != null) StatusBanner(text: _status!),
            if (_error != null) StatusBanner(text: _error!, isError: true),
            if (emergencyMode)
              EmergencyLocalModePanel(
                paths: _emergencyLocalPaths,
                enabled: !_busy,
                onChanged: (paths) =>
                    setState(() => _emergencyLocalPaths = paths),
              )
            else
              Text(
                _confidentialTesting && _canEditPointers
                    ? 'Edits use confidential working files that are not listed '
                          'on the pointer. Volunteers and the fan app keep using '
                          'the public Testing files until you publish. Publish '
                          'writes those working files to the live Testing files '
                          'and Production at the same time.'
                    : 'All files live on Dropbox. Edit against Testing '
                          '(Advanced → Testing in the fan app). '
                          'Publish to Production updates what most attendees see. '
                          'Your app developer may ask you to copy the Testing and Production links below.',
                style: const TextStyle(color: AppColors.muted),
              ),
            const SizedBox(height: 16),
            FormRow(
              label: 'Festival',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PortalStringDropdown(
                    value:
                        widget.festivalChoices.any(
                          (c) => c.id == widget.activeFestivalId,
                        )
                        ? widget.activeFestivalId
                        : (widget.festivalChoices.isNotEmpty
                              ? widget.festivalChoices.first.id
                              : null),
                    items: [for (final c in widget.festivalChoices) c.id],
                    enabled: !_busy,
                    onChanged: _busy ? null : _switchFestival,
                    labelBuilder: (id) {
                      for (final c in widget.festivalChoices) {
                        if (c.id == id) return c.name;
                      }
                      return id;
                    },
                    decoration: const InputDecoration(
                      hintText: 'Choose festival configuration',
                    ),
                  ),
                  const SizedBox(height: 10),
                  CenteredWhenWrapped(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton(
                        onPressed: _busy ? null : _addFestival,
                        child: const Text('Add New Festival'),
                      ),
                      OutlinedButton(
                        onPressed:
                            _busy ||
                                !widget.dropboxConnected ||
                                !FestivalSetupService.canExportToMasterFolder(
                                  widget.workspace.copyWith(
                                    canEditPointers: _canEditPointers,
                                  ),
                                )
                            ? null
                            : _exportFestivalSetup,
                        child: const Text('Export festival setup…'),
                      ),
                      OutlinedButton(
                        onPressed:
                            _busy ||
                                widget.workspace.festivalName.trim().isEmpty
                            ? null
                            : _updateFestivalFromSetupLink,
                        child: const Text('Update from setup link…'),
                      ),
                      OutlinedButton(
                        onPressed: _busy || widget.festivalChoices.length <= 1
                            ? null
                            : _deleteActiveFestival,
                        child: const Text('Delete this config'),
                      ),
                    ],
                  ),
                  const HintText(
                    'Each festival has its own Testing/Production links and vocabulary. '
                    'Add New Festival: join with a setup link, paste links by hand, '
                    'or create Dropbox files from scratch. '
                    'Export festival setup (requires master-folder write access) saves '
                    'the file to Dropbox and copies the link. '
                    'Update from setup link refreshes this festival. '
                    'Switching saves the current form first.',
                  ),
                ],
              ),
            ),
            FormRow(
              label: 'Festival name',
              child: TextField(controller: _name),
            ),
            if (!emergencyMode) ...[
              FormRow(
                label: 'Dropbox connection',
                requiredField: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.dropboxConnected
                          ? 'Connected${widget.dropboxLabel.isEmpty ? '' : ': ${widget.dropboxLabel}'}'
                          : 'Not connected — required to save lineup, schedule, and descriptions.',
                      style: const TextStyle(color: AppColors.heading),
                    ),
                    const SizedBox(height: 10),
                    CenteredWhenWrapped(
                      spacing: 8,
                      children: [
                        if (widget.dropboxConnected)
                          OutlinedButton(
                            onPressed: widget.onDisconnectDropbox,
                            child: const Text('Disconnect'),
                          )
                        else
                          FilledButton(
                            onPressed: widget.dropboxConnecting
                                ? null
                                : widget.onConnectDropbox,
                            child: Text(
                              widget.dropboxConnecting
                                  ? 'Connecting…'
                                  : 'Connect Dropbox',
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              FormRow(
                label: 'Testing link',
                requiredField: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: _testing,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        hintText:
                            'https://www.dropbox.com/.../testingPointer.txt?raw=1',
                      ),
                    ),
                    const HintText(
                      'Dropbox pointer file for Testing. From your app developer, '
                      'or create one and send them the link. Used for artists / schedule / descriptions.',
                    ),
                    const HintText(shareUrlNormalizationHint),
                  ],
                ),
              ),
              FormRow(
                label: 'Production link',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(controller: _production, maxLines: 2),
                    const HintText(
                      'Dropbox pointer file for Production (what most attendees see). '
                      'Also used for venues / dates / days / event types on Load. '
                      'Your app developer may ask for this link.',
                    ),
                    const HintText(shareUrlNormalizationHint),
                  ],
                ),
              ),
              FormRow(
                label: 'Alert folder',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: _alertFolder,
                      maxLines: 2,
                      decoration: InputDecoration(
                        hintText:
                            'https://www.dropbox.com/scl/fo/…/${FestivalCreateService.sanitizeFolderSegment(_name.text.isEmpty ? 'Festival' : _name.text)}_Alert_Files?rlkey=…&raw=1',
                      ),
                    ),
                    const HintText(
                      'Dropbox folder for lineup and custom push `.pending` files. '
                      'New festivals get /{Festival name}_Alert_Files at Dropbox root. '
                      'Save requires write access when set. Update '
                      'message_queue.config.yaml dropbox_dir to the matching local sync path.',
                    ),
                    const HintText(shareUrlNormalizationHint),
                    if (widget.dropboxConnected &&
                        _alertFolder.text.trim().isEmpty) ...[
                      const SizedBox(height: 8),
                      OutlinedButton(
                        onPressed: _busy ? null : _createAlertFolder,
                        child: const Text('Create alert folder on Dropbox'),
                      ),
                    ],
                  ],
                ),
              ),
              FormRow(
                label: 'Reports folder',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: _reportsFolder,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        hintText:
                            'https://www.dropbox.com/scl/fo/…/70K_Reports?rlkey=…&raw=1',
                      ),
                    ),
                    const HintText(
                      'Dropbox folder where generated HTML stats reports are stored '
                      '(e.g. ~/Dropbox/70K_Reports). Write access to this folder '
                      'controls who sees the Reports section — it is not used to '
                      'edit report files from the admin app.',
                    ),
                    const HintText(shareUrlNormalizationHint),
                  ],
                ),
              ),
              UrlImagePreview(
                controller: _festivalLogo,
                padding: const EdgeInsets.only(bottom: 8),
              ),
              FormRow(
                label: 'Festival logo',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: _festivalLogo,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        hintText:
                            'https://www.dropbox.com/.../festival-logo.png?raw=1',
                      ),
                    ),
                    const HintText(
                      'Optional Dropbox (or other) image link used only in PDF '
                      'and HTML schedule exports, where it replaces the festival '
                      'name at the top of each page. Prefer a PNG or JPEG. '
                      '$shareUrlNormalizationHint',
                    ),
                  ],
                ),
              ),
            ],
            if (!emergencyMode) ...[
              FormRow(
                label: 'Data files',
                onLabelTap: _onDataFilesLabelTap,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _ReadonlyLine('Artists', widget.workspace.bandListUrl),
                    _ReadonlyLine('Schedule', widget.workspace.scheduleUrl),
                    _ReadonlyLine(
                      'Description map',
                      widget.workspace.descriptionMapUrl,
                    ),
                    if (widget.workspace.usesConfidentialTesting)
                      const _StatusLine(
                        'Working files',
                        'Confidential copies — not listed on the pointer',
                      ),
                    if (_canEditPointers) ...[
                      const SizedBox(height: 8),
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        controlAffinity: ListTileControlAffinity.leading,
                        title: const Text('Confidential testing files'),
                        subtitle: const Text(
                          'Promoter only. Day-to-day edits use private copies of '
                          'the Testing files. Those copies are not on the pointer, '
                          'so volunteers and the fan app keep the public Testing '
                          'files. Publish writes the private copies to the live '
                          'Testing files and Production at the same time.',
                          style: TextStyle(
                            color: AppColors.muted,
                            fontSize: 12,
                          ),
                        ),
                        value: _confidentialTesting,
                        onChanged: _busy || !widget.dropboxConnected
                            ? null
                            : (value) => setState(
                                () => _confidentialTesting = value ?? false,
                              ),
                      ),
                      if (!widget.dropboxConnected)
                        const HintText(
                          'Connect Dropbox before turning confidential testing files on.',
                        ),
                    ],
                    if (widget.workspace.eventYear.isNotEmpty)
                      _ReadonlyLine('Event year', widget.workspace.eventYear),
                    if (widget.workspace.reportsFolderUrl.trim().isNotEmpty)
                      _StatusLine(
                        'Stats reports',
                        widget.workspace.reportUrl.isNotEmpty
                            ? 'End-user report loaded — open Reports in the sidebar'
                            : 'Not found yet — Load festival data',
                      ),
                    if (widget.workspace.hasDataSourceYearOverride)
                      _ReadonlyLine(
                        'Data source',
                        'Archived ${widget.workspace.dataSourceYearOverride} (demo)',
                      ),
                    if (_showDemoYearControls ||
                        widget.workspace.hasDataSourceYearOverride) ...[
                      const SizedBox(height: 10),
                      Text(
                        'Demo data year',
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: AppColors.label,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      PortalStringDropdown(
                        value: widget.workspace.hasDataSourceYearOverride
                            ? widget.workspace.dataSourceYearOverride
                            : '',
                        items: DropdownOptions.withEmpty([
                          ..._demoYears,
                          if (widget.workspace.hasDataSourceYearOverride &&
                              !_demoYears.contains(
                                widget.workspace.dataSourceYearOverride,
                              ))
                            widget.workspace.dataSourceYearOverride,
                        ]),
                        enabled: !_busy && !_loadingDemoYears,
                        emptyLabel:
                            'Current (${widget.workspace.eventYear.isEmpty ? 'live' : widget.workspace.eventYear})',
                        onChanged: _busy || _loadingDemoYears
                            ? null
                            : _setDemoDataYear,
                        decoration: InputDecoration(
                          hintText: _loadingDemoYears
                              ? 'Loading years…'
                              : 'Current (live Testing)',
                        ),
                      ),
                      const HintText(
                        'Temporary local override for demos / testing. Uses archived '
                        'year sections from the Testing pointer only (not Production). '
                        'Does not change Dropbox pointer files. Prefer Current when '
                        'finished. Publish stays disabled while an archived year is '
                        'selected.',
                      ),
                      if (_demoYears.isEmpty && !_loadingDemoYears)
                        TextButton(
                          onPressed: _busy ? null : _ensureDemoYearsLoaded,
                          child: const Text('Load available years'),
                        ),
                    ],
                    if (widget.dropboxConnected && _canEditPointers) ...[
                      const SizedBox(height: 12),
                      Text(
                        'Testing vs Production files',
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: AppColors.label,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      if (_shareStatus?.scheduleShared == true)
                        const StatusBanner(
                          text:
                              'Schedule Testing and Production point at the same file. '
                              'That is not supported — use a separate Testing schedule.',
                          isError: true,
                        ),
                      Text(
                        _shareStatus == null
                            ? 'Load festival data to detect whether artists / schedule / '
                                  'description map are shared with Production.'
                            : 'Artists: ${_shareStatus!.artistsShared ? 'shared (live)' : 'separate Testing file'} · '
                                  'Schedule: ${_shareStatus!.scheduleShared ? 'SHARED (fix)' : 'separate'} · '
                                  'Descriptions: ${_shareStatus!.mapShared ? 'shared (live)' : 'separate Testing file'}',
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 6),
                      CenteredWhenWrapped(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (_shareStatus?.artistsShared != true)
                            OutlinedButton(
                              onPressed: _busy
                                  ? null
                                  : () => _shareChannelWithProduction(
                                      artists: true,
                                      map: false,
                                    ),
                              child: const Text(
                                'Share artists with Production',
                              ),
                            ),
                          if (_shareStatus?.artistsShared == true)
                            OutlinedButton(
                              onPressed: _busy
                                  ? null
                                  : () => _unshareChannelFromProduction(
                                      artists: true,
                                      map: false,
                                    ),
                              child: const Text('Use separate Testing artists'),
                            ),
                          if (_shareStatus?.mapShared != true)
                            OutlinedButton(
                              onPressed: _busy
                                  ? null
                                  : () => _shareChannelWithProduction(
                                      artists: false,
                                      map: true,
                                    ),
                              child: const Text(
                                'Share description map with Production',
                              ),
                            ),
                          if (_shareStatus?.mapShared == true)
                            OutlinedButton(
                              onPressed: _busy
                                  ? null
                                  : () => _unshareChannelFromProduction(
                                      artists: false,
                                      map: true,
                                    ),
                              child: const Text('Use separate Testing map'),
                            ),
                          TextButton(
                            onPressed: _busy
                                ? null
                                : () => _refreshShareStatus(_draft()),
                            child: const Text('Refresh share status'),
                          ),
                        ],
                      ),
                      const HintText(
                        'Artists may intentionally share one Dropbox file with Production '
                        '(e.g. automated promoter feed — small live edits are OK). '
                        'Description map is optional either way. Schedule must stay separate. '
                        'Requires Testing link write access.',
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton(
                        onPressed: _busy ? null : _addNewYear,
                        child: const Text('Add new year…'),
                      ),
                      const HintText(
                        'Archives Current on the Testing link only and creates '
                        'empty artists / schedule / map files. Production is unchanged '
                        'until you Publish to Production.',
                      ),
                    ],
                  ],
                ),
              ),
              FormRow(
                label: 'File access',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      controlAffinity: ListTileControlAffinity.leading,
                      title: const Text('Artists'),
                      subtitle: Text(
                        widget.workspace.bandListUrl.trim().isEmpty
                            ? 'No artists URL yet'
                            : (_canEditBands
                                  ? 'Write access — Add / Edit / Delete enabled'
                                  : 'No write access — view only (Add / Edit / Delete disabled)'),
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontSize: 12,
                        ),
                      ),
                      value: _canEditBands,
                      onChanged: _busy
                          ? null
                          : (v) => setState(() => _canEditBands = v ?? false),
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      controlAffinity: ListTileControlAffinity.leading,
                      title: const Text('Schedule'),
                      subtitle: Text(
                        widget.workspace.scheduleUrl.trim().isEmpty
                            ? 'No schedule URL yet'
                            : (_canEditSchedule
                                  ? 'Write access — Add / Edit / Delete enabled'
                                  : 'No write access — view only (Add / Edit / Delete disabled)'),
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontSize: 12,
                        ),
                      ),
                      value: _canEditSchedule,
                      onChanged: _busy
                          ? null
                          : (v) =>
                                setState(() => _canEditSchedule = v ?? false),
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      controlAffinity: ListTileControlAffinity.leading,
                      title: const Text('Descriptions'),
                      subtitle: Text(
                        widget.workspace.descriptionMapUrl.trim().isEmpty
                            ? 'No description map URL yet'
                            : (_canEditDescriptions
                                  ? 'Write access — Descriptions section shown'
                                  : 'No write access — Descriptions section hidden'),
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontSize: 12,
                        ),
                      ),
                      value: _canEditDescriptions,
                      onChanged: _busy
                          ? null
                          : (v) => setState(
                              () => _canEditDescriptions = v ?? false,
                            ),
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      controlAffinity: ListTileControlAffinity.leading,
                      title: const Text('Reports'),
                      subtitle: Text(
                        widget.workspace.reportsFolderUrl.trim().isEmpty
                            ? 'No reports folder yet'
                            : (_canViewReports
                                  ? 'Write access — Reports section shown'
                                  : 'No write access — Reports section hidden'),
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontSize: 12,
                        ),
                      ),
                      value: _canViewReports,
                      onChanged: _busy
                          ? null
                          : (v) => setState(() => _canViewReports = v ?? false),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 4, bottom: 4),
                      child: Text(
                        widget.workspace.testingPointerUrl.trim().isEmpty
                            ? 'Links: no Testing link yet'
                            : (_canEditPointers
                                  ? 'Testing link: write access — Add new year available'
                                  : 'Testing link: no write access — Add new year hidden'),
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    const HintText(
                      'Detected from Dropbox when you Load festival data or Refresh. '
                      'Uncheck to hide a section; check to show it even if detection is wrong.',
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton(
                          onPressed: _busy ? null : _refreshAccess,
                          child: const Text('Refresh file access'),
                        ),
                        if (widget.dropboxConnected &&
                            widget.workspace.canOpenDropboxAccessRequest)
                          FilledButton(
                            onPressed: _busy
                                ? null
                                : () => showRequestDropboxAccessDialog(
                                      context: context,
                                      dropboxApi: widget.dropboxApi,
                                      workspace: widget.workspace,
                                      accountLabel: widget.dropboxLabel,
                                    ),
                            child: const Text('Request access'),
                          ),
                      ],
                    ),
                    if (widget.dropboxConnected &&
                        widget.workspace.canOpenDropboxAccessRequest)
                      const HintText(
                        'Request access opens an email to the festival '
                        'administrator with this Dropbox account ID so they '
                        'can grant write access, including more access than '
                        'you have now.',
                      ),
                  ],
                ),
              ),
              if (widget.dropboxConnected &&
                  _manageableFolderAccessKinds().isNotEmpty)
                FormRow(
                  label: 'Folder access',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const HintText(
                        'Grant Dropbox folder access so collaborators can edit only '
                        'master (pointer) files, artists, schedule, descriptions, '
                        'the alert monitoring folder, or the reports folder. Invite '
                        'with the collaborator’s Dropbox account ID from Request access. '
                        'Master access is the most restricted — use it for year transitions '
                        'and pointer control.',
                      ),
                      const SizedBox(height: 8),
                      ..._manageableFolderAccessKinds().map(
                        (kind) => _FolderAccessControls(
                          kind: kind,
                          folderPath: _folderAccessService.folderPathFor(
                            widget.workspace,
                            kind,
                          ),
                          busy: _busy,
                          onGrant: () => _grantFolderAccess(kind),
                          onViewMembers: () => _viewFolderMembers(kind),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
            FormRow(
              label: 'Lineup options',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: const Text('Use city/state fields for artists'),
                    subtitle: const Text(
                      'When enabled, artist entry shows city and state, and Discover '
                      'can populate them from Metal Archives or MusicBrainz. '
                      'Full US state names are stored as two-letter codes.',
                      style: TextStyle(color: AppColors.muted, fontSize: 12),
                    ),
                    value: _useCityStateField,
                    onChanged: _busy
                        ? null
                        : (v) =>
                              setState(() => _useCityStateField = v ?? false),
                  ),
                ],
              ),
            ),
            FormRow(
              label: 'Preferences',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  OutlinedButton(
                    onPressed: _busy ? null : _flushLogoCache,
                    child: const Text('Clear logo cache'),
                  ),
                  const HintText(
                    'Logos are kept on this device. A logo downloads when its '
                    'cache is empty or its URL has changed. Clear the cache if '
                    'a logo looks wrong.',
                  ),
                ],
              ),
            ),
            FormRow(
              label: 'Venues',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(controller: _venues, maxLines: 5),
                  const HintText(
                    'One per line. Loaded from the Production schedule.',
                  ),
                ],
              ),
            ),
            FormRow(
              label: 'Days and Dates',
              child: ScheduleDaysEditor(
                key: _daysEditorKey,
                days: widget.workspace.days,
                dates: widget.workspace.dates,
                enabled: !_busy,
                onChanged: _onFormChanged,
              ),
            ),
            FormRow(
              label: 'Date rollover',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PortalStringDropdown(
                    value: _dateRollover,
                    items: DayDateAlignment.rolloverHourChoices,
                    enabled: !_busy,
                    onChanged: (value) {
                      if (value == null) return;
                      setState(() => _dateRollover = value);
                    },
                  ),
                  const HintText(
                    'Choose an hour from 00:00 to 11:00. Start times from '
                    'midnight until this time use the next Date in the list '
                    '(same Day label). After this time, Date matches the Day’s '
                    'base date. Typical: 08:00.',
                  ),
                ],
              ),
            ),
            FormRow(
              label: 'Event types',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(controller: _eventTypes, maxLines: 4),
                  const HintText(
                    'Always includes Show, Clinic, Meet and Greet, Special Event, '
                    'and Unofficial Event. Add festival-specific types on extra lines.',
                  ),
                ],
              ),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              visualDensity: VisualDensity.compact,
              controlAffinity: ListTileControlAffinity.leading,
              value: _umcApiEnabled,
              onChanged: _busy
                  ? null
                  : (value) => setState(() => _umcApiEnabled = value ?? false),
              title: const Text(
                'UMC API support',
                style: TextStyle(color: AppColors.muted, fontSize: 13),
              ),
            ),
            if (_umcApiEnabled)
              TextField(
                controller: _umcScheduleApiUrl,
                decoration: const InputDecoration(
                  hintText: 'Schedule JSON URL',
                  isDense: true,
                ),
              ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: CenteredWhenWrapped(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      if (!emergencyMode)
                        OutlinedButton(
                          onPressed: _busy ? null : _loadFromPointer,
                          child: Text(
                            _busy ? 'Working…' : 'Load festival data',
                          ),
                        ),
                      FilledButton(
                        onPressed: _canSaveConfiguration ? _save : null,
                        child: Text(
                          _busy
                              ? 'Saving…'
                              : (_hasUnsavedChanges
                                    ? 'Save configuration'
                                    : 'No changes to save'),
                        ),
                      ),
                      if (!emergencyMode &&
                          (_canEditBands ||
                              _canEditSchedule ||
                              _canEditDescriptions))
                        OutlinedButton(
                          onPressed: _busy
                              ? null
                              : () => widget.onShowPromote(true),
                          child: const Text('Publish to Production…'),
                        ),
                      if (desktopUpdatesSupported)
                        OutlinedButton(
                          onPressed: _busy
                              ? null
                              : () => checkDesktopUpdateNow(context),
                          child: const Text('Check for updates'),
                        ),
                    ],
                  ),
                ),
                if (emergencyLocalFileModeSupported)
                  EmergencyLocalModeToggleButton(
                    emergencyLocalMode: _emergencyLocalMode,
                    enabled: !_busy,
                    onToggleEmergencyMode: (enable) async {
                      setState(() => _emergencyLocalMode = enable);
                      if (!enable) {
                        await _save();
                      }
                    },
                  ),
              ],
            ),
            const AppVersionFooter(),
            if (!_busy && _hasUnsavedChanges)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                  'You have unsaved configuration changes.',
                  style: TextStyle(color: AppColors.accent, fontSize: 13),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ReadonlyLine extends StatelessWidget {
  const _ReadonlyLine(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SelectableText(
        '$label: ${value.isEmpty ? '(not set)' : displayShareUrl(value)}',
        style: const TextStyle(color: AppColors.muted, fontSize: 13),
      ),
    );
  }
}

class _StatusLine extends StatelessWidget {
  const _StatusLine(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        '$label: $value',
        style: const TextStyle(color: AppColors.muted, fontSize: 13),
      ),
    );
  }
}

class _PromotePanel extends StatefulWidget {
  const _PromotePanel({
    required this.workspace,
    required this.dropboxApi,
    required this.pointerService,
    required this.scheduleService,
    required this.lineupService,
    required this.descriptionMapService,
    required this.publishStatusService,
    required this.publishStatus,
    required this.dropboxConnected,
    required this.onConnectDropbox,
    required this.onBack,
  });

  final FestivalWorkspace workspace;
  final DropboxApi dropboxApi;
  final PointerService pointerService;
  final ScheduleService scheduleService;
  final LineupService lineupService;
  final DescriptionMapService descriptionMapService;
  final PublishStatusService publishStatusService;
  final PublishStatusSnapshot publishStatus;
  final bool dropboxConnected;
  final Future<void> Function() onConnectDropbox;
  final VoidCallback onBack;

  @override
  State<_PromotePanel> createState() => _PromotePanelState();
}

class _PromotePanelState extends State<_PromotePanel> {
  late final PromoteService _promote = PromoteService(
    pointerService: widget.pointerService,
    dropboxApi: widget.dropboxApi,
  );

  PromoteDiff? _diff;
  String? _error;
  String? _status;
  bool _loadingPreview = true;
  bool _promoting = false;
  int _alertsRefreshToken = 0;

  /// `added` and/or `removed` when that whole group is left out of the push.
  final Set<String> _uncheckedAnnounce = <String>{};

  bool get _canChooseAnnouncement {
    final diff = _diff;
    if (diff == null) return false;
    if (!widget.workspace.canEditBands) return false;
    if (widget.workspace.alertFolderUrl.trim().isEmpty) return false;
    return diff.addedBandNames.isNotEmpty || diff.removedBandNames.isNotEmpty;
  }

  void _setAnnounceChecked(String kind, bool checked) {
    setState(() {
      if (checked) {
        _uncheckedAnnounce.remove(kind);
      } else {
        _uncheckedAnnounce.add(kind);
      }
    });
  }

  BandAnnouncementSelection _announceSelection() {
    final diff = _diff;
    return BandAnnouncementSelection.fromUnchecked(
      addedNames: diff?.addedBandNames ?? const [],
      removedNames: diff?.removedBandNames ?? const [],
      unchecked: _uncheckedAnnounce,
    );
  }

  void _applyConfirmedSelection(BandAnnouncementSelection selection) {
    final diff = _diff;
    if (diff == null) return;
    void mark(bool hadNames, bool kept, String kind) {
      if (!hadNames) return;
      if (kept) {
        _uncheckedAnnounce.remove(kind);
      } else {
        _uncheckedAnnounce.add(kind);
      }
    }

    setState(() {
      mark(
        diff.addedBandNames.isNotEmpty,
        selection.addedNames.isNotEmpty,
        BandAnnouncementSelection.addedKind,
      );
      mark(
        diff.removedBandNames.isNotEmpty,
        selection.removedNames.isNotEmpty,
        BandAnnouncementSelection.removedKind,
      );
    });
  }

  @override
  void initState() {
    super.initState();
    _loadPreview();
  }

  @override
  void didUpdateWidget(covariant _PromotePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.workspace.testingPointerUrl !=
            widget.workspace.testingPointerUrl ||
        oldWidget.workspace.productionPointerUrl !=
            widget.workspace.productionPointerUrl) {
      _loadPreview();
    }
  }

  Future<void> _flushTestingCsvs({String? statusMessage}) async {
    final ws = widget.workspace;
    if (statusMessage != null) {
      setState(() => _status = statusMessage);
    }
    if (ws.canEditSchedule && ws.scheduleUrl.trim().isNotEmpty) {
      await widget.scheduleService.flushSync(ws);
    }
    if (ws.canEditBands && ws.bandListUrl.trim().isNotEmpty) {
      await widget.lineupService.flushSync(ws);
    }
    if (ws.canEditDescriptions && ws.descriptionMapUrl.trim().isNotEmpty) {
      await widget.descriptionMapService.flushSync(ws);
    }
  }

  Future<void> _loadPreview({
    String? keepStatus,
    bool forceRefresh = true,
    bool includeChangeDetails = true,
  }) async {
    setState(() {
      _loadingPreview = true;
      _error = null;
      _status = keepStatus;
      _diff = null;
    });
    try {
      if (keepStatus == null) {
        await _flushTestingCsvs(
          statusMessage: 'Flushing local Testing files to Dropbox…',
        );
      } else {
        await _flushTestingCsvs();
      }
      final diff = await _promote.preview(
        widget.workspace,
        forceRefresh: forceRefresh,
        includeChangeDetails: includeChangeDetails,
      );
      if (!mounted) return;
      setState(() {
        _diff = diff;
        _status = keepStatus;
        _loadingPreview = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _status = keepStatus;
        _loadingPreview = false;
      });
    }
  }

  Future<void> _runPromote() async {
    if (widget.workspace.hasDataSourceYearOverride) {
      setState(() {
        _error =
            'Publish is blocked while demo data year '
            '${widget.workspace.dataSourceYearOverride} is selected. '
            'Switch back to Current in Settings → Data files first.';
        _status = null;
      });
      return;
    }
    if (!widget.dropboxConnected) {
      await widget.onConnectDropbox();
      return;
    }
    final chooseAnnouncement = _canChooseAnnouncement;
    final applySelection =
        widget.workspace.canEditBands &&
        widget.workspace.alertFolderUrl.trim().isNotEmpty;
    final confirmed = await showDialog<BandAnnouncementSelection>(
      context: context,
      barrierDismissible: false,
      builder: (context) => _PromoteConfirmDialog(
        festivalName: widget.workspace.displayName,
        announcementFestivalName: widget.workspace.festivalName,
        diff: _diff,
        canEditBands: widget.workspace.canEditBands,
        canEditSchedule: widget.workspace.canEditSchedule,
        canEditDescriptions: widget.workspace.canEditDescriptions,
        alertFolderConfigured: widget.workspace.alertFolderUrl
            .trim()
            .isNotEmpty,
        chooseAnnouncement: chooseAnnouncement,
        initiallyUnchecked: _uncheckedAnnounce,
        confidentialTesting: widget.workspace.usesConfidentialTesting,
      ),
    );
    if (confirmed == null || !mounted) return;
    if (chooseAnnouncement) {
      _applyConfirmedSelection(confirmed);
    }

    setState(() {
      _promoting = true;
      _error = null;
      _status = 'Flushing local Testing files to Dropbox…';
    });
    try {
      await _flushTestingCsvs();
      setState(() => _status = 'Publishing…');
      final diff = await _promote.promote(
        widget.workspace,
        announcement: applySelection ? confirmed : null,
      );
      if (!mounted) return;

      final alertQueued = diff.messages.any(
        (m) => m.contains('Queued band announcement'),
      );
      final publishedTo = widget.workspace.usesConfidentialTesting
          ? 'Published to Testing and Production.'
          : 'Published to Production.';
      final status = alertQueued
          ? '$publishedTo Queued push for '
                '${PromoteService.lineupChangePhrase(added: diff.announcedAddedBandNames.length, removed: diff.announcedRemovedBandNames.length)} '
                '— ALL app users will see that announcement when it sends. '
                'Processing can take up to 10 minutes.'
          : publishedTo;

      setState(() {
        _promoting = false;
        _status = status;
        _alertsRefreshToken++;
      });

      await showDialog<void>(
        context: context,
        builder: (context) => _PublishResultDialog(
          festivalName: widget.workspace.displayName,
          diff: diff,
          alertQueued: alertQueued,
        ),
      );
      if (!mounted) return;

      widget.publishStatusService.notifyTestingDataChanged(
        forceRefresh: true,
        immediate: true,
      );
      // Refresh counts so Testing → Production preview reflects the publish.
      await _loadPreview(keepStatus: status);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _promoting = false;
        _error = e.toString();
        _status = null;
      });
    }
  }

  bool get _canPromote {
    final ws = widget.workspace;
    return widget.dropboxConnected &&
        !ws.hasDataSourceYearOverride &&
        ws.testingPointerUrl.trim().isNotEmpty &&
        ws.productionPointerUrl.trim().isNotEmpty &&
        ws.testingPointerUrl.trim() != ws.productionPointerUrl.trim() &&
        ws.hasAnyEditAccess &&
        !_loadingPreview &&
        !_promoting &&
        _error == null &&
        !(_diff?.scheduleShared ?? false) &&
        (_diff?.hasPublishableChanges ?? false);
  }

  String _publishButtonLabel(bool yearRoll, String testingYear) {
    if (_promoting) return 'Publishing…';
    if (_loadingPreview) return 'Checking differences…';
    if (_diff != null &&
        !_diff!.hasPublishableChanges &&
        !_diff!.scheduleShared) {
      return 'Nothing to publish';
    }
    if (yearRoll) return 'Publish year $testingYear → Production';
    if (widget.workspace.usesConfidentialTesting) {
      return 'Publish to Testing and Production';
    }
    return 'Publish Testing → Production';
  }

  @override
  Widget build(BuildContext context) {
    final workspace = widget.workspace;
    final yearRoll = _diff?.isYearRoll == true;
    final testingYear = _diff?.testingYear.trim() ?? '';
    final productionYear = _diff?.productionYear.trim() ?? '';
    final alertFolder = workspace.alertFolderUrl.trim();
    final announceSelection = _announceSelection();
    final lineupChanges =
        (_diff?.addedBandNames.isNotEmpty ?? false) ||
        (_diff?.removedBandNames.isNotEmpty ?? false);
    final willAnnounce =
        announceSelection.addedNames.isNotEmpty ||
        announceSelection.removedNames.isNotEmpty;

    return SingleChildScrollView(
      child: PortalPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              yearRoll
                  ? 'Testing is on a newer event year than Production. Publish '
                        'copies ${workspace.usesConfidentialTesting ? 'the confidential working files' : 'Testing artists, schedule, and description map'} onto '
                        'the new-year Production files, then updates the Production '
                        'pointer file (archive Current as $productionYear, set Current '
                        'to $testingYear).'
                        '${workspace.usesConfidentialTesting ? ' The same data is written to the live Testing files at the same time.' : ''}'
                  : workspace.usesConfidentialTesting
                  ? 'Day-to-day edits use confidential working files that are not '
                        'listed on the pointer. Publish writes those files to the '
                        'live Testing files and Production at the same time, '
                        'without breaking Dropbox share links.'
                  : 'Day-to-day edits use Testing. Publish to Production copies '
                        'artists, schedule, and description map onto the Production files '
                        'without breaking Dropbox share links.',
              style: const TextStyle(color: AppColors.muted),
            ),
            const SizedBox(height: 12),
            StatusBanner(
              text: yearRoll
                  ? 'Year roll: Testing $testingYear → Production $productionYear. '
                        'CSV data goes into the $testingYear Production files only; '
                        '$productionYear Production files are left as-is. The Production '
                        'pointer file is then updated so Current points at $testingYear.'
                        '${workspace.usesConfidentialTesting ? ' Live Testing files get the same data at the same time.' : ''}'
                  : workspace.usesConfidentialTesting
                  ? 'Publish writes the confidential working files to the live '
                        'Testing files and Production at the same time. '
                        'Production is what most attendees see.'
                  : 'Production is what most attendees see.',
            ),
            if (workspace.hasDataSourceYearOverride) ...[
              const SizedBox(height: 12),
              StatusBanner(
                text:
                    'Demo data year ${workspace.dataSourceYearOverride} is active. '
                    'Publish is disabled until you restore Current in Settings.',
                isError: true,
              ),
            ],
            if (workspace.canEditBands && alertFolder.isNotEmpty) ...[
              const SizedBox(height: 12),
              StatusBanner(
                text: lineupChanges
                    ? (willAnnounce
                          ? 'This publish will announce '
                                '${PromoteService.lineupChangePhrase(added: announceSelection.addedNames.length, removed: announceSelection.removedNames.length)} '
                                'to ALL festival app users. Uncheck Additions or Removals to leave that group out. '
                                'There is no clawing that push back once it is sent.'
                          : 'No announcement group is checked, so this publish will not queue a lineup announcement. The lineup changes still publish to Production.')
                    : 'If this publish adds or removes bands, a push listing those '
                          'bands goes to ALL users of the festival app. There is no clawing '
                          'that message back once it is sent.',
                isError: !lineupChanges || willAnnounce,
              ),
            ],
            const SizedBox(height: 16),
            if (_status != null) StatusBanner(text: _status!),
            if (_error != null) StatusBanner(text: _error!, isError: true),
            if (yearRoll) ...[
              _ReadonlyLine('Testing event year', testingYear),
              _ReadonlyLine('Production event year', productionYear),
            ],
            _ReadonlyLine('Testing link', workspace.testingPointerUrl),
            _ReadonlyLine('Production link', workspace.productionPointerUrl),
            const SizedBox(height: 12),
            if (!widget.dropboxConnected)
              const StatusBanner(
                text: 'Connect Dropbox in Settings before publishing.',
                isError: true,
              ),
            if (workspace.productionPointerUrl.trim().isEmpty)
              const StatusBanner(
                text: 'Set a Production link in Settings before publishing.',
                isError: true,
              ),
            if (_loadingPreview)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Center(
                  child: CircularProgressIndicator(color: AppColors.accent),
                ),
              )
            else if (_diff != null) ...[
              const Text(
                'Preview',
                style: TextStyle(
                  color: AppColors.label,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              for (final line in _diff!.summaryLines)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    '• $line',
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 13,
                    ),
                  ),
                ),
              if (_diff!.changeDetailLines.isNotEmpty) ...[
                const SizedBox(height: 16),
                const Text(
                  'What will change in Production',
                  style: TextStyle(
                    color: AppColors.label,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Row counts can match when events were edited or reordered. '
                  'These are the differences Publish will copy:',
                  style: TextStyle(color: AppColors.muted, fontSize: 13),
                ),
                const SizedBox(height: 8),
                for (final line in _diff!.changeDetailLines)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      '• $line',
                      style: const TextStyle(
                        color: AppColors.heading,
                        fontSize: 13,
                      ),
                    ),
                  ),
              ] else if (_diff!.hasPublishableChanges &&
                  !_diff!.scheduleShared) ...[
                const SizedBox(height: 12),
                const StatusBanner(
                  text:
                      'Testing and Production look different, but the app could '
                      'not list specific adds/removes/edits. Try Refresh preview.',
                ),
              ],
              if (workspace.canEditBands &&
                  alertFolder.isNotEmpty &&
                  lineupChanges) ...[
                const SizedBox(height: 12),
                _LineupAnnouncementPicker(
                  festivalName: workspace.festivalName,
                  addedNames: _diff!.addedBandNames,
                  removedNames: _diff!.removedBandNames,
                  unchecked: _uncheckedAnnounce,
                  onChanged: _setAnnounceChecked,
                ),
              ],
            ],
            const SizedBox(height: 16),
            if (!_loadingPreview &&
                _diff != null &&
                !_diff!.hasPublishableChanges &&
                !_diff!.scheduleShared &&
                _error == null)
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: StatusBanner(
                  text:
                      'Testing and Production are already aligned — nothing to publish.',
                ),
              ),
            CenteredWhenWrapped(
              spacing: 10,
              runSpacing: 10,
              children: [
                FilledButton(
                  onPressed: _canPromote ? _runPromote : null,
                  child: Text(_publishButtonLabel(yearRoll, testingYear)),
                ),
                OutlinedButton(
                  onPressed: _promoting
                      ? null
                      : () => _loadPreview(forceRefresh: true),
                  child: const Text('Refresh preview'),
                ),
                OutlinedButton(
                  onPressed: _promoting ? null : widget.onBack,
                  child: const Text('Back to Settings'),
                ),
              ],
            ),
            if (alertFolder.isNotEmpty) ...[
              const SizedBox(height: 28),
              RecentAlertsList(
                dropboxApi: widget.dropboxApi,
                folderShareUrl: alertFolder,
                dropboxConnected: widget.dropboxConnected,
                refreshToken: _alertsRefreshToken,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _LineupAnnouncementPicker extends StatelessWidget {
  const _LineupAnnouncementPicker({
    required this.festivalName,
    required this.addedNames,
    required this.removedNames,
    required this.unchecked,
    required this.onChanged,
  });

  final String festivalName;
  final List<String> addedNames;
  final List<String> removedNames;
  final Set<String> unchecked;
  final void Function(String kind, bool checked) onChanged;

  @override
  Widget build(BuildContext context) {
    final added = BandAnnouncementSelection.checkedNames(
      addedNames,
      unchecked,
      BandAnnouncementSelection.addedKind,
    );
    final removed = BandAnnouncementSelection.checkedNames(
      removedNames,
      unchecked,
      BandAnnouncementSelection.removedKind,
    );
    final message = PromoteService.bandAnnouncementText(
      festivalName: festivalName,
      added: added,
      removed: removed,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'One announcement covers every checked group. Uncheck Additions or Removals to leave that whole group out. Additions come first.',
          style: TextStyle(color: AppColors.muted, fontSize: 13),
        ),
        if (addedNames.isNotEmpty)
          _group(
            title: 'Additions',
            kind: BandAnnouncementSelection.addedKind,
            names: addedNames,
          ),
        if (removedNames.isNotEmpty)
          _group(
            title: 'Removals',
            kind: BandAnnouncementSelection.removedKind,
            names: removedNames,
          ),
        const SizedBox(height: 8),
        const Text(
          'Announcement',
          style: TextStyle(color: AppColors.label, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 4),
        if (message.isEmpty)
          const Text(
            'No announcement group is checked — this publish will not queue a lineup announcement.',
            style: TextStyle(color: AppColors.muted, fontSize: 13),
          )
        else
          SelectableText(
            message,
            style: const TextStyle(
              color: AppColors.heading,
              fontSize: 13,
              height: 1.35,
            ),
          ),
      ],
    );
  }

  Widget _group({
    required String title,
    required String kind,
    required List<String> names,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          visualDensity: VisualDensity.compact,
          controlAffinity: ListTileControlAffinity.leading,
          value: BandAnnouncementSelection.isGroupChecked(unchecked, kind),
          onChanged: (value) => onChanged(kind, value ?? false),
          title: Text(
            title,
            style: const TextStyle(
              color: AppColors.label,
              fontWeight: FontWeight.w600,
              fontSize: 14,
            ),
          ),
        ),
        for (final name in names)
          Padding(
            padding: const EdgeInsets.only(left: 40, bottom: 4),
            child: Text(
              '• $name',
              style: const TextStyle(color: AppColors.heading, fontSize: 13),
            ),
          ),
      ],
    );
  }
}

class _PublishResultDialog extends StatelessWidget {
  const _PublishResultDialog({
    required this.festivalName,
    required this.diff,
    required this.alertQueued,
  });

  final String festivalName;
  final PromoteDiff diff;
  final bool alertQueued;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.panel,
      title: const Text('Publish complete'),
      content: SizedBox(
        width: dialogContentWidth(context),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              StatusBanner(
                text:
                    '“$festivalName” Production data was updated successfully.',
              ),
              const Text(
                'What happened:',
                style: TextStyle(
                  color: AppColors.label,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              for (final line in diff.messages)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    '• $line',
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 13,
                    ),
                  ),
                ),
              if (alertQueued) ...[
                const SizedBox(height: 12),
                StatusBanner(
                  text:
                      'Band announcement queued for '
                      '${PromoteService.lineupChangePhrase(added: diff.announcedAddedBandNames.length, removed: diff.announcedRemovedBandNames.length)}. '
                      'ALL app users will receive that push. '
                      'Processing can take up to 10 minutes.',
                  isError: true,
                ),
                if (diff.announcementBody.trim().isNotEmpty) ...[
                  const Text(
                    'Announcement:',
                    style: TextStyle(
                      color: AppColors.label,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  SelectableText(
                    diff.announcementBody,
                    style: const TextStyle(
                      color: AppColors.heading,
                      fontSize: 13,
                      height: 1.35,
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('OK'),
        ),
      ],
    );
  }
}

class _PromoteConfirmDialog extends StatefulWidget {
  const _PromoteConfirmDialog({
    required this.festivalName,
    required this.announcementFestivalName,
    required this.diff,
    required this.canEditBands,
    required this.canEditSchedule,
    required this.canEditDescriptions,
    required this.alertFolderConfigured,
    required this.chooseAnnouncement,
    required this.initiallyUnchecked,
    required this.confidentialTesting,
  });

  final String festivalName;
  final String announcementFestivalName;
  final PromoteDiff? diff;
  final bool canEditBands;
  final bool canEditSchedule;
  final bool canEditDescriptions;
  final bool alertFolderConfigured;
  final bool chooseAnnouncement;
  final Set<String> initiallyUnchecked;
  final bool confidentialTesting;

  @override
  State<_PromoteConfirmDialog> createState() => _PromoteConfirmDialogState();
}

class _PromoteConfirmDialogState extends State<_PromoteConfirmDialog> {
  bool _verifiedTesting = false;
  late Set<String> _unchecked;

  @override
  void initState() {
    super.initState();
    _unchecked = {...widget.initiallyUnchecked};
  }

  void _setAnnounceChecked(String kind, bool checked) {
    setState(() {
      if (checked) {
        _unchecked.remove(kind);
      } else {
        _unchecked.add(kind);
      }
    });
  }

  List<String> get _willUpdate {
    final items = <String>[];
    final diff = widget.diff;
    if (diff != null && diff.isYearRoll) {
      items.add(
        'Production pointer file (archive Current as ${diff.productionYear}, '
        'set Current to ${diff.testingYear})',
      );
    }
    if (widget.canEditBands) items.add('Artists');
    if (widget.canEditSchedule) items.add('Schedule');
    if (widget.canEditDescriptions) items.add('Description map');
    return items;
  }

  @override
  Widget build(BuildContext context) {
    final diff = widget.diff;
    final yearRoll = diff?.isYearRoll == true;
    return AlertDialog(
      backgroundColor: AppColors.panel,
      title: Text(
        yearRoll
            ? 'Confirm publish year ${diff!.testingYear} to Production'
            : widget.confidentialTesting
            ? 'Confirm publish to Testing and Production'
            : 'Confirm publish to Production',
      ),
      content: SizedBox(
        width: dialogContentWidth(context),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              StatusBanner(
                text: yearRoll
                    ? 'This will rewrite the Production pointer file for '
                          '“${widget.festivalName}” (archive ${diff!.productionYear}, '
                          'Current → ${diff.testingYear}) and overwrite the new-year '
                          'Production CSVs.'
                          '${widget.confidentialTesting ? ' The live Testing files get the same data.' : ''} '
                          'Most attendees see Production. '
                          'This cannot be undone from the admin app.'
                    : widget.confidentialTesting
                    ? 'This will overwrite the live Testing files and Production for '
                          '“${widget.festivalName}” with the confidential working files. '
                          'Most attendees see Production. The pointer is not changed. '
                          'This cannot be undone from the admin app.'
                    : 'This will overwrite Production data for '
                          '“${widget.festivalName}”. Most attendees see Production. '
                          'This cannot be undone from the admin app.',
                isError: true,
              ),
              if (widget.chooseAnnouncement) ...[
                const SizedBox(height: 8),
                Builder(
                  builder: (context) {
                    final selection = BandAnnouncementSelection.fromUnchecked(
                      addedNames: diff?.addedBandNames ?? const [],
                      removedNames: diff?.removedBandNames ?? const [],
                      unchecked: _unchecked,
                    );
                    final willAnnounce =
                        selection.addedNames.isNotEmpty ||
                        selection.removedNames.isNotEmpty;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        StatusBanner(
                          text: willAnnounce
                              ? 'This publish will queue a push to ALL festival app users '
                                    'announcing ${PromoteService.lineupChangePhrase(added: selection.addedNames.length, removed: selection.removedNames.length)}. '
                                    'There is no clawing that announcement back once it is sent. '
                                    'Uncheck Additions or Removals to leave that group out.'
                              : 'No announcement group is checked, so this publish will not queue a lineup announcement. The lineup changes still publish to Production.',
                          isError: willAnnounce,
                        ),
                        const SizedBox(height: 8),
                        _LineupAnnouncementPicker(
                          festivalName: widget.announcementFestivalName,
                          addedNames: diff?.addedBandNames ?? const [],
                          removedNames: diff?.removedBandNames ?? const [],
                          unchecked: _unchecked,
                          onChanged: _setAnnounceChecked,
                        ),
                      ],
                    );
                  },
                ),
              ] else if (widget.canEditBands &&
                  widget.alertFolderConfigured) ...[
                const SizedBox(height: 8),
                const StatusBanner(
                  text:
                      'No lineup additions or removals vs Production — no band announcement push '
                      'will be queued by this publish.',
                ),
              ],
              const Text(
                'Review the preview below, then confirm this is what you want to publish.',
                style: TextStyle(color: AppColors.heading, fontSize: 14),
              ),
              const SizedBox(height: 14),
              const Text(
                'Will update:',
                style: TextStyle(
                  color: AppColors.label,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              for (final item in _willUpdate)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    '• $item',
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 13,
                    ),
                  ),
                ),
              if (diff != null) ...[
                const SizedBox(height: 12),
                const Text(
                  'Preview:',
                  style: TextStyle(
                    color: AppColors.label,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                for (final line in diff.summaryLines.take(yearRoll ? 4 : 3))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      '• $line',
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontSize: 13,
                      ),
                    ),
                  ),
              ],
              const SizedBox(height: 8),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _verifiedTesting,
                onChanged: (v) => setState(() => _verifiedTesting = v ?? false),
                title: Text(
                  yearRoll
                      ? 'I have reviewed this preview and want to publish '
                            '$testingYearLabel to Production'
                      : widget.confidentialTesting
                      ? 'I have reviewed this preview and want to publish to Testing and Production'
                      : 'I have reviewed this preview and want to publish to Production',
                  style: const TextStyle(
                    color: AppColors.heading,
                    fontSize: 14,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _verifiedTesting
              ? () => Navigator.pop(
                  context,
                  BandAnnouncementSelection.fromUnchecked(
                    addedNames: widget.diff?.addedBandNames ?? const [],
                    removedNames: widget.diff?.removedBandNames ?? const [],
                    unchecked: _unchecked,
                  ),
                )
              : null,
          child: Text(
            yearRoll
                ? 'Publish year ${diff!.testingYear} to Production'
                : 'Publish to Production',
          ),
        ),
      ],
    );
  }

  String get testingYearLabel {
    final y = widget.diff?.testingYear.trim() ?? '';
    return y.isEmpty ? 'Testing' : y;
  }
}

class _AddNewYearResult {
  const _AddNewYearResult({
    required this.newYear,
    required this.folder,
    required this.filePrefix,
    this.shareArtistsWithProduction = false,
    this.shareMapWithProduction = false,
  });

  final String newYear;
  final String folder;
  final String filePrefix;
  final bool shareArtistsWithProduction;
  final bool shareMapWithProduction;
}

class _AddNewYearDialog extends StatefulWidget {
  const _AddNewYearDialog({
    required this.currentYear,
    required this.festivalName,
    required this.initialFolder,
    required this.initialPrefix,
  });

  final String currentYear;
  final String festivalName;
  final String initialFolder;
  final String initialPrefix;

  @override
  State<_AddNewYearDialog> createState() => _AddNewYearDialogState();
}

class _AddNewYearDialogState extends State<_AddNewYearDialog> {
  late final TextEditingController _year;
  late final TextEditingController _prefix;
  late final TextEditingController _folder;
  bool _shareArtists = false;
  bool _shareMap = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _year = TextEditingController(
      text: FestivalYearService.defaultNewYear(widget.currentYear),
    );
    _prefix = TextEditingController(text: widget.initialPrefix);
    _folder = TextEditingController(text: widget.initialFolder);
    _year.addListener(() => setState(() {}));
    _prefix.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _year.dispose();
    _prefix.dispose();
    _folder.dispose();
    super.dispose();
  }

  void _submit() {
    final year = _year.text.trim();
    final prefix = _prefix.text.trim();
    final folder = _folder.text.trim();
    if (!RegExp(r'^\d{4}$').hasMatch(year)) {
      setState(() => _error = 'Enter a 4-digit year.');
      return;
    }
    if (year == widget.currentYear.trim()) {
      setState(
        () => _error = 'New year must differ from ${widget.currentYear}.',
      );
      return;
    }
    if (prefix.isEmpty) {
      setState(() => _error = 'File prefix is required.');
      return;
    }
    if (folder.isEmpty) {
      setState(() => _error = 'Dropbox folder path is required.');
      return;
    }
    Navigator.pop(
      context,
      _AddNewYearResult(
        newYear: year,
        folder: folder,
        filePrefix: prefix,
        shareArtistsWithProduction: _shareArtists,
        shareMapWithProduction: _shareMap,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final year = _year.text.trim().isEmpty
        ? FestivalYearService.defaultNewYear(widget.currentYear)
        : _year.text.trim();
    final prefix = _prefix.text.trim().isEmpty
        ? widget.initialPrefix
        : _prefix.text.trim();
    final files = FestivalYearService.plannedFilenames(
      prefix: prefix,
      newYear: year,
      shareArtistsWithProduction: _shareArtists,
      shareMapWithProduction: _shareMap,
    );

    return AlertDialog(
      backgroundColor: AppColors.panel,
      title: const Text('Add new year'),
      content: SizedBox(
        width: dialogContentWidth(context),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_error != null) ...[
                StatusBanner(text: _error!, isError: true),
                const SizedBox(height: 12),
              ],
              Text(
                'Current year ${widget.currentYear} will be archived on the '
                'Testing link only. New empty CSV files will be created for $year. '
                'The Production link is not modified — Publish to Production after verifying Testing.',
                style: const TextStyle(color: AppColors.muted, fontSize: 13),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _year,
                decoration: const InputDecoration(
                  labelText: 'New event year',
                  hintText: '2027',
                ),
                onSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _prefix,
                decoration: const InputDecoration(
                  labelText: 'File prefix',
                  hintText: 'mdf',
                ),
                onSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _folder,
                decoration: const InputDecoration(
                  labelText: 'Dropbox folder',
                  hintText: '/FestivalName_Public',
                ),
                onSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: 8),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                controlAffinity: ListTileControlAffinity.leading,
                value: _shareArtists,
                onChanged: (v) => setState(() => _shareArtists = v ?? false),
                title: const Text('Share artists file with Production'),
                subtitle: const Text(
                  'Testing uses the new-year Production artists file (no *_test artists). '
                  'Use for automated promoter feeds.',
                  style: TextStyle(color: AppColors.muted, fontSize: 12),
                ),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                controlAffinity: ListTileControlAffinity.leading,
                value: _shareMap,
                onChanged: (v) => setState(() => _shareMap = v ?? false),
                title: const Text('Share description map with Production'),
                subtitle: const Text(
                  'Optional. Testing edits go straight to the Production map file.',
                  style: TextStyle(color: AppColors.muted, fontSize: 12),
                ),
              ),
              const HintText('Schedule always gets a separate Testing file.'),
              const SizedBox(height: 12),
              Text(
                'Files to create:\n${files.map((f) => '• $f').join('\n')}',
                style: const TextStyle(color: AppColors.muted, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text('Archive ${widget.currentYear} & create $year'),
        ),
      ],
    );
  }
}

class _FolderAccessControls extends StatelessWidget {
  const _FolderAccessControls({
    required this.kind,
    required this.folderPath,
    required this.busy,
    required this.onGrant,
    required this.onViewMembers,
  });

  final FestivalAccessFolderKind kind;
  final String folderPath;
  final bool busy;
  final VoidCallback onGrant;
  final VoidCallback onViewMembers;

  @override
  Widget build(BuildContext context) {
    final pathHint = switch (kind) {
      FestivalAccessFolderKind.alerts =>
        '(folder path will be detected from the alert folder link)',
      FestivalAccessFolderKind.reports =>
        '(folder path will be detected from the reports folder link)',
      FestivalAccessFolderKind.master =>
        '(folder path will be detected from pointer links)',
      _ => '(folder path will be detected from data files)',
    };
    final pathLabel = folderPath.isNotEmpty ? folderPath : pathHint;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            kind.settingsLabel,
            style: const TextStyle(
              color: AppColors.heading,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            pathLabel,
            style: const TextStyle(color: AppColors.muted, fontSize: 12),
          ),
          const SizedBox(height: 6),
          CenteredWhenWrapped(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton(
                onPressed: busy ? null : onGrant,
                child: Text(kind.grantButtonLabel),
              ),
              OutlinedButton(
                onPressed: busy ? null : onViewMembers,
                child: Text('Who has ${kind.settingsLabel} access'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
