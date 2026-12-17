import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/network/sync_engine.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../core/utils/rupiah_formatter.dart';
import '../../../core/widgets/editorial_card.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../../../core/widgets/section_header.dart';
import '../../../core/widgets/status_pill.dart';
import '../../../core/widgets/sync_banner.dart';
import '../../../core/widgets/talangin_button.dart';
import '../../../core/widgets/talangin_wordmark.dart';
import '../../../core/widgets/tutorial_overlay.dart';
import '../../../shared/enums/talangin_enums.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/app_typography.dart';
import '../../auth/viewmodels/auth_viewmodel.dart';
import '../../balances/models/balance_models.dart';
import '../../balances/viewmodels/balances_viewmodel.dart';
import '../../expenses/models/expense_models.dart';
import '../../expenses/viewmodels/expenses_viewmodel.dart';
import '../../invitations/models/invitation_models.dart';
import '../../invitations/viewmodels/invitations_viewmodel.dart';
import '../../members/models/member_models.dart';
import '../../members/viewmodels/members_viewmodel.dart';
import '../../settlements/views/settlements_screen.dart';
import '../models/group_models.dart';
import '../viewmodels/groups_viewmodel.dart';
import 'group_switcher_sheet.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final session = ref.watch(authSessionProvider).value;
    final activeGroup = ref.watch(activeGroupProvider);
    final incomingInvites =
        ref.watch(incomingInvitationsProvider).value ?? const <GroupInvitationModel>[];
    final members =
        ref.watch(activeGroupMembersProvider).value ?? const <GroupMemberModel>[];
    final expenses =
        ref.watch(activeGroupExpensesProvider).value ?? const <ExpenseWithShares>[];
    final summaryAsync = ref.watch(activeGroupBalanceSummaryProvider);

    return Scaffold(
      appBar: AppBar(
        title: const TalanginWordmark(fontSize: 22),
        actions: [
          if (activeGroup != null)
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: InkWell(
                key: TutorialTargets.groupSwitcherKey,
                onTap: () => showGroupSwitcherSheet(context),
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: c.surface,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: c.line),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 140),
                        child: Text(
                          activeGroup.name,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelMedium?.copyWith(
                                color: c.ink,
                              ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(LucideIcons.chevronDown, size: 15, color: c.mutedGray),
                    ],
                  ),
                ),
              ),
            )
          else
            IconButton(
              key: TutorialTargets.groupSwitcherKey,
              onPressed: () => showGroupSwitcherSheet(context),
              icon: const Icon(LucideIcons.plus),
              tooltip: 'Buat atau gabung grup',
            ),
        ],
      ),
      body: RefreshIndicator(
        color: c.terracotta,
        onRefresh: () async {
          final online = ref.read(isOnlineProvider);
          await ref.read(syncEngineProvider).flushOutbox(
                isOnline: online,
                activeUserId: session?.userId,
              );
          ref.invalidate(userGroupsProvider);
          ref.invalidate(incomingInvitationsProvider);
          ref.invalidate(activeGroupExpensesProvider);
          ref.invalidate(activeGroupMembersProvider);
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppTheme.pagePadding,
            18,
            AppTheme.pagePadding,
            32,
          ),
          children: [
            const SyncBanner(),
            if (incomingInvites.isNotEmpty) ...[
              _IncomingInvitationsCard(invitations: incomingInvites),
              const SizedBox(height: AppTheme.sectionGap),
            ],
            if (activeGroup == null)
              EmptyStateView(
                icon: LucideIcons.folderPlus,
                title: 'Belum ada grup aktif',
                description:
                    'Buat grup perjalanan atau rumah baru, atau masukkan kode undangan dari teman Anda.',
                actionLabel: 'Buat grup baru',
                actionKey: TutorialTargets.homePrimaryActionKey,
                onAction: () => showCreateGroupDialog(context, ref),
              )
            else ...[
              _ActiveGroupHeroCard(
                group: activeGroup,
                acceptedMemberCount:
                    members.where((m) => m.isAccepted).length,
                transactionCount: expenses.length,
                summary: summaryAsync.value,
                currentUserId: session?.userId ?? '',
              ),
              const SizedBox(height: 14),
              TalanginButton.primary(
                key: TutorialTargets.homePrimaryActionKey,
                label: 'Tambah pengeluaran',
                icon: LucideIcons.plus,
                onPressed: () => context.push('/expense/new'),
              ),
              const SizedBox(height: AppTheme.sectionGap),
              _RecommendedTransfersPreview(
                group: activeGroup,
                summary: summaryAsync.value,
              ),
              const SizedBox(height: AppTheme.sectionGap),
              _RecentExpensesSection(
                group: activeGroup,
                expenses: expenses,
                members: members,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _IncomingInvitationsCard extends ConsumerWidget {
  const _IncomingInvitationsCard({required this.invitations});

  final List<GroupInvitationModel> invitations;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    return EditorialCard(
      backgroundColor: c.terracottaTint,
      borderColor: c.terracotta.withValues(alpha: 0.35),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(LucideIcons.mail, size: 16, color: c.terracotta),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${invitations.length} undangan grup menunggu',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: c.terracotta,
                      ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...invitations.take(2).map((inv) {
            return Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          inv.groupName ?? 'Grup Talangin',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        Text(
                          'Diundang oleh ${inv.invitedByDisplayName ?? "@${inv.invitedByUsername ?? 'admin'}"}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () => _respond(context, ref, inv, false),
                    child: Text(
                      'Tolak',
                      style: TextStyle(color: c.dustyRose),
                    ),
                  ),
                  const SizedBox(width: 4),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 36),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    onPressed: () => _respond(context, ref, inv, true),
                    child: const Text('Terima'),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Future<void> _respond(
    BuildContext context,
    WidgetRef ref,
    GroupInvitationModel inv,
    bool accept,
  ) async {
    try {
      await ref
          .read(invitationActionViewModelProvider.notifier)
          .respondToInvitation(invitationId: inv.id, accept: accept);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              accept
                  ? 'Anda bergabung ke ${inv.groupName ?? "grup"}.'
                  : 'Undangan ditolak.',
            ),
          ),
        );
      }
    } on AppException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }
}

class _ActiveGroupHeroCard extends StatelessWidget {
  const _ActiveGroupHeroCard({
    required this.group,
    required this.acceptedMemberCount,
    required this.transactionCount,
    required this.summary,
    required this.currentUserId,
  });

  final GroupModel group;
  final int acceptedMemberCount;
  final int transactionCount;
  final GroupBalanceSummary? summary;
  final String currentUserId;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final totalExpense = summary?.totalGroupExpense ?? 0;
    final myBalance = summary?.balanceFor(currentUserId);
    final net = myBalance?.netBalance ?? 0;

    final (statusLabel, statusTone, netColor) = switch (myBalance?.direction) {
      BalanceDirection.receiving => (
          'Berhak menerima',
          StatusTone.positive,
          c.mutedBlue,
        ),
      BalanceDirection.paying => (
          'Perlu membayar',
          StatusTone.negative,
          c.dustyRose,
        ),
      _ => ('Seimbang', StatusTone.neutral, c.mutedGray),
    };

    return EditorialCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      group.name,
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$acceptedMemberCount anggota · $transactionCount transaksi',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              StatusPill(label: statusLabel, tone: statusTone),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            'Total pengeluaran grup',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 4),
          Text(
            RupiahFormatter.format(totalExpense, currency: group.currency),
            style: AppTypography.heroFigure(context, fontSize: 30),
          ),
          const SizedBox(height: 16),
          const Divider(),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Posisi saldo Anda',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      RupiahFormatter.format(
                        net,
                        signed: net != 0,
                        currency: group.currency,
                      ),
                      style: AppTypography.heroFigure(
                        context,
                        fontSize: 22,
                        color: netColor,
                      ),
                    ),
                  ],
                ),
              ),
              InkWell(
                onTap: () => context.push('/balances'),
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Telusuri saldo',
                        style: Theme.of(context).textTheme.labelMedium?.copyWith(
                              color: c.terracotta,
                            ),
                      ),
                      const SizedBox(width: 4),
                      Icon(LucideIcons.arrowRight, size: 14, color: c.terracotta),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _MiniStat(
                  label: 'Total dibayar',
                  value: RupiahFormatter.format(
                    myBalance?.totalPaid ?? 0,
                    currency: group.currency,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _MiniStat(
                  label: 'Total tanggungan',
                  value: RupiahFormatter.format(
                    myBalance?.totalShare ?? 0,
                    currency: group.currency,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: c.paper,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.labelSmall),
          const SizedBox(height: 3),
          Text(
            value,
            style: AppTypography.figure(context, fontSize: 14.5),
          ),
        ],
      ),
    );
  }
}

class _RecommendedTransfersPreview extends ConsumerWidget {
  const _RecommendedTransfersPreview({
    required this.group,
    required this.summary,
  });

  final GroupModel group;
  final GroupBalanceSummary? summary;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final transfers = summary?.recommendedTransfers ?? const [];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: 'Pembayaran disarankan',
          actionLabel: 'Kelola pelunasan',
          onAction: () => context.push('/settlements'),
        ),
        const SizedBox(height: 10),
        if (transfers.isEmpty)
          EditorialCard(
            backgroundColor: c.mutedBlueTint,
            borderColor: c.mutedBlue.withValues(alpha: 0.25),
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Icon(LucideIcons.check, size: 18, color: c.mutedBlue),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Semua saldo anggota seimbang. Tidak ada transfer yang diperlukan.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: c.ink,
                        ),
                  ),
                ),
              ],
            ),
          )
        else ...[
          EditorialCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < transfers.length && i < 3; i++) ...[
                  if (i > 0) const Divider(),
                  _TransferPreviewRow(
                    transfer: transfers[i],
                    currency: group.currency,
                    onRecord: () => showRecordSettlementSheet(
                      context,
                      ref,
                      group: group,
                      transfer: transfers[i],
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Saran transfer dihitung otomatis dan belum tercatat sebagai pembayaran aktual sebelum dikonfirmasi.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ],
    );
  }
}

class _TransferPreviewRow extends StatelessWidget {
  const _TransferPreviewRow({
    required this.transfer,
    required this.currency,
    required this.onRecord,
  });

  final RecommendedTransfer transfer;
  final String currency;
  final VoidCallback onRecord;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        transfer.fromDisplayName,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Icon(
                        LucideIcons.arrowRight,
                        size: 14,
                        color: c.mutedGray,
                      ),
                    ),
                    Flexible(
                      child: Text(
                        transfer.toDisplayName,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  RupiahFormatter.format(transfer.amount, currency: currency),
                  style: AppTypography.figure(
                    context,
                    fontSize: 15,
                    color: c.ink,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 36),
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            onPressed: onRecord,
            child: const Text('Catat'),
          ),
        ],
      ),
    );
  }
}

class _RecentExpensesSection extends StatelessWidget {
  const _RecentExpensesSection({
    required this.group,
    required this.expenses,
    required this.members,
  });

  final GroupModel group;
  final List<ExpenseWithShares> expenses;
  final List<GroupMemberModel> members;

  @override
  Widget build(BuildContext context) {
    final memberMap = {for (final m in members) m.userId: m};

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: 'Transaksi terbaru',
          actionLabel: 'Lihat semua',
          onAction: () => context.go('/transactions'),
        ),
        const SizedBox(height: 10),
        if (expenses.isEmpty)
          const EmptyStateView(
            icon: LucideIcons.receiptText,
            title: 'Belum ada pengeluaran',
            description:
                'Catat pengeluaran pertama seperti tiket masuk, makan, atau transportasi.',
          )
        else
          EditorialCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < expenses.length && i < 5; i++) ...[
                  if (i > 0) const Divider(),
                  _ExpensePreviewRow(
                    item: expenses[i],
                    currency: group.currency,
                    payerName: memberMap[expenses[i].expense.paidBy]
                            ?.displayName ??
                        'Anggota',
                    onTap: () =>
                        context.push('/expense/${expenses[i].expense.id}'),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _ExpensePreviewRow extends StatelessWidget {
  const _ExpensePreviewRow({
    required this.item,
    required this.currency,
    required this.payerName,
    required this.onTap,
  });

  final ExpenseWithShares item;
  final String currency;
  final String payerName;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final e = item.expense;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    e.title,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${DateFormatter.formatCompactDate(e.date)} · Dibayar $payerName · ${item.shares.length} peserta',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(
              RupiahFormatter.format(e.amount, currency: currency),
              style: AppTypography.figure(context, fontSize: 15),
            ),
          ],
        ),
      ),
    );
  }
}

