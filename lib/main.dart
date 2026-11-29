import 'dart:async';
import 'dart:convert';
import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';
import 'core/app_logger.dart';
import 'core/constants.dart';
import 'core/platform_helper.dart';
import 'models/pomodoro_state.dart';
import 'providers/app_state_provider.dart';
import 'services/database_service.dart';
import 'services/music_player_service.dart';
import 'ui/app_shell.dart';
import 'ui/shared/work_note_standalone_window.dart';
import 'ui/shared/work_note_window_coordinator.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();

  if (PlatformHelper.isDesktop) {
    try {
      final windowController = await WindowController.fromCurrentEngine();
      if (windowController.arguments.isNotEmpty) {
        final Map<String, dynamic> data =
            jsonDecode(windowController.arguments);
        if (data['type'] == 'work_note') {
          runApp(WorkNoteStandaloneApp(
            windowController: windowController,
            realm: AppRealmX.fromDb(data['realm'] as String?),
            timeRecordId: data['timeRecordId'] as String?,
            outcomeId: data['outcomeId'] as String?,
            projectId: data['projectId'] as String?,
            taskTitle: data['taskTitle'] as String? ?? 'تسک بدون عنوان',
            projectName: data['projectName'] as String?,
            projectColorHex: data['projectColorHex'] as String?,
            startHidden: data['prewarm'] == true,
          ));
          return;
        }
      }
    } catch (e, st) {
      AppLogger.warn('Main', 'Secondary window args check skipped: $e');
      if (st.toString().isNotEmpty) {
        // Logged for diagnostics
      }
    }
  }

  try {
    final dbDir = await DatabaseService.instance.getDatabaseDirectoryPath();
    await AppLogger.init(dbDir);
  } catch (e) {
    AppLogger.warn('Main', 'AppLogger init skipped: $e');
  }

  await PlatformHelper.initWindowManager();

  final appState = AppStateProvider();
  await appState.initialize();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppStateProvider>.value(value: appState),
        ChangeNotifierProvider<MusicPlayerService>.value(
            value: MusicPlayerService.instance),
      ],
      child: const MabFocusApp(),
    ),
  );
}

class MabFocusApp extends StatefulWidget {
  const MabFocusApp({super.key});

  @override
  State<MabFocusApp> createState() => _MabFocusAppState();
}

class _MabFocusAppState extends State<MabFocusApp> with WindowListener {
  bool _isDesktopLifecycleAttached = false;
  bool _isShuttingDown = false;

  @override
  void initState() {
    super.initState();
    final provider = context.read<AppStateProvider>();
    if (PlatformHelper.isDesktop && !provider.isTestMode) {
      _isDesktopLifecycleAttached = true;
      windowManager.addListener(this);
      unawaited(windowManager.setPreventClose(true).catchError((_) {}));
      WidgetsBinding.instance.addPostFrameCallback((_) {
        Future<void>.delayed(const Duration(milliseconds: 650), () {
          if (!mounted || _isShuttingDown) return;
          WorkNoteWindowCoordinator.instance.prewarm();
        });
      });
    }
  }

  @override
  Future<void> onWindowClose() async {
    if (_isShuttingDown) return;
    _isShuttingDown = true;
    try {
      await WorkNoteWindowCoordinator.instance.disposeHostWindow();
    } catch (e) {
      AppLogger.warn('Main', 'Failed to dispose work note host window', e);
    }
    try {
      if (mounted) {
        await context
            .read<AppStateProvider>()
            .flushPendingMutations()
            .timeout(const Duration(seconds: 3), onTimeout: () {
          AppLogger.warn('Main', 'flushPendingMutations timed out on close');
        });
      }
    } catch (e, st) {
      AppLogger.error('Main', 'Error flushing mutations on close', e, st);
    }
    try {
      await windowManager.setPreventClose(false);
      await windowManager.close();
    } catch (e, st) {
      AppLogger.error('Main', 'Error closing window', e, st);
    }
  }

  @override
  void dispose() {
    if (_isDesktopLifecycleAttached) {
      windowManager.removeListener(this);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.select<AppStateProvider, RealmPalette>(
      (p) => p.activePalette,
    );
    final isLife = context.select<AppStateProvider, bool>(
      (p) => p.dashboardRealm == AppRealm.life,
    );
    final baseTextTheme =
        GoogleFonts.vazirmatnTextTheme(ThemeData.dark().textTheme);

    return MaterialApp(
      title: AppMeta.shortTitle,
      debugShowCheckedModeBanner: false,
      locale: const Locale('fa', 'IR'),
      supportedLocales: const [
        Locale('fa', 'IR'),
        Locale('en', 'US'),
      ],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: palette.background,
        colorScheme: ColorScheme.dark(
          primary: palette.accent,
          secondary: isLife ? AppColors.workBlue : AppColors.lifeGreen,
          surface: palette.surface,
          error: Colors.redAccent,
        ),
        textTheme: baseTextTheme.apply(
          bodyColor: AppColors.textPrimary,
          displayColor: AppColors.textPrimary,
        ),
        cardTheme: CardThemeData(
          color: palette.surface,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: palette.border, width: 1),
          ),
        ),
      ),
      home: const AppShell(),
    );
  }
}
