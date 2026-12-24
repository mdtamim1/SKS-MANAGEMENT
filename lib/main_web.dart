import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/auth/auth_controller.dart';
import 'core/config/app_config.dart';
import 'core/routing/web_router.dart';
import 'core/sync/sync_status.dart';
import 'core/theme/sks_theme.dart';
import 'features/ledger/presentation/ledger_providers.dart';
import 'features/unified_ledger/presentation/unified_providers.dart';
import 'l10n/app_localizations.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  usePathUrlStrategy();
  await Supabase.initialize(
    url: AppConfig.supabaseUrl,
    publishableKey: AppConfig.supabasePublishableKey,
  );
  runApp(const ProviderScope(child: SksWebApp()));
}

class SksWebApp extends ConsumerStatefulWidget {
  const SksWebApp({super.key});

  @override
  ConsumerState<SksWebApp> createState() => _SksWebAppState();
}

class _SksWebAppState extends ConsumerState<SksWebApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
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
    final router = ref.watch(webRouterProvider);
    final locale = ref.watch(localeProvider);
    final themeMode = ref.watch(themeModeProvider);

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
    );
  }
}
