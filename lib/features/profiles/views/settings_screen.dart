import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/config/app_edition.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/network/connectivity_service.dart';
import '../../../core/network/supabase_config.dart';
import '../../../core/network/sync_engine.dart';
import '../../../core/utils/export_formatter.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/editorial_card.dart';
import '../../../core/widgets/member_avatar.dart';
import '../../../core/widgets/section_header.dart';
import '../../../core/widgets/status_pill.dart';
import '../../../core/widgets/talangin_button.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_theme.dart';
import '../../auth/viewmodels/auth_viewmodel.dart';
import '../../balances/viewmodels/balances_viewmodel.dart';
import '../../expenses/models/expense_models.dart';
import '../../expenses/viewmodels/expenses_viewmodel.dart';
import '../../groups/viewmodels/groups_viewmodel.dart';
import '../../groups/views/group_switcher_sheet.dart';
import '../../invitations/models/invitation_models.dart';
import '../../invitations/viewmodels/invitations_viewmodel.dart';
import '../../members/models/member_models.dart';
import '../../members/viewmodels/members_viewmodel.dart';
import '../../settlements/models/settlement_models.dart';
import '../../settlements/viewmodels/settlements_viewmodel.dart';
import '../models/profile_model.dart';
import '../viewmodels/app_preferences_viewmodel.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final session = ref.watch(authSessionProvider).value;
    final prefs = ref.watch(appPreferencesProvider);
    final connectivity = ref.watch(connectivityProvider);
    final pendingSync = ref.watch(pendingSyncCountProvider).value ?? 0;
    final incomingInvites =
        ref.watch(incomingInvitationsProvider).value ??
            const <GroupInvitationModel>[];
    final localProfiles =
        ref.watch(localProfilesProvider).value ?? const <ProfileModel>[];
    final activeGroup = ref.watch(activeGroupProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Pengaturan')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppTheme.pagePadding,
          18,
          AppTheme.pagePadding,
          36,
        ),
        children: [
          if (session != null)
            EditorialCard(
              child: Row(
                children: [
                  MemberAvatar(
                    displayName: session.profile.displayName,
                    size: 48,
                    highlightSelf: true,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          session.profile.displayName,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        Text(
                          '@${session.profile.username}',
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                color: c.terracotta,
                                fontWeight: FontWeight.w500,
                              ),
                        ),
                        if (session.email.isNotEmpty)
                          Text(
                            session.email,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                      ],
                    ),
                  ),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 38),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    onPressed: () =>
                        _showEditProfileDialog(context, ref, session.profile),
                    child: const Text('Ubah'),
                  ),
                ],
              ),
            ),
          const SizedBox(height: AppTheme.sectionGap),
          const SectionHeader(title: 'Undangan & grup'),
          const SizedBox(height: 10),
          EditorialCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(LucideIcons.keyRound, size: 19),
                  title: const Text('Gabung grup pakai kode'),
                  subtitle: const Text('Masukkan kode undangan dari teman'),
                  trailing: const Icon(LucideIcons.chevronRight, size: 18),
                  onTap: () => showJoinByCodeDialog(context, ref),
                ),
                if (incomingInvites.isNotEmpty) ...[
                  const Divider(),
                  ...incomingInvites.map(
                    (inv) => ListTile(
                      leading: Icon(LucideIcons.mail,
                          size: 19, color: c.terracotta),
                      title: Text(inv.groupName ?? 'Undangan grup'),
                      subtitle: Text(
                        'Dari @${inv.invitedByUsername ?? "admin"}',
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TextButton(
                            onPressed: () => ref
                                .read(
                                    invitationActionViewModelProvider.notifier)
                                .respondToInvitation(
                                  invitationId: inv.id,
                                  accept: false,
                                ),
                            child: Text(
                              'Tolak',
                              style: TextStyle(color: c.dustyRose),
                            ),
                          ),
                          FilledButton(
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(0, 34),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 12),
                            ),
                            onPressed: () => ref
                                .read(
                                    invitationActionViewModelProvider.notifier)
                                .respondToInvitation(
                                  invitationId: inv.id,
                                  accept: true,
                                ),
                            child: const Text('Terima'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppTheme.sectionGap),
          const SectionHeader(title: 'Preferensi & tampilan'),
          const SizedBox(height: 10),
          EditorialCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(LucideIcons.palette, size: 19),
                  title: const Text('Tema tampilan'),
                  subtitle: Text(
                    prefs.themeMode == ThemeMode.dark
                        ? 'Ink Malam (Gelap)'
                        : 'Paper (Terang)',
                  ),
                  trailing: Switch(
                    value: prefs.themeMode == ThemeMode.dark,
                    activeTrackColor: c.terracotta,
                    onChanged: (dark) {
                      ref.read(appPreferencesProvider.notifier).setThemeMode(
                            dark ? ThemeMode.dark : ThemeMode.light,
                          );
                    },
                  ),
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(LucideIcons.coins, size: 19),
                  title: const Text('Mata uang default'),
                  subtitle: Text(prefs.defaultCurrency),
                  trailing: DropdownButton<String>(
                    value: prefs.defaultCurrency,
                    underline: const SizedBox.shrink(),
                    items: const [
                      DropdownMenuItem(value: 'IDR', child: Text('IDR')),
                      DropdownMenuItem(value: 'USD', child: Text('USD')),
                      DropdownMenuItem(value: 'SGD', child: Text('SGD')),
                      DropdownMenuItem(value: 'MYR', child: Text('MYR')),
                    ],
                    onChanged: (val) {
                      if (val != null) {
                        ref
                            .read(appPreferencesProvider.notifier)
                            .setDefaultCurrency(val);
                      }
                    },
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppTheme.sectionGap),
          const SectionHeader(title: 'Sinkronisasi & ekspor'),
          const SizedBox(height: 10),
          EditorialCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: Icon(
                    connectivity.isOnline
                        ? LucideIcons.cloudCheck
                        : LucideIcons.wifiOff,
                    size: 19,
                    color: connectivity.isOnline ? c.mutedBlue : c.dustyRose,
                  ),
                  title: Text(
                    SupabaseConfig.isConfigured
                        ? 'Sinkronisasi Cloud'
                        : 'Database SQLite Lokal (Offline-First)',
                  ),
                  subtitle: Text(
                    pendingSync > 0
                        ? '$pendingSync perubahan menunggu sinkronisasi'
                        : 'Semua data sudah tersinkron',
                  ),
                  trailing: StatusPill(
                    label: connectivity.isOnline ? 'Online' : 'Offline',
                    tone: connectivity.isOnline
                        ? StatusTone.positive
                        : StatusTone.negative,
                    compact: true,
                  ),
                ),
                if (!SupabaseConfig.isConfigured) ...[
                  const Divider(),
                  SwitchListTile(
                    secondary: const Icon(LucideIcons.wifiOff, size: 19),
                    title: const Text('Simulasi mode offline'),
                    subtitle: const Text(
                      'Antrekan perubahan lokal lalu sinkronkan saat kembali online',
                    ),
                    value: connectivity.simulatedOffline,
                    activeTrackColor: c.terracotta,
                    onChanged: (val) async {
                      ref
                          .read(connectivityProvider.notifier)
                          .setSimulatedOffline(val);
                      if (!val && session != null) {
                        final res = await ref
                            .read(syncEngineProvider)
                            .flushOutbox(
                              isOnline: true,
                              activeUserId: session.userId,
                            );
                        if (context.mounted && res.pushedCount > 0) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                '${res.pushedCount} perubahan offline tersinkron.',
                              ),
                            ),
                          );
                        }
                      }
                    },
                  ),
                ],
                const Divider(),
                ListTile(
                  leading: const Icon(LucideIcons.refreshCw, size: 19),
                  title: const Text('Sinkronkan sekarang'),
                  onTap: () async {
                    final online = ref.read(isOnlineProvider);
                    if (!online) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Perangkat sedang offline. Matikan mode offline terlebih dahulu.',
                          ),
                        ),
                      );
                      return;
                    }
                    final res = await ref.read(syncEngineProvider).flushOutbox(
                          isOnline: true,
                          activeUserId: session?.userId,
                        );
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'Sinkronisasi selesai: ${res.pushedCount} terkirim, ${res.conflictCount} konflik.',
                          ),
                        ),
                      );
                    }
                  },
                ),
                if (activeGroup != null) ...[
                  const Divider(),
                  ListTile(
                    leading: const Icon(LucideIcons.fileText, size: 19),
                    title: const Text('Ekspor ringkasan grup'),
                    subtitle: Text('Salin teks atau CSV untuk ${activeGroup.name}'),
                    trailing: const Icon(LucideIcons.chevronRight, size: 18),
                    onTap: () => _showExportSheet(context, ref),
                  ),
                ],
              ],
            ),
          ),
          if (!SupabaseConfig.isConfigured && localProfiles.length > 1) ...[
            const SizedBox(height: AppTheme.sectionGap),
            const SectionHeader(title: 'Ganti akun lokal (pengujian)'),
            const SizedBox(height: 6),
            Text(
              'Uji izin admin vs anggota, penerimaan undangan, dan pelunasan antaranggota.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
            EditorialCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (var i = 0; i < localProfiles.length; i++) ...[
                    if (i > 0) const Divider(),
                    ListTile(
                      leading: MemberAvatar(
                        displayName: localProfiles[i].displayName,
                        size: 34,
                        highlightSelf: localProfiles[i].id == session?.userId,
                      ),
                      title: Text(localProfiles[i].displayName),
                      subtitle: Text('@${localProfiles[i].username}'),
                      trailing: localProfiles[i].id == session?.userId
                          ? const StatusPill(
                              label: 'Aktif',
                              tone: StatusTone.warning,
                              compact: true,
                            )
                          : const Text('Pilih'),
                      onTap: localProfiles[i].id == session?.userId
                          ? null
                          : () => ref
                              .read(authSessionProvider.notifier)
                              .switchLocalAccount(localProfiles[i].id),
                    ),
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: AppTheme.sectionGap),
          const SectionHeader(title: 'Keamanan & akun'),
          const SizedBox(height: 10),
          EditorialCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(LucideIcons.lockKeyhole, size: 19),
                  title: const Text('Ubah kata sandi'),
                  subtitle: const Text('Perbarui kata sandi akun Anda'),
                  trailing: const Icon(LucideIcons.chevronRight, size: 18),
                  onTap: () {
                    final messenger = ScaffoldMessenger.maybeOf(context);
                    showDialog<void>(
                      context: context,
                      builder: (_) =>
                          _ChangePasswordDialog(messenger: messenger),
                    );
                  },
                ),
                const Divider(),
                ListTile(
                  leading: Icon(
                    LucideIcons.userX,
                    size: 19,
                    color: c.dustyRose,
                  ),
                  title: Text(
                    'Hapus akun',
                    style: TextStyle(color: c.dustyRose),
                  ),
                  subtitle: const Text('Hapus akun login Anda secara permanen'),
                  trailing: Icon(
                    LucideIcons.chevronRight,
                    size: 18,
                    color: c.dustyRose,
                  ),
                  onTap: () {
                    final messenger = ScaffoldMessenger.maybeOf(context);
                    showDialog<void>(
                      context: context,
                      builder: (_) =>
                          _DeleteAccountDialog(messenger: messenger),
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: AppTheme.sectionGap),
          const SectionHeader(title: 'Bantuan & informasi'),
          const SizedBox(height: 10),
          EditorialCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(LucideIcons.circleHelp, size: 19),
                  title: const Text('Cara kerja perhitungan Talangin'),
                  trailing: const Icon(LucideIcons.chevronRight, size: 18),
                  onTap: () => _showHelpDialog(context),
                ),
                if (AppEdition.isV2) ...[
                  const Divider(),
                  ListTile(
                    leading: const Icon(LucideIcons.compass, size: 19),
                    title: const Text('Putar ulang tutorial aplikasi'),
                    subtitle: const Text(
                      'Lihat kembali panduan bertahap di beranda',
                    ),
                    trailing: const Icon(LucideIcons.chevronRight, size: 18),
                    onTap: () {
                      ScaffoldMessenger.maybeOf(context)?.clearSnackBars();
                      context.go('/home');
                      ref.read(tutorialOverlayProvider.notifier).replay();
                    },
                  ),
                ],
                const Divider(),
                ListTile(
                  leading: const Icon(LucideIcons.info, size: 19),
                  title: const Text('Tentang talangin.'),
                  subtitle: Text(
                    '${AppEdition.versionLabel} · Shared expenses, settled simply.',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          TalanginButton.secondary(
            label: 'Keluar dari akun',
            icon: LucideIcons.logOut,
            onPressed: () async {
              await ref.read(authSessionProvider.notifier).signOut();
              if (context.mounted) context.go('/auth');
            },
          ),
        ],
      ),
    );
  }

  Future<void> _showEditProfileDialog(
    BuildContext context,
    WidgetRef ref,
    ProfileModel profile,
  ) async {
    final nameCtrl = TextEditingController(text: profile.displayName);
    final userCtrl = TextEditingController(text: profile.username);
    String? error;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          return AlertDialog(
            title: const Text('Ubah profil'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Nama tampilan'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: userCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Username',
                    prefixText: '@',
                  ),
                ),
                if (error != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    error!,
                    style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                          color: ctx.colors.dustyRose,
                        ),
                  ),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Batal'),
              ),
              FilledButton(
                onPressed: () async {
                  final uErr = Validators.validateUsername(userCtrl.text);
                  final nErr = Validators.validateDisplayName(nameCtrl.text);
                  if (uErr != null || nErr != null) {
                    setState(() => error = nErr ?? uErr);
                    return;
                  }
                  try {
                    await ref.read(authSessionProvider.notifier).updateProfile(
                          username: userCtrl.text,
                          displayName: nameCtrl.text,
                        );
                    if (ctx.mounted) Navigator.pop(ctx);
                  } on AppException catch (e) {
                    setState(() => error = e.message);
                  }
                },
                child: const Text('Simpan'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _showExportSheet(BuildContext context, WidgetRef ref) async {
    final group = ref.read(activeGroupProvider);
    final summary = ref.read(activeGroupBalanceSummaryProvider).value;
    final expenses =
        ref.read(activeGroupExpensesProvider).value ?? const <ExpenseWithShares>[];
    final settlements =
        ref.read(activeGroupSettlementsProvider).value ?? const <SettlementModel>[];
    final members =
        ref.read(activeGroupMembersProvider).value ?? const <GroupMemberModel>[];

    if (group == null || summary == null) return;
    final memberNames = {for (final m in members) m.userId: m.displayName};

    final summaryText = ExportFormatter.buildLedgerSummary(
      group: group,
      summary: summary,
      expenses: expenses,
      settlements: settlements,
      memberNames: memberNames,
    );
    final csvText = ExportFormatter.buildExpensesCsv(
      group: group,
      expenses: expenses,
      memberNames: memberNames,
    );

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Ekspor ${group.name}',
              style: Theme.of(ctx).textTheme.headlineSmall,
            ),
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 260),
              child: SingleChildScrollView(
                child: EditorialCard(
                  backgroundColor: ctx.colors.paper,
                  child: SelectableText(
                    summaryText,
                    style: Theme.of(ctx).textTheme.bodySmall,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: TalanginButton.secondary(
                    label: 'Salin CSV',
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: csvText));
                      if (ctx.mounted) {
                        Navigator.pop(ctx);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('CSV transaksi disalin.')),
                        );
                      }
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TalanginButton.primary(
                    label: 'Salin ringkasan',
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: summaryText));
                      if (ctx.mounted) {
                        Navigator.pop(ctx);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Ringkasan saldo disalin.'),
                          ),
                        );
                      }
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showHelpDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cara kerja Talangin'),
        content: const Text(
          '1. Pembayar dan peserta tanggungan dicatat terpisah.\n'
          '2. Saldo bersih = total dibayar − total tanggungan (ditambah pelunasan keluar atau dikurangi pelunasan diterima).\n'
          '3. Saldo positif berarti berhak menerima uang; saldo negatif berarti perlu membayar.\n'
          '4. Rekomendasi transfer menyusun pembayaran paling ringkas agar semua saldo kembali nol, dan baru dihitung lunas setelah Anda menandainya.',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Mengerti'),
          ),
        ],
      ),
    );
  }
}

class _ChangePasswordDialog extends ConsumerStatefulWidget {
  const _ChangePasswordDialog({required this.messenger});

  final ScaffoldMessengerState? messenger;

  @override
  ConsumerState<_ChangePasswordDialog> createState() =>
      _ChangePasswordDialogState();
}

class _ChangePasswordDialogState extends ConsumerState<_ChangePasswordDialog> {
  final _currentCtrl = TextEditingController();
  final _newCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _obscureCurrent = true;
  bool _obscureNew = true;
  bool _obscureConfirm = true;
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _currentCtrl.dispose();
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final current = _currentCtrl.text;
    final next = _newCtrl.text;
    final confirm = _confirmCtrl.text;

    if (current.isEmpty) {
      setState(() => _error = 'Kata sandi saat ini wajib diisi.');
      return;
    }
    final nextErr = Validators.validatePassword(next);
    if (nextErr != null) {
      setState(() => _error = nextErr);
      return;
    }
    if (next == current) {
      setState(
        () => _error = 'Kata sandi baru harus berbeda dari kata sandi saat ini.',
      );
      return;
    }
    if (next != confirm) {
      setState(() => _error = 'Konfirmasi kata sandi baru tidak cocok.');
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Konfirmasi ubah kata sandi'),
        content: const Text(
          'Anda yakin ingin mengganti kata sandi akun Anda sekarang?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Ya, ubah sandi'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      await ref.read(authSessionProvider.notifier).changePassword(
            currentPassword: current,
            newPassword: next,
          );
      if (mounted) {
        Navigator.pop(context);
        widget.messenger?.showSnackBar(
          const SnackBar(content: Text('Kata sandi berhasil diperbarui.')),
        );
      }
    } on AppException catch (e) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _error = e.message;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _error = e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AlertDialog(
      title: const Text('Ubah kata sandi'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _currentCtrl,
              obscureText: _obscureCurrent,
              decoration: InputDecoration(
                labelText: 'Kata sandi saat ini',
                suffixIcon: IconButton(
                  onPressed: () =>
                      setState(() => _obscureCurrent = !_obscureCurrent),
                  icon: Icon(
                    _obscureCurrent ? LucideIcons.eye : LucideIcons.eyeOff,
                    size: 18,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _newCtrl,
              obscureText: _obscureNew,
              decoration: InputDecoration(
                labelText: 'Kata sandi baru',
                hintText: 'Minimal 6 karakter',
                suffixIcon: IconButton(
                  onPressed: () => setState(() => _obscureNew = !_obscureNew),
                  icon: Icon(
                    _obscureNew ? LucideIcons.eye : LucideIcons.eyeOff,
                    size: 18,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _confirmCtrl,
              obscureText: _obscureConfirm,
              decoration: InputDecoration(
                labelText: 'Konfirmasi kata sandi baru',
                suffixIcon: IconButton(
                  onPressed: () =>
                      setState(() => _obscureConfirm = !_obscureConfirm),
                  icon: Icon(
                    _obscureConfirm ? LucideIcons.eye : LucideIcons.eyeOff,
                    size: 18,
                  ),
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: c.dustyRose,
                    ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: _submitting ? null : _submit,
          child: _submitting
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('Ubah sandi'),
        ),
      ],
    );
  }
}

class _DeleteAccountDialog extends ConsumerStatefulWidget {
  const _DeleteAccountDialog({required this.messenger});

  final ScaffoldMessengerState? messenger;

  @override
  ConsumerState<_DeleteAccountDialog> createState() =>
      _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends ConsumerState<_DeleteAccountDialog> {
  final _confirmTextCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  bool _obscurePassword = true;
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _confirmTextCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_confirmTextCtrl.text.trim().toUpperCase() != 'HAPUS') {
      setState(() => _error = 'Ketik HAPUS dengan benar untuk konfirmasi.');
      return;
    }
    if (_passwordCtrl.text.isEmpty) {
      setState(() => _error = 'Kata sandi saat ini wajib diisi.');
      return;
    }

    final c = context.colors;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Konfirmasi terakhir: Hapus akun?'),
        content: const Text(
          'Tindakan ini permanen dan tidak bisa dibatalkan. Anda harus mendaftar ulang bila ingin memakai Talangin lagi.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: c.dustyRose,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus permanen'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      await ref
          .read(authSessionProvider.notifier)
          .deleteAccount(currentPassword: _passwordCtrl.text);
      if (mounted) {
        Navigator.pop(context);
        context.go('/auth');
        widget.messenger?.showSnackBar(
          const SnackBar(content: Text('Akun Anda telah dihapus.')),
        );
      }
    } on AppException catch (e) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _error = e.message;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _error = e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AlertDialog(
      title: const Text('Hapus akun permanen'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Akun login dan email Anda akan dihapus permanen. Grup yang hanya diikuti Anda ikut dihapus, sementara transaksi di grup bersama tetap dipertahankan sebagai "Akun dihapus" agar saldo anggota lain tetap akurat.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _confirmTextCtrl,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                labelText: 'Ketik HAPUS untuk konfirmasi',
                hintText: 'HAPUS',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _passwordCtrl,
              obscureText: _obscurePassword,
              decoration: InputDecoration(
                labelText: 'Kata sandi saat ini',
                suffixIcon: IconButton(
                  onPressed: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
                  icon: Icon(
                    _obscurePassword ? LucideIcons.eye : LucideIcons.eyeOff,
                    size: 18,
                  ),
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: c.dustyRose,
                    ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: c.dustyRose,
            foregroundColor: Colors.white,
          ),
          onPressed: _submitting ? null : _submit,
          child: _submitting
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('Lanjutkan hapus'),
        ),
      ],
    );
  }
}

