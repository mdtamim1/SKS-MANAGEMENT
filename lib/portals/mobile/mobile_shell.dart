import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/auth/auth_models.dart';
import '../../core/sync/sync_status.dart';
import '../../core/theme/sks_tokens.dart';
import '../../core/update/app_update_models.dart';
import '../../core/update/app_update_service.dart';
import '../../features/unified_ledger/domain/unified_models.dart';
import '../../features/unified_ledger/presentation/unified_providers.dart';
import '../../features/unified_ledger/presentation/views/bills_expenses_view.dart';
import '../../features/unified_ledger/presentation/views/dashboard_view.dart';
import '../../features/unified_ledger/presentation/views/monthly_audit_view.dart';
import '../../features/unified_ledger/presentation/views/owners_view.dart';
import '../../features/unified_ledger/presentation/views/workforce_ledger_view.dart';
import '../../features/unified_ledger/presentation/views/works_ledger_view.dart';
import '../../features/unified_ledger/presentation/widgets/unified_dialogs.dart';
import '../../l10n/app_localizations.dart';
import '../../shared/widgets/sks_logo.dart';
import 'mobile_update_sheet.dart';
import 'premium_bottom_nav.dart';

/// Android-only premium app shell.
///
/// The web build keeps using `UnifiedMainShell` (unchanged). This shell reuses
/// the exact same ledger views, providers, realtime sync and 1st-of-month
/// payroll trigger — only the navigation chrome & animations differ.
class MobileMainShell extends ConsumerStatefulWidget {
  const MobileMainShell({super.key, required this.auth});

  final AuthAuthenticated? auth;

  @override
  ConsumerState<MobileMainShell> createState() => _MobileMainShellState();
}

class _MobileMainShellState extends ConsumerState<MobileMainShell>
    with SingleTickerProviderStateMixin {
  // 0: Dashboard, 1: Owner, 2: Manager, 3: Staff, 4: Work's,
  // 5: Bill & Expenses, 6: Monthly Audit (same indices as the web shell).
  int _selectedIdx = 0;
  bool _quickOpen = false;

  bool get _isGuest =>
      widget.auth == null || ref.read(isReadOnlyGuestProvider);

  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..forward();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (widget.auth != null) {
        _runAuto1stPayroll();
      }
      _checkStartupUpdate();
    });
  }

  Future<void> _checkStartupUpdate() async {
    final ctrl = ref.read(appUpdateControllerProvider.notifier);
    if (!ctrl.isSupported || ctrl.hasAutoPrompted) return;
    ctrl.markAutoPrompted();
    final release = await ctrl.checkForUpdate(silent: true);
    if (release != null && !release.isMandatory && mounted) {
      await showAndroidUpdateSheet(context);
    }
  }

  @override
  void dispose() {
    _intro.dispose();
    super.dispose();
  }

  Future<void> _runAuto1stPayroll() async {
    if (_isGuest) return;
    try {
      final count = await ref
          .read(unifiedRepositoryProvider)
          .ensureCurrentMonthPayroll();
      if (count > 0 && mounted) {
        invalidateAllUnifiedProviders(ref.invalidate);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '1st-of-month salaries added to pending due ($count updated).',
            ),
          ),
        );
      }
    } catch (_) {
      // Safe no-op in mocked widget tests or offline startup
    }
  }

  void _goTo(int idx) {
    if (idx == _selectedIdx) return;
    HapticFeedback.selectionClick();
    setState(() => _selectedIdx = idx);
  }

  int get _navSlot => switch (_selectedIdx) {
        0 => 0,
        1 => 1,
        4 => 2,
        _ => 3,
      };

  Animation<double> _interval(double begin, double end) => CurvedAnimation(
        parent: _intro,
        curve: Interval(begin, end, curve: Curves.easeOutCubic),
      );

  String _titleFor(AppLocalizations l10n, int idx) => switch (idx) {
        0 => l10n.navOverview,
        1 => l10n.navOwners,
        2 => l10n.navManagers,
        3 => l10n.navStaff,
        4 => l10n.navWorkIncome,
        5 => l10n.navWorkExpenses,
        _ => l10n.navAudit,
      };

  Widget _buildBody() => switch (_selectedIdx) {
        0 => DashboardView(onNavigate: _goTo),
        1 => const OwnersView(),
        2 => const WorkforceLedgerView(roleType: 'manager'),
        3 => const WorkforceLedgerView(roleType: 'staff'),
        4 => const WorksLedgerView(),
        5 => const BillsExpensesView(),
        _ => const MonthlyAuditView(),
      };

  @override
  Widget build(BuildContext context) {
    // Keeps millisecond realtime sync identical to the web shell.
    ref.watch(unifiedRealtimeCoordinatorProvider);
    final isGuest = widget.auth == null || ref.watch(isReadOnlyGuestProvider);
    final profileName = widget.auth?.profile.fullName ?? 'Guest Viewer';

    final l10n = AppLocalizations.of(context)!;
    final p = SksPalette.of(context);
    final isBn = Localizations.localeOf(context).languageCode == 'bn';

    final mgrList = ref.watch(staffSummariesProvider('manager')).asData?.value ??
        const <StaffLedgerSummary>[];
    final stfList = ref.watch(staffSummariesProvider('staff')).asData?.value ??
        const <StaffLedgerSummary>[];
    final mgrPending = mgrList.where((x) => x.pendingBalancePaisa > 0).length;
    final stfPending = stfList.where((x) => x.pendingBalancePaisa > 0).length;

    final navItems = [
      PremiumNavItem(
        icon: Icons.space_dashboard_outlined,
        activeIcon: Icons.space_dashboard_rounded,
        label: l10n.navOverview,
      ),
      PremiumNavItem(
        icon: Icons.account_balance_outlined,
        activeIcon: Icons.account_balance_rounded,
        label: l10n.navOwners,
      ),
      PremiumNavItem(
        icon: Icons.work_outline_rounded,
        activeIcon: Icons.work_rounded,
        label: l10n.navWorkIncome,
      ),
      PremiumNavItem(
        icon: Icons.grid_view_outlined,
        activeIcon: Icons.grid_view_rounded,
        label: isBn ? 'আরও' : 'More',
        badge: mgrPending + stfPending,
      ),
    ];

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: const Color(0x00000000),
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: p.surface,
        systemNavigationBarIconBrightness:
            p.isDark ? Brightness.light : Brightness.dark,
      ),
      child: PopScope(
        canPop: _selectedIdx == 0,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _goTo(0);
        },
        child: Scaffold(
          backgroundColor: p.paper,
          body: Column(
            children: [
              FadeTransition(
                opacity: _interval(0.0, 0.6),
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, -0.35),
                    end: Offset.zero,
                  ).animate(_interval(0.0, 0.6)),
                  child: _MobileHeader(
                    title: _titleFor(l10n, _selectedIdx),
                    initials: isGuest ? 'G' : _initials(profileName),
                    isGuest: isGuest,
                    isDark: p.isDark,
                    isBn: isBn,
                    onThemeToggle: () {
                      HapticFeedback.lightImpact();
                      ref.read(themeModeProvider.notifier).toggle();
                    },
                    onAvatarTap: () =>
                        _showMoreSheet(mgrPending: mgrPending, stfPending: stfPending),
                  ),
                ),
              ),
              Expanded(
                child: FadeTransition(
                  opacity: _interval(0.3, 1.0),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 380),
                    reverseDuration: const Duration(milliseconds: 180),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    layoutBuilder: (current, previous) => Stack(
                      alignment: Alignment.topCenter,
                      children: [...previous, ?current],
                    ),
                    transitionBuilder: (child, anim) => FadeTransition(
                      opacity: anim,
                      child: SlideTransition(
                        position: Tween<Offset>(
                          begin: const Offset(0, 0.03),
                          end: Offset.zero,
                        ).animate(anim),
                        child: ScaleTransition(
                          scale: Tween<double>(begin: 0.985, end: 1.0)
                              .animate(anim),
                          child: child,
                        ),
                      ),
                    ),
                    child: KeyedSubtree(
                      key: ValueKey<int>(_selectedIdx),
                      child: _buildBody(),
                    ),
                  ),
                ),
              ),
            ],
          ),
          bottomNavigationBar: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 1),
              end: Offset.zero,
            ).animate(_interval(0.2, 0.85)),
            child: PremiumBottomNav(
              items: navItems,
              selectedIndex: _navSlot,
              centerOpen: _quickOpen,
              showCenterAction: !isGuest,
              onCenterTap: isGuest ? () {} : _showQuickActions,
              onSelect: (slot) {
                switch (slot) {
                  case 0:
                    _goTo(0);
                  case 1:
                    _goTo(1);
                  case 2:
                    _goTo(4);
                  default:
                    _showMoreSheet(
                      mgrPending: mgrPending,
                      stfPending: stfPending,
                    );
                }
              },
            ),
          ),
        ),
      ),
    );
  }

  static String _initials(String name) {
    final parts =
        name.trim().split(RegExp(r'\s+')).where((s) => s.isNotEmpty).toList();
    if (parts.isEmpty) return 'S';
    if (parts.length == 1) return parts.first.characters.first.toUpperCase();
    return (parts.first.characters.first + parts.last.characters.first)
        .toUpperCase();
  }

  // ───────────────────────── Quick Add (+) sheet ─────────────────────────

  Future<void> _showQuickActions() async {
    if (_isGuest) return;
    HapticFeedback.mediumImpact();
    final isBn = Localizations.localeOf(context).languageCode == 'bn';
    setState(() => _quickOpen = true);

    final actions = <_QuickAction>[
      _QuickAction('work', Icons.work_rounded, isBn ? 'নতুন কাজ' : 'New Work',
          const Color(0xFF9A7B3F)),
      _QuickAction('owner', Icons.account_balance_rounded,
          isBn ? 'ওনার যোগ' : 'Add Owner', const Color(0xFF1B314B)),
      _QuickAction('bill', Icons.bolt_rounded, isBn ? 'বিল যোগ' : 'Add Bill',
          const Color(0xFF9A6316)),
      _QuickAction('expense', Icons.shopping_bag_rounded,
          isBn ? 'খরচ যোগ' : 'Add Expense', const Color(0xFFA23B32)),
      _QuickAction('staff', Icons.badge_rounded,
          isBn ? 'স্টাফ যোগ' : 'Add Staff', const Color(0xFF1F6F4A)),
      _QuickAction('manager', Icons.engineering_rounded,
          isBn ? 'ম্যানেজার যোগ' : 'Add Manager', const Color(0xFF4C6B8A)),
    ];

    final picked = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      backgroundColor: const Color(0x00000000),
      builder: (sheetCtx) => _SheetFrame(
        title: isBn ? 'দ্রুত যোগ করুন' : 'Quick Add',
        subtitle: isBn
            ? 'যেকোনো এন্ট্রি এক ট্যাপে'
            : 'Create any ledger entry in one tap',
        child: GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 0.95,
          children: [
            for (var i = 0; i < actions.length; i++)
              _Staggered(
                index: i,
                child: _QuickActionTile(
                  action: actions[i],
                  onTap: () => Navigator.of(sheetCtx).pop(actions[i].id),
                ),
              ),
          ],
        ),
      ),
    );

    if (!mounted) return;
    setState(() => _quickOpen = false);
    if (picked == null) return;

    final owners = ref.read(ownerSummariesProvider).asData?.value ??
        const <OwnerLedgerSummary>[];
    switch (picked) {
      case 'work':
        await showCreateWorkDialog(context, ref, owners: owners);
      case 'owner':
        await showAddOwnerDialog(context, ref);
      case 'bill':
        await showAddBillExpenseDialog(
          context,
          ref,
          initialSector: 'bill',
          owners: owners,
        );
      case 'expense':
        await showAddBillExpenseDialog(
          context,
          ref,
          initialSector: 'expense',
          owners: owners,
        );
      case 'staff':
        await showAddStaffDialog(context, ref, roleType: 'staff');
      case 'manager':
        await showAddStaffDialog(context, ref, roleType: 'manager');
    }
  }

  // ───────────────────────── More / Profile sheet ─────────────────────────

  Future<void> _showMoreSheet({
    required int mgrPending,
    required int stfPending,
  }) async {
    HapticFeedback.selectionClick();
    final l10n = AppLocalizations.of(context)!;
    final isBn = Localizations.localeOf(context).languageCode == 'bn';
    final profile = widget.auth?.profile;
    final isGuest = _isGuest;

    final modules = <(int, IconData, String, int, Color)>[
      (2, Icons.engineering_rounded, l10n.navManagers, mgrPending,
          const Color(0xFF4C6B8A)),
      (3, Icons.badge_rounded, l10n.navStaff, stfPending,
          const Color(0xFF1F6F4A)),
      (5, Icons.receipt_long_rounded, l10n.navWorkExpenses, 0,
          const Color(0xFF9A6316)),
      (6, Icons.assessment_rounded, l10n.navAudit, 0,
          const Color(0xFF1B314B)),
    ];

    final picked = await showModalBottomSheet<int>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: const Color(0x00000000),
      builder: (sheetCtx) => Consumer(
        builder: (ctx, sheetRef, _) {
          final sp = SksPalette.of(ctx);
          return _SheetFrame(
            title: isBn ? 'আরও মডিউল' : 'More',
            subtitle: isBn
                ? 'টিম, বিল, অডিট ও সেটিংস'
                : 'Team, bills, audit & preferences',
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Staggered(
                  index: 0,
                  child: _ProfileCard(
                    initials: isGuest ? 'G' : _initials(profile!.fullName),
                    name: profile?.fullName ??
                        (isBn ? 'গেস্ট ভিউয়ার' : 'Guest Viewer'),
                    email: profile?.email ??
                        (isBn
                            ? 'শুধুমাত্র দেখার অ্যাক্সেস • কোনো পরিবর্তন নয়'
                            : 'Read-only view access • No edits allowed'),
                    meta: isGuest
                        ? 'VIEW ONLY'
                        : '${widget.auth!.session.slot.dbValue.toUpperCase()} • 2FA',
                  ),
                ),
                const SizedBox(height: 14),
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 2.15,
                  children: [
                    for (var i = 0; i < modules.length; i++)
                      _Staggered(
                        index: i + 1,
                        child: _ModuleTile(
                          icon: modules[i].$2,
                          label: modules[i].$3,
                          badge: modules[i].$4,
                          tint: modules[i].$5,
                          selected: _selectedIdx == modules[i].$1,
                          onTap: () =>
                              Navigator.of(sheetCtx).pop(modules[i].$1),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                _Staggered(
                  index: 5,
                  child: Container(
                    decoration: BoxDecoration(
                      color: sp.surfaceAlt,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      children: [
                        _PrefRow(
                          icon: sp.isDark
                              ? Icons.dark_mode_rounded
                              : Icons.light_mode_rounded,
                          label: isBn ? 'ডার্ক মোড' : 'Dark Mode',
                          trailing: Switch(
                            value: sp.isDark,
                            activeThumbColor: sp.brass,
                            onChanged: (_) {
                              HapticFeedback.lightImpact();
                              sheetRef
                                  .read(themeModeProvider.notifier)
                                  .toggle();
                            },
                          ),
                        ),
                        Divider(height: 1, color: sp.border),
                        _PrefRow(
                          icon: Icons.translate_rounded,
                          label: isBn ? 'ভাষা' : 'Language',
                          trailing: _LangPill(
                            isBn: Localizations.localeOf(ctx).languageCode ==
                                'bn',
                            onTap: () {
                              HapticFeedback.selectionClick();
                              sheetRef.read(localeProvider.notifier).toggle();
                            },
                          ),
                        ),
                        Divider(height: 1, color: sp.border),
                        _PrefRow(
                          icon: Icons.system_update_rounded,
                          label: isBn ? 'অ্যাপ আপডেট চেক' : 'Check App Updates',
                          trailing: Consumer(
                            builder: (c, r, _) {
                              final up = r.watch(appUpdateControllerProvider);
                              if (up.phase == AppUpdatePhase.available &&
                                  up.availableRelease != null) {
                                return Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: sp.positiveBg,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    'v${up.availableRelease!.versionName}',
                                    style: TextStyle(
                                      color: sp.positive,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                );
                              }
                              return Text(
                                up.installed != null
                                    ? 'v${up.installed!.versionName}'
                                    : 'v1.0.0',
                                style: TextStyle(
                                  color: sp.textMuted,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              );
                            },
                          ),
                          onTap: () => Navigator.of(sheetCtx).pop(-2),
                        ),
                        Divider(height: 1, color: sp.border),
                        _PrefRow(
                          icon: isGuest
                              ? Icons.login_rounded
                              : Icons.logout_rounded,
                          label: isGuest
                              ? (isBn ? 'সাইন ইন / গেস্ট বন্ধ' : 'Exit Guest / Sign In')
                              : l10n.signOutAction,
                          danger: !isGuest,
                          onTap: () => Navigator.of(sheetCtx).pop(-1),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );

    if (!mounted || picked == null) return;
    if (picked == -2) {
      await _handleManualUpdateCheck();
      return;
    }
    if (picked == -1) {
      await _confirmSignOut();
      return;
    }
    _goTo(picked);
  }

  Future<void> _handleManualUpdateCheck() async {
    final isBn = Localizations.localeOf(context).languageCode == 'bn';
    final ctrl = ref.read(appUpdateControllerProvider.notifier);
    final release = await ctrl.checkForUpdate(silent: false);
    if (!mounted) return;
    if (release != null) {
      await showAndroidUpdateSheet(context);
      return;
    }
    final state = ref.read(appUpdateControllerProvider);
    if (state.phase == AppUpdatePhase.error && state.errorMessage != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(state.errorMessage!)),
      );
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          isBn
              ? 'আপনার অ্যাপ সর্বশেষ ভার্সনে আপডেট আছে।'
              : 'Your app is already up to date.',
        ),
      ),
    );
  }

  Future<void> _confirmSignOut() async {
    final l10n = AppLocalizations.of(context)!;
    final isBn = Localizations.localeOf(context).languageCode == 'bn';
    if (_isGuest) {
      await ref.read(authControllerProvider.notifier).signOut();
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.signOutAction),
        content: Text(
          isBn
              ? 'আপনি কি এই ডিভাইস থেকে লগআউট করতে চান?'
              : 'Sign out from this device?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(isBn ? 'বাতিল' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.signOutAction),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      await ref.read(authControllerProvider.notifier).signOut();
    }
  }
}

// ───────────────────────────── Header ─────────────────────────────

class _MobileHeader extends StatelessWidget {
  const _MobileHeader({
    required this.title,
    required this.initials,
    required this.isGuest,
    required this.isDark,
    required this.isBn,
    required this.onThemeToggle,
    required this.onAvatarTap,
  });

  final String title;
  final String initials;
  final bool isGuest;
  final bool isDark;
  final bool isBn;
  final VoidCallback onThemeToggle;
  final VoidCallback onAvatarTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF0B1320), Color(0xFF152A4B)],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
        boxShadow: [
          BoxShadow(
            color: Color(0x330B1320),
            blurRadius: 18,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(24)),
        child: Stack(
          children: [
            // Decorative brass orbs for depth.
            Positioned(
              top: -60,
              right: -40,
              child: Container(
                width: 170,
                height: 170,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      SksColors.brassDark.withValues(alpha: 0.22),
                      SksColors.brassDark.withValues(alpha: 0.0),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: -50,
              left: -30,
              child: Container(
                width: 120,
                height: 120,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [Color(0x264C6B8A), Color(0x004C6B8A)],
                  ),
                ),
              ),
            ),
            SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 12, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const SksLogo(
                          size: 30,
                          variant: SksLogoVariant.reversed,
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'SKS MANAGEMENT',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Color(0xFFFFFFFF),
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.5,
                                ),
                              ),
                              Text(
                                'BUSINESS LEDGER',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: SksColors.brassDark,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                        _LiveSyncChip(isBn: isBn),
                        const SizedBox(width: 6),
                        _GlassIconButton(
                          tooltip: isDark ? 'Light Mode' : 'Dark Mode',
                          onTap: onThemeToggle,
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 350),
                            transitionBuilder: (child, anim) =>
                                RotationTransition(
                              turns: Tween<double>(begin: 0.6, end: 1)
                                  .animate(anim),
                              child: FadeTransition(
                                opacity: anim,
                                child: child,
                              ),
                            ),
                            child: Icon(
                              isDark
                                  ? Icons.light_mode_rounded
                                  : Icons.dark_mode_rounded,
                              key: ValueKey<bool>(isDark),
                              size: 18,
                              color: const Color(0xFFFFFFFF),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        GestureDetector(
                          onTap: onAvatarTap,
                          child: Container(
                            width: 36,
                            height: 36,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: const LinearGradient(
                                colors: [Color(0xFFE2C27E), Color(0xFF9A7B3F)],
                              ),
                              border: Border.all(
                                color: const Color(0x55FFFFFF),
                                width: 1.5,
                              ),
                            ),
                            child: Text(
                              initials,
                              style: const TextStyle(
                                color: SksColors.inkNavy,
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Container(
                          width: 4,
                          height: 24,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(4),
                            gradient: const LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Color(0xFFE2C27E), Color(0xFF9A7B3F)],
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 320),
                            transitionBuilder: (child, anim) => FadeTransition(
                              opacity: anim,
                              child: SlideTransition(
                                position: Tween<Offset>(
                                  begin: const Offset(0.08, 0),
                                  end: Offset.zero,
                                ).animate(anim),
                                child: child,
                              ),
                            ),
                            layoutBuilder: (current, previous) => Stack(
                              alignment: Alignment.centerLeft,
                              children: [...previous, ?current],
                            ),
                            child: Text(
                              title,
                              key: ValueKey<String>(title),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Color(0xFFFFFFFF),
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.2,
                              ),
                            ),
                          ),
                        ),
                        if (isGuest) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: SksColors.brassDark.withValues(alpha: 0.22),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: SksColors.brassDark.withValues(alpha: 0.65),
                              ),
                            ),
                            child: Text(
                              isBn ? 'শুধু ভিউ' : 'VIEW ONLY',
                              style: const TextStyle(
                                color: SksColors.brassDark,
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GlassIconButton extends StatelessWidget {
  const _GlassIconButton({
    required this.child,
    required this.onTap,
    required this.tooltip,
  });

  final Widget child;
  final VoidCallback onTap;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: const Color(0x1FFFFFFF),
        shape: const CircleBorder(
          side: BorderSide(color: Color(0x26FFFFFF)),
        ),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(width: 36, height: 36, child: Center(child: child)),
        ),
      ),
    );
  }
}

/// Compact live-sync chip with a pulsing status dot.
class _LiveSyncChip extends ConsumerStatefulWidget {
  const _LiveSyncChip({required this.isBn});

  final bool isBn;

  @override
  ConsumerState<_LiveSyncChip> createState() => _LiveSyncChipState();
}

class _LiveSyncChipState extends ConsumerState<_LiveSyncChip>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void initState() {
    super.initState();
    _syncPulse(ref.read(syncStatusProvider));
  }

  void _syncPulse(SyncHealth status) {
    if (status == SyncHealth.liveSynced) {
      if (!_pulse.isAnimating) _pulse.repeat();
    } else if (_pulse.isAnimating) {
      _pulse.stop();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<SyncHealth>(syncStatusProvider, (_, next) => _syncPulse(next));
    final status = ref.watch(syncStatusProvider);
    final (label, color) = switch (status) {
      SyncHealth.liveSynced => (
          widget.isBn ? 'লাইভ' : 'Live',
          const Color(0xFF45C18A),
        ),
      SyncHealth.syncing => (
          widget.isBn ? 'সিংক' : 'Sync',
          const Color(0xFFF0B347),
        ),
      SyncHealth.offline => (
          widget.isBn ? 'অফলাইন' : 'Offline',
          const Color(0xFF8C9AB0),
        ),
    };

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 10,
            height: 10,
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (status == SyncHealth.liveSynced)
                  AnimatedBuilder(
                    animation: _pulse,
                    builder: (context, _) => Container(
                      width: 6 + 6 * _pulse.value,
                      height: 6 + 6 * _pulse.value,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: color.withValues(alpha: (1 - _pulse.value) * 0.5),
                      ),
                    ),
                  ),
                Container(
                  width: 6,
                  height: 6,
                  decoration:
                      BoxDecoration(shape: BoxShape.circle, color: color),
                ),
              ],
            ),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

// ───────────────────────────── Sheets ─────────────────────────────

class _SheetFrame extends StatelessWidget {
  const _SheetFrame({
    required this.title,
    required this.subtitle,
    required this.child,
  });

  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = SksPalette.of(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(10, 0, 10, 10),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: p.border.withValues(alpha: 0.6)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x40000000),
            blurRadius: 30,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4.5,
                  decoration: BoxDecoration(
                    color: p.border,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                title,
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(color: p.textMuted, fontSize: 12.5),
              ),
              const SizedBox(height: 16),
              child,
            ],
          ),
        ),
      ),
    );
  }
}

/// Staggered fade + rise entrance for sheet content.
class _Staggered extends StatelessWidget {
  const _Staggered({required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 320 + index * 60),
      curve: Curves.easeOutCubic,
      builder: (context, v, c) => Opacity(
        opacity: v,
        child: Transform.translate(
          offset: Offset(0, (1 - v) * 18),
          child: c,
        ),
      ),
      child: child,
    );
  }
}

class _QuickAction {
  const _QuickAction(this.id, this.icon, this.label, this.color);

  final String id;
  final IconData icon;
  final String label;
  final Color color;
}

class _QuickActionTile extends StatelessWidget {
  const _QuickActionTile({required this.action, required this.onTap});

  final _QuickAction action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = SksPalette.of(context);
    final tint = p.isDark
        ? Color.lerp(action.color, const Color(0xFFFFFFFF), 0.35)!
        : action.color;
    return Material(
      color: p.surfaceAlt,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(15),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      tint.withValues(alpha: 0.95),
                      tint.withValues(alpha: 0.7),
                    ],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: tint.withValues(alpha: 0.35),
                      blurRadius: 12,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: Icon(action.icon, color: const Color(0xFFFFFFFF), size: 22),
              ),
              const SizedBox(height: 9),
              Text(
                action.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({
    required this.initials,
    required this.name,
    required this.email,
    required this.meta,
  });

  final String initials;
  final String name;
  final String email;
  final String meta;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF0B1320), Color(0xFF1B314B)],
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: [Color(0xFFE2C27E), Color(0xFF9A7B3F)],
              ),
            ),
            child: Text(
              initials,
              style: const TextStyle(
                color: SksColors.inkNavy,
                fontWeight: FontWeight.w800,
                fontSize: 16,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFFFFFFFF),
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  email,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: SksColors.textSecondaryDark,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: SksColors.brassDark.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: SksColors.brassDark.withValues(alpha: 0.5),
              ),
            ),
            child: Text(
              meta,
              style: const TextStyle(
                color: SksColors.brassDark,
                fontSize: 10,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ModuleTile extends StatelessWidget {
  const _ModuleTile({
    required this.icon,
    required this.label,
    required this.badge,
    required this.tint,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final int badge;
  final Color tint;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = SksPalette.of(context);
    final t = p.isDark ? Color.lerp(tint, const Color(0xFFFFFFFF), 0.35)! : tint;
    return Material(
      color: selected ? p.brass.withValues(alpha: 0.12) : p.surfaceAlt,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? p.brass : const Color(0x00000000),
              width: 1.2,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: t.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, color: t, size: 19),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    height: 1.2,
                  ),
                ),
              ),
              if (badge > 0)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: p.negative,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '$badge',
                    style: const TextStyle(
                      color: Color(0xFFFFFFFF),
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PrefRow extends StatelessWidget {
  const _PrefRow({
    required this.icon,
    required this.label,
    this.trailing,
    this.onTap,
    this.danger = false,
  });

  final IconData icon;
  final String label;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final p = SksPalette.of(context);
    final color = danger ? p.negative : p.textPrimary;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        child: SizedBox(
          height: 44,
          child: Row(
            children: [
              Icon(icon, size: 20, color: danger ? p.negative : p.brass),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    color: color,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              trailing ??
                  Icon(Icons.chevron_right_rounded, color: p.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}

class _LangPill extends StatelessWidget {
  const _LangPill({required this.isBn, required this.onTap});

  final bool isBn;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = SksPalette.of(context);
    Widget seg(String text, bool active) => AnimatedContainer(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: active ? p.brass : const Color(0x00000000),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            text,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: active ? const Color(0xFFFFFFFF) : p.textMuted,
            ),
          ),
        );

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: p.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [seg('EN', !isBn), seg('বাং', isBn)],
        ),
      ),
    );
  }
}
