import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/auth/auth_models.dart';
import '../../core/money/money.dart';
import '../../core/theme/sks_tokens.dart';
import '../../features/ledger/data/csv_export_stub.dart'
    if (dart.library.js_interop) '../../features/ledger/data/csv_export_web.dart';
import '../../features/ledger/presentation/ledger_providers.dart';
import '../../features/notifications/presentation/views/delivery_monitor_view.dart';
import '../../features/notifications/presentation/views/notifications_inbox_view.dart';
import '../../features/workforce/presentation/views/approvals_and_audit_view.dart';
import '../../l10n/app_localizations.dart';
import '../../shared/widgets/sks_logo.dart';
import '../../shared/widgets/sync_status_pill.dart';
import '../data/admin_repository.dart';

final adminRepositoryProvider = Provider<AdminRepository>(
  (ref) => AdminRepository(ref.watch(supabaseClientProvider)),
);

class AdminControlCenter extends ConsumerStatefulWidget {
  const AdminControlCenter({super.key, required this.auth});
  final AuthAuthenticated auth;

  @override
  ConsumerState<AdminControlCenter> createState() => _AdminControlCenterState();
}

class _AdminControlCenterState extends ConsumerState<AdminControlCenter> {
  int _tab = 0;
  bool _loading = true;
  String? _error;
  List<UserProfile> _users = const [];
  List<Map<String, dynamic>> _sessions = const [];

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final repo = ref.read(adminRepositoryProvider);
    try {
      final results = await Future.wait([
        repo.listUsers(),
        repo.listDeviceSessions(),
      ]);
      if (mounted) {
        setState(() {
          _users = results[0] as List<UserProfile>;
          _sessions = results[1] as List<Map<String, dynamic>>;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  Future<void> _openCreateUserDialog() async {
    final emailCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    final codeCtrl = TextEditingController();
    final desigCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final nidCtrl = TextEditingController();
    final rateCtrl = TextEditingController();
    var role = AppRole.staff;
    String? dialogError;

    final created = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Provision New User'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<AppRole>(
                    initialValue: role,
                    decoration: const InputDecoration(labelText: 'Role / Portal'),
                    items: AppRole.values
                        .map(
                          (r) => DropdownMenuItem(
                            value: r,
                            child: Text(r.dbValue.toUpperCase()),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setDialogState(() => role = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: codeCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Staff / Partner Code (e.g. OWN-001, STF-001)',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(labelText: 'Full Name'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: emailCtrl,
                    decoration: const InputDecoration(labelText: 'Work Email (Gmail)'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: passCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Initial Password (min 8 chars)',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: desigCtrl,
                    decoration: const InputDecoration(labelText: 'Designation'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: phoneCtrl,
                    decoration: const InputDecoration(labelText: 'Phone Number'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: nidCtrl,
                    decoration: const InputDecoration(
                      labelText: 'NID / National ID (Optional)',
                    ),
                  ),
                  if (role == AppRole.staff || role == AppRole.manager) ...[
                    const SizedBox(height: 10),
                    TextField(
                      controller: rateCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Monthly Salary Rate (৳ BDT)',
                      ),
                    ),
                  ],
                  if (dialogError != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      dialogError!,
                      style: const TextStyle(color: SksColors.negative, fontSize: 12),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                try {
                  final ratePaisa = rateCtrl.text.trim().isEmpty
                      ? null
                      : Money.parse(rateCtrl.text).paisa;
                  await ref.read(adminRepositoryProvider).createUser(
                        email: emailCtrl.text,
                        password: passCtrl.text,
                        fullName: nameCtrl.text,
                        staffCode: codeCtrl.text,
                        role: role,
                        designation: desigCtrl.text.trim().isEmpty
                            ? null
                            : desigCtrl.text.trim(),
                        phone: phoneCtrl.text.trim().isEmpty
                            ? null
                            : phoneCtrl.text.trim(),
                        nidNumber: nidCtrl.text.trim().isEmpty
                            ? null
                            : nidCtrl.text.trim(),
                        monthlyRatePaisa: ratePaisa,
                      );
                  if (ctx.mounted) Navigator.of(ctx).pop(true);
                } catch (e) {
                  setDialogState(() => dialogError = e.toString());
                }
              },
              child: const Text('Create Account'),
            ),
          ],
        ),
      ),
    );

    emailCtrl.dispose();
    passCtrl.dispose();
    nameCtrl.dispose();
    codeCtrl.dispose();
    desigCtrl.dispose();
    phoneCtrl.dispose();
    nidCtrl.dispose();
    rateCtrl.dispose();

    if (created == true) {
      await _refresh();
    }
  }

  Future<void> _resetPasswordDialog(UserProfile user) async {
    final passCtrl = TextEditingController();
    final reasonCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Reset Password: ${user.fullName}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: passCtrl,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'New Password (min 8 chars)',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: reasonCtrl,
              decoration: const InputDecoration(labelText: 'Audit Reason'),
            ),
          ],
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              await ref.read(adminRepositoryProvider).resetPassword(
                    targetUserId: user.id,
                    newPassword: passCtrl.text,
                    reason: reasonCtrl.text.trim().isEmpty
                        ? 'Admin password reset'
                        : reasonCtrl.text.trim(),
                  );
              if (ctx.mounted) Navigator.of(ctx).pop(true);
            },
            child: const Text('Update Password'),
          ),
        ],
      ),
    );
    passCtrl.dispose();
    reasonCtrl.dispose();
    if (ok == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Password updated for ${user.email}')),
      );
      await _refresh();
    }
  }

  Future<void> _exportBackup() async {
    try {
      final snapshot =
          await ref.read(adminRepositoryProvider).exportBackupSnapshot();
      final pretty = const JsonEncoder.withIndent('  ').convert(snapshot);
      final stamp = DateTime.now()
          .toIso8601String()
          .replaceAll(':', '-')
          .split('.')
          .first;
      await downloadJsonFile('sks_backup_$stamp.json', pretty);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Backup exported (${snapshot['backup_id'] ?? 'ok'}).',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Backup export failed: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(ledgerRealtimeSyncProvider);

    final l10n = AppLocalizations.of(context)!;
    final sections = [
      (Icons.people_outline, l10n.navUsers),
      (Icons.devices_outlined, l10n.navSessions),
      (Icons.fact_check_outlined, 'Approvals, Locks & Governance'),
      (Icons.mark_email_read_outlined, 'Notifications & Delivery Monitor'),
    ];

    return Scaffold(
      body: Row(
        children: [
          Container(
            width: 256,
            color: SksColors.charcoalInk,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      const SksLogo(size: 34, variant: SksLogoVariant.reversed),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l10n.appTitle,
                              style: const TextStyle(
                                color: Color(0xFFFFFFFF),
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                            const Text(
                              'SUPER ADMIN',
                              style: TextStyle(
                                color: SksColors.brassDark,
                                fontWeight: FontWeight.w700,
                                fontSize: 10,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(color: SksColors.borderDark, height: 1),
                for (var i = 0; i < sections.length; i++)
                  InkWell(
                    onTap: () => setState(() => _tab = i),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: _tab == i
                            ? const Color(0x1AFFFFFF)
                            : const Color(0x00000000),
                        border: Border(
                          left: BorderSide(
                            color: _tab == i
                                ? SksColors.brassDark
                                : const Color(0x00000000),
                            width: 3,
                          ),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            sections[i].$1,
                            size: 18,
                            color: _tab == i
                                ? SksColors.brassDark
                                : SksColors.textSecondaryDark,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              sections[i].$2,
                              style: TextStyle(
                                color: _tab == i
                                    ? const Color(0xFFFFFFFF)
                                    : SksColors.textSecondaryDark,
                                fontWeight: _tab == i
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: Column(
              children: [
                Container(
                  height: 60,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  decoration: const BoxDecoration(
                    color: SksColors.charcoalInk,
                    border: Border(
                      bottom: BorderSide(color: SksColors.borderDark),
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: SksColors.warning,
                          borderRadius: BorderRadius.circular(
                            SksSpacing.radiusSm,
                          ),
                        ),
                        child: Text(
                          'WEB-ONLY CONTROL CENTER • SUPER ADMIN • MFA ${widget.auth.aal.toUpperCase()} VERIFIED',
                          style: const TextStyle(
                            color: Color(0xFFFFFFFF),
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const Spacer(),
                      const SyncStatusPill(),
                      const SizedBox(width: 10),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFFFFFFFF),
                          backgroundColor: SksColors.surfaceAltDark,
                          side: const BorderSide(color: SksColors.borderDark),
                        ),
                        onPressed: _exportBackup,
                        icon: const Icon(Icons.download_outlined, size: 16),
                        label: const Text('Export Backup'),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFFFFFFFF),
                          backgroundColor: SksColors.surfaceAltDark,
                          side: const BorderSide(color: SksColors.borderDark),
                        ),
                        onPressed: _refresh,
                        child: const Text('Refresh'),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFFFFFFFF),
                          backgroundColor: SksColors.surfaceAltDark,
                          side: const BorderSide(color: SksColors.borderDark),
                        ),
                        onPressed: () =>
                            ref.read(authControllerProvider.notifier).signOut(),
                        child: Text(l10n.signOutAction),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: _loading
                      ? const Center(child: CircularProgressIndicator())
                      : _error != null
                          ? Center(
                              child: Text(
                                _error!,
                                style: const TextStyle(color: SksColors.negative),
                              ),
                            )
                          : _buildContent(l10n),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContent(AppLocalizations l10n) {
    if (_tab == 0) {
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.adminDirectoryTitle,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    Text(
                      l10n.selectPortalHint,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              FilledButton(
                onPressed: _openCreateUserDialog,
                child: Text(l10n.adminCreateUser),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Card(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columns: const [
                  DataColumn(label: Text('Code')),
                  DataColumn(label: Text('Name')),
                  DataColumn(label: Text('Email')),
                  DataColumn(label: Text('Role / Portal')),
                  DataColumn(label: Text('Status')),
                  DataColumn(label: Text('Actions')),
                ],
                rows: [
                  for (final u in _users)
                    DataRow(
                      cells: [
                        DataCell(Text(u.staffCode)),
                        DataCell(Text(u.fullName)),
                        DataCell(Text(u.email)),
                        DataCell(Text(u.role.dbValue)),
                        DataCell(
                          Text(
                            u.status.toUpperCase(),
                            style: TextStyle(
                              color: u.status == 'active'
                                  ? SksColors.positive
                                  : SksColors.negative,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        DataCell(
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              OutlinedButton(
                                onPressed: () => _resetPasswordDialog(u),
                                child: Text(l10n.adminResetPassword),
                              ),
                              const SizedBox(width: 8),
                              if (u.id != widget.auth.profile.id)
                                OutlinedButton(
                                  onPressed: () async {
                                    final nextStatus = u.status == 'active'
                                        ? 'suspended'
                                        : 'active';
                                    await ref
                                        .read(adminRepositoryProvider)
                                        .updateUser(
                                          targetUserId: u.id,
                                          status: nextStatus,
                                          reason: 'Admin toggle status',
                                        );
                                    await _refresh();
                                  },
                                  child: Text(
                                    u.status == 'active'
                                        ? l10n.adminSuspend
                                        : l10n.adminActivate,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ],
      );
    }

    if (_tab == 1) {
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(
            l10n.adminSessionsTitle,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 16),
          for (final s in _sessions) ...[
            Card(
              child: ListTile(
                title: Text(
                  '${s['profiles']['full_name']} (${s['profiles']['role']}) • ${s['device_slot']}',
                ),
                subtitle: Text(
                  '${s['device_label'] ?? ''} • active=${s['is_active']} • ${s['revoked_reason'] ?? ''}',
                ),
                trailing: s['is_active'] == true
                    ? FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: SksColors.negative,
                        ),
                        onPressed: () async {
                          await ref
                              .read(adminRepositoryProvider)
                              .forceLogoutSession(
                                sessionId: s['id'] as String,
                              );
                          await _refresh();
                        },
                        child: Text(l10n.adminForceLogout),
                      )
                    : const Text('REVOKED'),
              ),
            ),
            const SizedBox(height: 8),
          ],
        ],
      );
    }

    if (_tab == 2) {
      return ApprovalsAndAuditView(
        currentUserId: widget.auth.profile.id,
        isSuperAdmin: true,
      );
    }

    return const _AdminNotificationCenterTab();
  }
}

class _AdminNotificationCenterTab extends StatefulWidget {
  const _AdminNotificationCenterTab();

  @override
  State<_AdminNotificationCenterTab> createState() =>
      _AdminNotificationCenterTabState();
}

class _AdminNotificationCenterTabState
    extends State<_AdminNotificationCenterTab> {
  int _subTab = 0;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
          child: Align(
            alignment: Alignment.centerLeft,
            child: SegmentedButton<int>(
              segments: const [
                ButtonSegment(
                  value: 0,
                  label: Text('Delivery Queue & Retries (Email / FCM)'),
                ),
                ButtonSegment(
                  value: 1,
                  label: Text('Admin Security Inbox'),
                ),
              ],
              selected: {_subTab},
              onSelectionChanged: (s) => setState(() => _subTab = s.first),
            ),
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: _subTab == 0
              ? const DeliveryMonitorView()
              : const NotificationsInboxView(
                  canScanOverdue: true,
                  canDispatch: true,
                ),
        ),
      ],
    );
  }
}
