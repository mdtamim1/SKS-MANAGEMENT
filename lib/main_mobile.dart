import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/auth/auth_controller.dart';
import 'core/config/app_config.dart';
import 'core/routing/mobile_router.dart';
import 'core/sync/sync_status.dart';
import 'core/theme/sks_theme.dart';
import 'core/update/app_update_service.dart';
import 'features/ledger/presentation/ledger_providers.dart';
import 'features/unified_ledger/presentation/unified_providers.dart';
import 'l10n/app_localizations.dart';
import 'portals/mobile/mobile_update_sheet.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: AppConfig.supabaseUrl,
    publishableKey: AppConfig.supabasePublishableKey,
  );
  runApp(const ProviderScope(child: SksMobileApp()));
}

class SksMobileApp extends ConsumerStatefulWidget {
  const SksMobileApp({super.key});

  @override
  ConsumerState<SksMobileApp> createState() => _SksMobileAppState();
}

class _SksMobileAppState extends ConsumerState<SksMobileApp>
    with WidgetsBindingObserver {
  bool _initialGateTimedOut = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Future.microtask(_runInitialMandatoryCheck);
  }

  Future<void> _runInitialMandatoryCheck() async {
    final ctrl = ref.read(appUpdateControllerProvider.notifier);
    if (!ctrl.isSupported) return;
    Future.delayed(const Duration(milliseconds: 2600), () {
      if (mounted && !_initialGateTimedOut) {
        setState(() => _initialGateTimedOut = true);
      }
    });
    await ctrl.checkForUpdate(silent: true);
    if (mounted && !_initialGateTimedOut) {
      setState(() => _initialGateTimedOut = true);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(appUpdateControllerProvider.notifier).checkForUpdate(silent: true);
      ref.read(authControllerProvider.notifier).verifySessionOnResume();
      if (ref.read(activeSessionKeyProvider) != null) {
        invalidateAllUnifiedProviders(ref.invalidate);
        if (ref.read(syncStatusProvider) == SyncHealth.offline) {
          ref.invalidate(unifiedRealtimeCoordinatorProvider);
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<String?>(activeSessionKeyProvider, (prev, next) {
      if (prev != next) {
        invalidateAllLedgerProviders(ref.invalidate);
        invalidateAllUnifiedProviders(ref.invalidate);
      }
    });
    final router = ref.watch(mobileRouterProvider);
    final locale = ref.watch(localeProvider);
    final themeMode = ref.watch(themeModeProvider);
    final updateState = ref.watch(appUpdateControllerProvider);
    final updaterSupported =
        ref.read(appUpdateControllerProvider.notifier).isSupported;

    return MaterialApp.router(
      title: 'SKS MANAGEMENT',
      debugShowCheckedModeBanner: false,
      theme: SksTheme.light(),
      darkTheme: SksTheme.dark(),
      themeMode: themeMode,
      locale: locale,
      supportedLocales: const [Locale('en'), Locale('bn')],
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      routerConfig: router,
      builder: (context, child) {
        if (!updaterSupported) return child ?? const SizedBox.shrink();
        if (updateState.isMandatoryLocked) {
          return const MandatoryUpdateBlockingScreen();
        }
        if (!updateState.startupCheckDone && !_initialGateTimedOut) {
          return const StartupUpdateCheckingScreen();
        }
        return child ?? const SizedBox.shrink();
      },
    );
  }
}
