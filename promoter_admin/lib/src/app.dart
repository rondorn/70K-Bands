import 'dart:async';

import 'package:flutter/material.dart';
import 'package:promoter_admin/src/branding.dart';
import 'package:promoter_admin/src/models/festival_workspace.dart';
import 'package:promoter_admin/src/screens/onboarding_screen.dart';
import 'package:promoter_admin/src/screens/portal_screen.dart';
import 'package:promoter_admin/src/services/desktop_update_stub.dart'
    if (dart.library.io) 'package:promoter_admin/src/services/desktop_update.dart';
import 'package:promoter_admin/src/services/description_map_service.dart';
import 'package:promoter_admin/src/services/dropbox_api.dart';
import 'package:promoter_admin/src/services/dropbox_auth.dart';
import 'package:promoter_admin/src/services/festival_create_service.dart';
import 'package:promoter_admin/src/services/festival_folder_path_cache.dart';
import 'package:promoter_admin/src/services/lineup_service.dart';
import 'package:promoter_admin/src/services/local_content_store.dart';
import 'package:promoter_admin/src/services/pointer_service.dart';
import 'package:promoter_admin/src/services/promote_service.dart';
import 'package:promoter_admin/src/services/publish_status_service.dart';
import 'package:promoter_admin/src/services/report_discovery_service.dart';
import 'package:promoter_admin/src/services/schedule_service.dart';
import 'package:promoter_admin/src/services/emergency_local_mode_support.dart';
import 'package:promoter_admin/src/services/workspace_store.dart';
import 'package:promoter_admin/src/theme/app_theme.dart';
import 'package:promoter_admin/src/widgets/ios_keyboard_dismiss.dart';
import 'package:promoter_admin/src/widgets/layout_breakpoints.dart';

class PromoterAdminApp extends StatefulWidget {
  const PromoterAdminApp({super.key});

  @override
  State<PromoterAdminApp> createState() => _PromoterAdminAppState();
}

class _PromoterAdminAppState extends State<PromoterAdminApp> {
  final _store = WorkspaceStore();
  final _auth = DropboxAuth();
  late final DropboxApi _dropboxApi = DropboxApi(_auth);
  late final PointerService _pointers = PointerService(dropboxApi: _dropboxApi);
  final _messengerKey = GlobalKey<ScaffoldMessengerState>();
  final _navigatorKey = GlobalKey<NavigatorState>();
  var _updateCheckStarted = false;

  FestivalRegistry? _registry;
  late final LineupService _lineup = LineupService(
    pointerService: _pointers,
    dropboxApi: _dropboxApi,
  );
  late final ScheduleService _schedule = ScheduleService(
    pointerService: _pointers,
    dropboxApi: _dropboxApi,
  );
  late final DescriptionMapService _descriptions = DescriptionMapService(
    pointerService: _pointers,
    dropboxApi: _dropboxApi,
    dropboxAuth: _auth,
  );
  late final PromoteService _promote = PromoteService(
    pointerService: _pointers,
    dropboxApi: _dropboxApi,
  );
  late final PublishStatusService _publishStatus = PublishStatusService(
    promoteService: _promote,
    pointerService: _pointers,
    scheduleService: _schedule,
    lineupService: _lineup,
    descriptionMapService: _descriptions,
  );

  bool _dropboxConnected = false;
  String _dropboxLabel = '';
  bool _connecting = false;

  FestivalWorkspace? get _workspace => _registry?.active;

  bool get _showOnboarding {
    final registry = _registry;
    if (registry == null) return false;
    return registry.needsFestivalSetup;
  }

  @override
  void initState() {
    super.initState();
    // Version check must not wait on Dropbox / workspace bootstrap.
    _startDesktopUpdateCheck();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    var registry = await _store.loadRegistry();
    final repaired = registry.withMissingOvernightDates();
    if (!identical(repaired, registry)) {
      registry = repaired;
      await _store.saveRegistry(registry);
    }
    var active = registry.active;
    if (!active.usesEmergencyLocalMode &&
        active.testingPointerUrl.isNotEmpty &&
        active.bandListUrl.isEmpty) {
      try {
        active = active.productionPointerUrl.trim().isEmpty
            ? await _pointers.applyTestingPointer(active)
            : await _pointers.applyPointers(active);
        registry = registry.upsertActive(active);
        await _store.saveRegistry(registry);
      } catch (_) {}
    }
    final connected = await _auth.isConnected;
    final label = connected ? await _auth.accountLabel() : '';
    setState(() {
      _registry = registry;
      _dropboxConnected = connected;
      _dropboxLabel = label;
    });
    if (connected) {
      unawaited(_auth.ensureAccountId().catchError((Object _) => ''));
      unawaited(_refreshFestivalDataOnLaunch(registry));
    }
  }

  void _startDesktopUpdateCheck() {
    if (_updateCheckStarted) return;
    _updateCheckStarted = true;
    unawaited(promptForDesktopUpdate(_navigatorKey));
  }

  /// Re-resolve Dropbox file URLs and start a background publish-status check.
  Future<void> _refreshFestivalDataOnLaunch(FestivalRegistry registry) async {
    var active = registry.active;
    if (active.usesEmergencyLocalMode) return;
    if (active.testingPointerUrl.trim().isEmpty) return;
    try {
      active = active.productionPointerUrl.trim().isEmpty
          ? await _pointers.applyTestingPointer(active, forceRefresh: true)
          : await _pointers.applyPointers(active, forceRefresh: true);
      if (!mounted) return;
      var registryToSave = registry.upsertActive(active);
      final live = _registry;
      if (live != null && live.activeFestivalId == registry.activeFestivalId) {
        final merged = live.active.preservingSessionReportFields(
          registryToSave.active,
        );
        if (merged != registryToSave.active) {
          registryToSave = registryToSave.upsertActive(merged);
        }
      }
      final resolved = registryToSave.active;
      if (_dropboxConnected &&
          resolved.reportsFolderUrl.trim().isNotEmpty &&
          resolved.canViewReports &&
          !ReportDiscoveryService.isCacheValid(resolved)) {
        final discovered = await ReportDiscoveryService.apply(
          resolved,
          _dropboxApi,
          forceRefresh: true,
        );
        if (!mounted) return;
        registryToSave = registryToSave.upsertActive(discovered);
      }
      await _store.saveRegistry(registryToSave);
      setState(() => _registry = registryToSave);
      _publishStatus.bind(
        workspace: registryToSave.active,
        dropboxConnected: _dropboxConnected,
      );
      unawaited(
        _validateFolderPathCacheInBackground(registryToSave.activeFestivalId),
      );
    } catch (_) {
      if (!mounted) return;
      _publishStatus.bind(
        workspace: registry.active,
        dropboxConnected: _dropboxConnected,
      );
    }
  }

  bool _workspaceHasFolderUrls(FestivalWorkspace workspace) {
    return workspace.bandListUrl.trim().isNotEmpty ||
        workspace.scheduleUrl.trim().isNotEmpty ||
        workspace.descriptionMapUrl.trim().isNotEmpty ||
        workspace.testingPointerUrl.trim().isNotEmpty ||
        workspace.productionPointerUrl.trim().isNotEmpty ||
        workspace.alertFolderUrl.trim().isNotEmpty;
  }

  /// Validate cached Dropbox folder paths against share URLs without blocking UI.
  ///
  /// On load the cached paths are shown immediately. If this probe finds stale
  /// cache or changed access flags, persisted data is updated and [setState]
  /// refreshes the UI silently (no snackbar).
  Future<void> _validateFolderPathCacheInBackground(String festivalId) async {
    if (!_dropboxConnected) return;
    final snapshot = _registry;
    if (snapshot == null || snapshot.activeFestivalId != festivalId) return;
    final before = snapshot.active;
    if (!_workspaceHasFolderUrls(before)) return;
    try {
      final probed = await FestivalCreateService.probeFullWorkspaceAccess(
        before,
        _dropboxApi,
      );
      if (!mounted) return;
      final current = _registry;
      if (current == null || current.activeFestivalId != festivalId) return;
      if (!FestivalFolderPathCache.backgroundProbeDiffers(before, probed)) {
        return;
      }
      final merged = current.active.preservingSessionReportFields(probed);
      final registry = current.upsertActive(merged);
      if (FestivalFolderPathCache.persistedProbeDiffers(before, merged)) {
        await _store.saveRegistry(registry);
      }
      setState(() => _registry = registry);
      _publishStatus.bind(
        workspace: registry.active,
        dropboxConnected: _dropboxConnected,
      );
    } catch (_) {
      // Keep cached paths; user can Refresh file access later.
    }
  }

  Future<void> _save(FestivalWorkspace workspace) async {
    var toSave = workspace;
    final current = _registry?.active;
    if (current != null && current.id == workspace.id) {
      toSave = current.preservingSessionReportFields(workspace);
    }
    final registry = (_registry ?? await _store.loadRegistry()).upsertActive(
      toSave,
    );
    await _store.saveRegistry(registry);
    setState(() => _registry = registry);
    _publishStatus.bind(
      workspace: registry.active,
      dropboxConnected: _dropboxConnected,
    );
  }

  Future<void> _switchFestival(String festivalId) async {
    final current = _workspace;
    // Persist any in-memory identity; settings save handles form fields.
    if (current != null) {
      try {
        if (current.usesEmergencyLocalMode) {
          if (current.hasScheduleLocalPath) {
            await _schedule.flushSync(current);
          }
          if (current.hasArtistsLocalPath) {
            await _lineup.flushSync(current);
          }
          if (current.hasDescriptionMapLocalPath) {
            await _descriptions.flushSync(current);
          }
        } else {
          if (current.canEditSchedule &&
              current.scheduleUrl.trim().isNotEmpty) {
            await _schedule.flushSync(current);
          }
          if (current.canEditBands && current.bandListUrl.trim().isNotEmpty) {
            await _lineup.flushSync(current);
          }
          if (current.canEditDescriptions &&
              current.descriptionMapUrl.trim().isNotEmpty) {
            await _descriptions.flushSync(current);
          }
        }
      } catch (e) {
        _messengerKey.currentState?.showSnackBar(
          SnackBar(content: Text('Testing sync before switch failed: $e')),
        );
      }
      await _store.saveRegistry(
        (_registry ?? await _store.loadRegistry()).upsertActive(current),
      );
    }
    // Trust persisted canEdit* for an immediate switch; refresh probes in the
    // background so Dropbox latency does not block the UI.
    final registry = await _store.switchActive(festivalId);
    setState(() => _registry = registry);
    unawaited(_validateFolderPathCacheInBackground(festivalId));
    final active = registry.active;
    _publishStatus.bind(workspace: active, dropboxConnected: _dropboxConnected);
  }

  /// Re-probe Dropbox write flags for [festivalId] without blocking the UI.
  /// No-ops if the user has already switched away before the probe finishes.
  Future<void> _refreshWriteAccessInBackground(String festivalId) async {
    await _validateFolderPathCacheInBackground(festivalId);
  }

  Future<void> _addFestival(FestivalWorkspace workspace) async {
    final registry = await _store.addFestival(seed: workspace);
    setState(() => _registry = registry);
    _publishStatus.bind(
      workspace: registry.active,
      dropboxConnected: _dropboxConnected,
    );
  }

  /// First-launch create replaces the blank placeholder instead of adding a second festival.
  Future<void> _createFestivalFromOnboarding(
    FestivalWorkspace workspace,
  ) async {
    final current = _registry ?? await _store.loadRegistry();
    if (current.festivals.length == 1 && !current.active.isConfigured) {
      final id = current.activeFestivalId;
      final registry = current.upsertActive(workspace.copyWith(id: id));
      await _store.saveRegistry(registry);
      setState(() => _registry = registry);
      _publishStatus.bind(
        workspace: registry.active,
        dropboxConnected: _dropboxConnected,
      );
      return;
    }
    final registry = await _store.addFestival(seed: workspace);
    setState(() => _registry = registry);
    _publishStatus.bind(
      workspace: registry.active,
      dropboxConnected: _dropboxConnected,
    );
  }

  Future<void> _deleteFestival(String festivalId) async {
    try {
      final registry = await _store.deleteFestival(festivalId);
      setState(() => _registry = registry);
    } catch (e) {
      _messengerKey.currentState?.showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _connectDropbox() async {
    setState(() => _connecting = true);
    try {
      final label = await _auth.connectInteractive();
      setState(() {
        _dropboxConnected = true;
        _dropboxLabel = label;
      });
      final active = _workspace;
      if (active != null) {
        _publishStatus.bind(workspace: active, dropboxConnected: true);
        if (_workspaceHasFolderUrls(active)) {
          final festivalId = _registry?.activeFestivalId ?? active.id;
          if (festivalId.isNotEmpty) {
            unawaited(_validateFolderPathCacheInBackground(festivalId));
          }
        }
      }
      if (!_showOnboarding) {
        _messengerKey.currentState?.showSnackBar(
          SnackBar(
            content: Text(
              'Connected to Dropbox${label.isEmpty ? '' : ': $label'}',
            ),
          ),
        );
      }
    } catch (e) {
      _messengerKey.currentState?.showSnackBar(
        SnackBar(content: Text('Dropbox: $e')),
      );
    } finally {
      if (mounted) setState(() => _connecting = false);
    }
  }

  Future<void> _disconnectDropbox() async {
    await _auth.disconnect();
    setState(() {
      _dropboxConnected = false;
      _dropboxLabel = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    final workspace = _workspace;
    final registry = _registry;
    return MaterialApp(
      title: AppBrand.name,
      debugShowCheckedModeBanner: false,
      navigatorKey: _navigatorKey,
      scaffoldMessengerKey: _messengerKey,
      theme: buildPromoterTheme(),
      builder: (context, child) {
        return IosKeyboardDismiss(
          child: CompactPhoneOrientationScope(
            child: child ?? const SizedBox.shrink(),
          ),
        );
      },
      home: workspace == null || registry == null
          ? DecoratedBox(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [AppColors.bgTop, AppColors.bgBottom],
                ),
              ),
              child: const Scaffold(
                backgroundColor: Colors.transparent,
                body: Center(
                  child: CircularProgressIndicator(color: AppColors.accent),
                ),
              ),
            )
          : _showOnboarding
          ? OnboardingScreen(
              pointerService: _pointers,
              dropboxApi: _dropboxApi,
              dropboxConnected: _dropboxConnected,
              dropboxLabel: _dropboxLabel,
              dropboxConnecting: _connecting,
              onCreateFestival: _createFestivalFromOnboarding,
              onConnectDropbox: _connectDropbox,
            )
          : PortalScreen(
              key: ValueKey(workspace.id),
              workspace: workspace,
              festivalChoices: registry.choices,
              activeFestivalId: registry.activeFestivalId,
              pointerService: _pointers,
              dropboxApi: _dropboxApi,
              lineupService: _lineup,
              scheduleService: _schedule,
              descriptionMapService: _descriptions,
              publishStatusService: _publishStatus,
              dropboxConnected: _dropboxConnected,
              dropboxLabel: _dropboxLabel,
              dropboxConnecting: _connecting,
              onWorkspaceChanged: _save,
              onSwitchFestival: _switchFestival,
              onAddFestival: _addFestival,
              onDeleteFestival: _deleteFestival,
              onConnectDropbox: _connectDropbox,
              onDisconnectDropbox: _disconnectDropbox,
            ),
    );
  }
}
