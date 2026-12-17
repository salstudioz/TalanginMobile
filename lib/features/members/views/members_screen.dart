import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/network/sync_engine.dart';
import '../../../core/utils/rupiah_formatter.dart';
import '../../../core/widgets/editorial_card.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../../../core/widgets/member_avatar.dart';
import '../../../core/widgets/section_header.dart';
import '../../../core/widgets/status_pill.dart';
import '../../../core/widgets/talangin_button.dart';
import '../../../shared/enums/talangin_enums.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/app_typography.dart';
import '../../auth/viewmodels/auth_viewmodel.dart';
import '../../balances/viewmodels/balances_viewmodel.dart';
import '../../groups/models/group_models.dart';
import '../../groups/viewmodels/groups_viewmodel.dart';
import '../../groups/views/group_switcher_sheet.dart';
import '../../invitations/models/invitation_models.dart';
import '../../invitations/viewmodels/invitations_viewmodel.dart';
import '../../profiles/models/profile_model.dart';
import '../models/member_models.dart';
import '../viewmodels/members_viewmodel.dart';

class MembersScreen extends ConsumerWidget {
  const MembersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final group = ref.watch(activeGroupProvider);
    final members =
        ref.watch(activeGroupMembersProvider).value ?? const <GroupMemberModel>[];
    final summary = ref.watch(activeGroupBalanceSummaryProvider).value;
    final groupInvitations =
        ref.watch(activeGroupInvitationsProvider).value ??
            const <GroupInvitationModel>[];
    final isAdmin = ref.watch(isCurrentUserGroupAdminProvider);
    final currentUserId = ref.watch(authSessionProvider).value?.userId;

    final pendingInvByUser = <String, GroupInvitationModel>{};
    for (final inv in groupInvitations) {
      if (inv.status == InvitationStatus.pending && inv.invitedUserId != null) {
        pendingInvByUser.putIfAbsent(inv.invitedUserId!, () => inv);
      }
    }

    final pendingMembers = members
        .where((m) => m.status == MembershipStatus.pending)
        .toList();
    final pendingJoinRequests = pendingMembers
        .where((m) => pendingInvByUser[m.userId]?.method == InvitationMethod.code)
        .toList();
    final pendingOutgoingInvites = pendingMembers
        .where((m) => pendingInvByUser[m.userId]?.method != InvitationMethod.code)
        .toList();
    final activeAndPastMembers = members
        .where((m) => m.status != MembershipStatus.pending)
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Anggota & grup'),
        actions: [
          if (group != null && isAdmin)
            IconButton(
              onPressed: () => _showEditGroupDialog(context, ref, group),
              icon: const Icon(LucideIcons.pencil),
              tooltip: 'Ubah info grup',
            ),
        ],
      ),
      body: group == null
          ? Padding(
              padding: const EdgeInsets.all(AppTheme.pagePadding),
              child: EmptyStateView(
                icon: LucideIcons.users,
                title: 'Belum ada grup aktif',
                description:
                    'Buat grup atau gabung memakai kode untuk berkolaborasi dengan teman.',
                actionLabel: 'Buat grup',
                onAction: () => showCreateGroupDialog(context, ref),
              ),
            )
          : RefreshIndicator(
              color: c.terracotta,
              onRefresh: () async {
                await ref.read(syncEngineProvider).pullGroupBundle(group.id);
              },
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppTheme.pagePadding,
                  18,
                  AppTheme.pagePadding,
                  32,
                ),
                children: [
                EditorialCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              group.name,
                              style: Theme.of(context).textTheme.headlineSmall,
                            ),
                          ),
                          StatusPill(
                            label: isAdmin ? 'Admin' : 'Anggota',
                            tone: isAdmin
                                ? StatusTone.warning
                                : StatusTone.neutral,
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Total pengeluaran: ${RupiahFormatter.format(summary?.totalGroupExpense ?? 0, currency: group.currency)}',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 12),
                      const Divider(),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Kode undangan grup',
                                  style: Theme.of(context).textTheme.labelSmall,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  group.inviteCode,
                                  style: AppTypography.figure(
                                    context,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 38),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                            ),
                            onPressed: () async {
                              await Clipboard.setData(
                                ClipboardData(text: group.inviteCode),
                              );
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Kode ${group.inviteCode} disalin.',
                                    ),
                                  ),
                                );
                              }
                            },
                            icon: const Icon(LucideIcons.copy, size: 15),
                            label: const Text('Salin'),
                          ),
                          if (isAdmin) ...[
                            const SizedBox(width: 6),
                            IconButton(
                              tooltip: 'Perbarui kode undangan',
                              onPressed: () async {
                                try {
                                  await ref
                                      .read(groupActionViewModelProvider.notifier)
                                      .regenerateInviteCode(group.id);
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'Kode undangan berhasil diperbarui.',
                                        ),
                                      ),
                                    );
                                  }
                                } on AppException catch (e) {
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text(e.message)),
                                    );
                                  }
                                }
                              },
                              icon: Icon(
                                LucideIcons.refreshCw,
                                size: 17,
                                color: c.mutedGray,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                if (isAdmin) ...[
                  const SizedBox(height: 14),
                  TalanginButton.primary(
                    label: 'Tambah anggota lewat username',
                    icon: LucideIcons.userPlus,
                    onPressed: () =>
                        _showInviteByUsernameSheet(context, ref, group),
                  ),
                ],
                if (isAdmin && pendingJoinRequests.isNotEmpty) ...[
                  const SizedBox(height: AppTheme.sectionGap),
                  const SectionHeader(title: 'Menunggu persetujuan'),
                  const SizedBox(height: 10),
                  EditorialCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        for (var i = 0; i < pendingJoinRequests.length; i++) ...[
                          if (i > 0) const Divider(),
                          _PendingMemberTile(
                            member: pendingJoinRequests[i],
                            invitation:
                                pendingInvByUser[pendingJoinRequests[i].userId],
                            onReview: (approve) async {
                              await ref
                                  .read(
                                    invitationActionViewModelProvider.notifier,
                                  )
                                  .reviewMemberRequest(
                                    groupId: group.id,
                                    targetUserId: pendingJoinRequests[i].userId,
                                    approve: approve,
                                  );
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                if (isAdmin && pendingOutgoingInvites.isNotEmpty) ...[
                  const SizedBox(height: AppTheme.sectionGap),
                  const SectionHeader(title: 'Undangan terkirim'),
                  const SizedBox(height: 10),
                  EditorialCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        for (var i = 0;
                            i < pendingOutgoingInvites.length;
                            i++) ...[
                          if (i > 0) const Divider(),
                          _OutgoingInviteTile(
                            member: pendingOutgoingInvites[i],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: AppTheme.sectionGap),
                SectionHeader(
                  title: 'Daftar anggota (${activeAndPastMembers.length})',
                  actionLabel: 'Ringkasan saldo',
                  onAction: () => context.push('/balances'),
                ),
                const SizedBox(height: 10),
                EditorialCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      for (var i = 0;
                          i < activeAndPastMembers.length;
                          i++) ...[
                        if (i > 0) const Divider(),
                        _MemberRosterTile(
                          member: activeAndPastMembers[i],
                          currency: group.currency,
                          netBalance: summary
                                  ?.balanceFor(activeAndPastMembers[i].userId)
                                  ?.netBalance ??
                              0,
                          isSelf: activeAndPastMembers[i].userId ==
                              currentUserId,
                          canManage: isAdmin &&
                              activeAndPastMembers[i].userId != currentUserId &&
                              activeAndPastMembers[i].status !=
                                  MembershipStatus.removed,
                          onTapBalance: () => context.push(
                            '/balances?memberId=${activeAndPastMembers[i].userId}',
                          ),
                          onManage: () => _handleMemberAction(
                            context,
                            ref,
                            group: group,
                            target: activeAndPastMembers[i],
                            allMembers: members,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Ketuk anggota untuk melihat asal perhitungan saldo bersihnya. Pencarian username hanya menampilkan nama dan avatar, tidak membocorkan email.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: c.mutedGray,
                      ),
                ),
                if (isAdmin) ...[
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: c.dustyRose,
                        side: BorderSide(
                          color: c.dustyRose.withValues(alpha: 0.45),
                        ),
                      ),
                      onPressed: () =>
                          _confirmDeleteGroup(context, ref, group),
                      icon: const Icon(LucideIcons.trash2, size: 18),
                      label: const Text('Hapus grup ini'),
                    ),
                  ),
                ],
              ],
            ),
          ),
    );
  }

  Future<void> _confirmDeleteGroup(
    BuildContext context,
    WidgetRef ref,
    GroupModel group,
  ) async {
    final c = context.colors;
    final messenger = ScaffoldMessenger.maybeOf(context);
    var deleting = false;
    String? error;

    await showDialog<void>(
      context: context,
      builder: (ctx) => Consumer(
        builder: (ctx, dialogRef, _) => StatefulBuilder(
          builder: (ctx, setState) => AlertDialog(
            title: const Text('Hapus grup?'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Grup "${group.name}" beserta seluruh anggota, pengeluaran, dan riwayat pelunasannya akan dihapus permanen.',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                if (error != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    error!,
                    style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                          color: c.dustyRose,
                        ),
                  ),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: deleting ? null : () => Navigator.pop(ctx),
                child: const Text('Batal'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: c.dustyRose,
                  foregroundColor: Colors.white,
                ),
                onPressed: deleting
                    ? null
                    : () async {
                        setState(() {
                          deleting = true;
                          error = null;
                        });
                        try {
                          await dialogRef
                              .read(groupActionViewModelProvider.notifier)
                              .deleteGroup(group.id);
                          if (ctx.mounted) Navigator.pop(ctx);
                          messenger?.showSnackBar(
                            SnackBar(
                              content: Text('Grup "${group.name}" dihapus.'),
                            ),
                          );
                        } on AppException catch (e) {
                          if (ctx.mounted) {
                            setState(() {
                              deleting = false;
                              error = e.message;
                            });
                          }
                        } catch (e) {
                          if (ctx.mounted) {
                            setState(() {
                              deleting = false;
                              error = e.toString();
                            });
                          }
                        }
                      },
                child: deleting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Hapus grup'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showEditGroupDialog(
    BuildContext context,
    WidgetRef ref,
    GroupModel group,
  ) async {
    final nameCtrl = TextEditingController(text: group.name);
    var currency = group.currency;
    String? error;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          return AlertDialog(
            title: const Text('Edit grup'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Nama grup'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: currency,
                  decoration: const InputDecoration(labelText: 'Mata uang'),
                  items: const [
                    DropdownMenuItem(value: 'IDR', child: Text('IDR')),
                    DropdownMenuItem(value: 'USD', child: Text('USD')),
                    DropdownMenuItem(value: 'SGD', child: Text('SGD')),
                    DropdownMenuItem(value: 'MYR', child: Text('MYR')),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => currency = v);
                  },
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
                  try {
                    await ref
                        .read(groupActionViewModelProvider.notifier)
                        .updateGroup(
                          groupId: group.id,
                          name: nameCtrl.text,
                          currency: currency,
                          expectedVersion: group.version,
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

  Future<void> _showInviteByUsernameSheet(
    BuildContext context,
    WidgetRef _,
    GroupModel group,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _InviteByUsernameSheet(group: group),
    );
  }

  Future<void> _handleMemberAction(
    BuildContext context,
    WidgetRef ref, {
    required GroupModel group,
    required GroupMemberModel target,
    required List<GroupMemberModel> allMembers,
  }) async {
    try {
      final result = await ref
          .read(memberActionViewModelProvider.notifier)
          .removeOrArchiveMember(
            groupId: group.id,
            targetUserId: target.userId,
          );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              result == 'removed'
                  ? '${target.displayName} dihapus dari grup.'
                  : '${target.displayName} diperbarui.',
            ),
          ),
        );
      }
    } on MemberHasTransactionsException {
      if (!context.mounted) return;
      final replacementCandidates = allMembers
          .where((m) => m.isAccepted && m.userId != target.userId)
          .toList();
      await showModalBottomSheet<void>(
        context: context,
        useSafeArea: true,
        builder: (ctx) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${target.displayName} punya transaksi terkait',
                style: Theme.of(ctx).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              Text(
                'Menghapus langsung akan merusak riwayat dan perhitungan saldo grup. Pilih arsipkan atau alihkan transaksinya ke anggota aktif lain:',
                style: Theme.of(ctx).textTheme.bodySmall,
              ),
              const SizedBox(height: 18),
              TalanginButton.primary(
                label: 'Arsipkan anggota (pertahankan histori)',
                onPressed: () async {
                  await ref
                      .read(memberActionViewModelProvider.notifier)
                      .removeOrArchiveMember(
                        groupId: group.id,
                        targetUserId: target.userId,
                        archive: true,
                      );
                  if (ctx.mounted) Navigator.pop(ctx);
                },
              ),
              if (replacementCandidates.isNotEmpty) ...[
                const SizedBox(height: 10),
                TalanginButton.secondary(
                  label: 'Alihkan transaksi ke anggota lain',
                  onPressed: () async {
                    final rootContext =
                        Navigator.of(ctx, rootNavigator: true).context;
                    Navigator.pop(ctx);
                    await _showReplaceMemberDialog(
                      rootContext,
                      group: group,
                      target: target,
                      candidates: replacementCandidates,
                    );
                  },
                ),
              ],
            ],
          ),
        ),
      );
    } on AppException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  Future<void> _showReplaceMemberDialog(
    BuildContext context, {
    required GroupModel group,
    required GroupMemberModel target,
    required List<GroupMemberModel> candidates,
  }) async {
    var replacementId = candidates.first.userId;
    await showDialog<void>(
      context: context,
      builder: (ctx) => Consumer(
        builder: (ctx, dialogRef, _) => StatefulBuilder(
          builder: (ctx, setState) {
            return AlertDialog(
              title: const Text('Alihkan transaksi anggota'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Semua pengeluaran, tanggungan, dan pelunasan atas nama ${target.displayName} akan dialihkan ke:',
                    style: Theme.of(ctx).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: replacementId,
                    items: candidates
                        .map(
                          (m) => DropdownMenuItem(
                            value: m.userId,
                            child: Text('${m.displayName} (@${m.username})'),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => replacementId = v);
                    },
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Batal'),
                ),
                FilledButton(
                  onPressed: () async {
                    await dialogRef
                        .read(memberActionViewModelProvider.notifier)
                        .removeOrArchiveMember(
                          groupId: group.id,
                          targetUserId: target.userId,
                          replacementUserId: replacementId,
                        );
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  child: const Text('Alihkan & hapus'),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _InviteByUsernameSheet extends ConsumerStatefulWidget {
  const _InviteByUsernameSheet({required this.group});

  final GroupModel group;

  @override
  ConsumerState<_InviteByUsernameSheet> createState() =>
      _InviteByUsernameSheetState();
}

class _InviteByUsernameSheetState
    extends ConsumerState<_InviteByUsernameSheet> {
  final _queryCtrl = TextEditingController();
  List<ProfileModel> _results = const [];
  bool _searching = false;
  final Set<String> _invitingUserIds = {};
  final Set<String> _invitedUserIds = {};
  String? _feedback;
  bool _isError = false;

  @override
  void dispose() {
    _queryCtrl.dispose();
    super.dispose();
  }

  Future<void> _search(String val) async {
    final q = val.trim();
    if (q.isEmpty) {
      setState(() {
        _results = const [];
        _feedback = null;
      });
      return;
    }
    setState(() => _searching = true);
    final found = await ref
        .read(memberActionViewModelProvider.notifier)
        .searchByUsername(q);
    if (mounted) {
      setState(() {
        _searching = false;
        _results = found;
      });
    }
  }

  Future<void> _invite(ProfileModel p) async {
    setState(() {
      _invitingUserIds.add(p.id);
      _isError = false;
      _feedback = null;
    });
    try {
      await ref
          .read(invitationActionViewModelProvider.notifier)
          .inviteByUsername(
            groupId: widget.group.id,
            username: p.username,
          );
      if (mounted) {
        setState(() {
          _invitingUserIds.remove(p.id);
          _invitedUserIds.add(p.id);
          _isError = false;
          _feedback =
              'Undangan terkirim ke @${p.username}. Menunggu konfirmasi dari akunnya.';
        });
      }
    } on AppException catch (e) {
      if (mounted) {
        setState(() {
          _invitingUserIds.remove(p.id);
          _isError = true;
          _feedback = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final c = context.colors;
    final currentMembers =
        ref.watch(activeGroupMembersProvider).value ?? const <GroupMemberModel>[];
    final memberStatusMap = {
      for (final m in currentMembers) m.userId: m.status,
    };

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 18, 20, 20 + bottomInset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Undang anggota lewat username',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 6),
          Text(
            'Cari @username untuk memastikan nama dan avatar sebelum mengirim undangan.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _queryCtrl,
            autofocus: true,
            autocorrect: false,
            decoration: InputDecoration(
              labelText: 'Username',
              hintText: 'andi',
              prefixText: '@',
              suffixIcon: _searching
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : const Icon(LucideIcons.search, size: 18),
            ),
            onChanged: _search,
          ),
          if (_feedback != null) ...[
            const SizedBox(height: 10),
            Text(
              _feedback!,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: _isError ? c.dustyRose : c.mutedBlue,
                  ),
            ),
          ],
          const SizedBox(height: 12),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 200),
            child: _results.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      _queryCtrl.text.trim().isEmpty
                          ? 'Ketik minimal 1 huruf username untuk mencari.'
                          : 'Pengguna tidak ditemukan.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  )
                : ListView.separated(
                    shrinkWrap: true,
                    itemCount: _results.length,
                    separatorBuilder: (_, _) => const Divider(),
                    itemBuilder: (_, i) {
                      final p = _results[i];
                      final memberStatus = memberStatusMap[p.id];
                      final isInviting = _invitingUserIds.contains(p.id);
                      final isAlreadyAccepted =
                          memberStatus == MembershipStatus.accepted;
                      final isAlreadyInvited =
                          _invitedUserIds.contains(p.id) ||
                          memberStatus == MembershipStatus.pending;
                      final isDisabled =
                          isInviting || isAlreadyAccepted || isAlreadyInvited;

                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Row(
                          children: [
                            MemberAvatar(displayName: p.displayName),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    p.displayName,
                                    style:
                                        Theme.of(context).textTheme.titleSmall,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Text(
                                    '@${p.username}',
                                    style:
                                        Theme.of(context).textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            isDisabled
                                ? OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      minimumSize: const Size(0, 38),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 8,
                                      ),
                                    ),
                                    onPressed: null,
                                    icon: isInviting
                                        ? const SizedBox(
                                            width: 14,
                                            height: 14,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                            ),
                                          )
                                        : const Icon(
                                            LucideIcons.check,
                                            size: 15,
                                          ),
                                    label: Text(
                                      isInviting
                                          ? 'Mengirim...'
                                          : isAlreadyAccepted
                                              ? 'Anggota'
                                              : 'Diundang',
                                    ),
                                  )
                                : FilledButton(
                                    style: FilledButton.styleFrom(
                                      minimumSize: const Size(0, 38),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 8,
                                      ),
                                    ),
                                    onPressed: () => _invite(p),
                                    child: const Text('Undang'),
                                  ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _OutgoingInviteTile extends StatelessWidget {
  const _OutgoingInviteTile({required this.member});

  final GroupMemberModel member;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          MemberAvatar(displayName: member.displayName, size: 36),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  member.displayName,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                Text(
                  '@${member.username}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const StatusPill(
            label: 'Menunggu respon',
            tone: StatusTone.warning,
            compact: true,
          ),
        ],
      ),
    );
  }
}

class _PendingMemberTile extends StatelessWidget {
  const _PendingMemberTile({
    required this.member,
    required this.invitation,
    required this.onReview,
  });

  final GroupMemberModel member;
  final GroupInvitationModel? invitation;
  final ValueChanged<bool> onReview;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          MemberAvatar(displayName: member.displayName, size: 36),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  member.displayName,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                Text(
                  '@${member.username} · ${invitation?.method.label ?? "Menunggu"}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: () => onReview(false),
            child: Text('Tolak', style: TextStyle(color: c.dustyRose)),
          ),
          const SizedBox(width: 4),
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 36),
              padding: const EdgeInsets.symmetric(horizontal: 10),
            ),
            onPressed: () => onReview(true),
            child: const Text('Setujui'),
          ),
        ],
      ),
    );
  }
}

class _MemberRosterTile extends StatelessWidget {
  const _MemberRosterTile({
    required this.member,
    required this.currency,
    required this.netBalance,
    required this.isSelf,
    required this.canManage,
    required this.onTapBalance,
    required this.onManage,
  });

  final GroupMemberModel member;
  final String currency;
  final int netBalance;
  final bool isSelf;
  final bool canManage;
  final VoidCallback onTapBalance;
  final VoidCallback onManage;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final balColor = netBalance > 0
        ? c.mutedBlue
        : netBalance < 0
            ? c.dustyRose
            : c.mutedGray;

    final statusTone = switch (member.status) {
      MembershipStatus.accepted => StatusTone.neutral,
      MembershipStatus.pending => StatusTone.warning,
      MembershipStatus.declined => StatusTone.negative,
      MembershipStatus.removed => StatusTone.negative,
      MembershipStatus.archived => StatusTone.neutral,
    };

    return InkWell(
      onTap: member.canAppearInLedger ? onTapBalance : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        child: Row(
          children: [
            MemberAvatar(
              displayName: member.displayName,
              highlightSelf: isSelf,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          member.displayName,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                      ),
                      if (member.isAdmin) ...[
                        const SizedBox(width: 6),
                        const StatusPill(
                          label: 'Admin',
                          tone: StatusTone.warning,
                          compact: true,
                        ),
                      ],
                      if (member.status != MembershipStatus.accepted) ...[
                        const SizedBox(width: 6),
                        StatusPill(
                          label: member.status.label,
                          tone: statusTone,
                          compact: true,
                        ),
                      ],
                    ],
                  ),
                  Text(
                    '@${member.username}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            if (member.canAppearInLedger)
              Text(
                RupiahFormatter.format(
                  netBalance,
                  signed: netBalance != 0,
                  currency: currency,
                ),
                style: AppTypography.figure(
                  context,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                  color: balColor,
                ),
              ),
            if (canManage)
              IconButton(
                onPressed: onManage,
                icon: Icon(
                  LucideIcons.userMinus,
                  size: 17,
                  color: c.mutedGray,
                ),
                tooltip: 'Kelola atau hapus anggota',
              ),
          ],
        ),
      ),
    );
  }
}

