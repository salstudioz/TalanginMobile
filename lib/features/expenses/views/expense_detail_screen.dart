import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../core/utils/rupiah_formatter.dart';
import '../../../core/widgets/editorial_card.dart';
import '../../../core/widgets/member_avatar.dart';
import '../../../core/widgets/status_pill.dart';
import '../../../core/widgets/talangin_button.dart';
import '../../../shared/enums/talangin_enums.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/app_typography.dart';
import '../../auth/viewmodels/auth_viewmodel.dart';
import '../../groups/viewmodels/groups_viewmodel.dart';
import '../../members/models/member_models.dart';
import '../../members/viewmodels/members_viewmodel.dart';
import '../viewmodels/expenses_viewmodel.dart';

class ExpenseDetailScreen extends ConsumerWidget {
  const ExpenseDetailScreen({super.key, required this.expenseId});

  final String expenseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final detailAsync = ref.watch(expenseDetailProvider(expenseId));
    final group = ref.watch(activeGroupProvider);
    final members =
        ref.watch(activeGroupMembersProvider).value ?? const <GroupMemberModel>[];
    final session = ref.watch(authSessionProvider).value;
    final isAdmin = ref.watch(isCurrentUserGroupAdminProvider);

    final memberMap = {for (final m in members) m.userId: m};

    return Scaffold(
      appBar: AppBar(title: const Text('Detail transaksi')),
      body: detailAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Padding(
          padding: const EdgeInsets.all(AppTheme.pagePadding),
          child: EditorialCard(
            backgroundColor: c.dustyRoseTint,
            child: Text(err.toString()),
          ),
        ),
        data: (item) {
          final exp = item.expense;
          final currency = group?.currency ?? 'IDR';
          final payer = memberMap[exp.paidBy];
          final creator = memberMap[exp.createdBy];
          final canEdit =
              session != null && (exp.createdBy == session.userId || isAdmin);

          return ListView(
            padding: const EdgeInsets.fromLTRB(
              AppTheme.pagePadding,
              18,
              AppTheme.pagePadding,
              32,
            ),
            children: [
              EditorialCard(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        StatusPill(
                          label: exp.splitMethod.label,
                          tone: StatusTone.neutral,
                        ),
                        const SizedBox(width: 8),
                        if (exp.syncStatus != SyncStatus.synced)
                          StatusPill(
                            label: exp.syncStatus.label,
                            tone: exp.syncStatus == SyncStatus.conflict
                                ? StatusTone.negative
                                : StatusTone.warning,
                          ),
                        const Spacer(),
                        Text(
                          'v${exp.version}',
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      exp.title,
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      RupiahFormatter.format(exp.amount, currency: currency),
                      style: AppTypography.heroFigure(context, fontSize: 30),
                    ),
                    const SizedBox(height: 16),
                    const Divider(),
                    const SizedBox(height: 12),
                    _DetailRow(
                      label: 'Dibayar oleh',
                      value: payer != null
                          ? '${payer.displayName} (@${payer.username})'
                          : exp.paidBy,
                    ),
                    const SizedBox(height: 8),
                    _DetailRow(
                      label: 'Tanggal',
                      value: DateFormatter.formatShortDate(exp.date),
                    ),
                    const SizedBox(height: 8),
                    _DetailRow(
                      label: 'Dicatat oleh',
                      value: creator?.displayName ?? exp.createdBy,
                    ),
                    if (exp.note != null && exp.note!.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      _DetailRow(label: 'Catatan', value: exp.note!),
                    ],
                  ],
                ),
              ),
              if (!item.payerIsParticipant) ...[
                const SizedBox(height: 12),
                EditorialCard(
                  backgroundColor: c.terracottaTint,
                  borderColor: c.terracotta.withValues(alpha: 0.3),
                  padding: const EdgeInsets.all(14),
                  child: Text(
                    '${payer?.displayName ?? "Pembayar"} membayar transaksi ini tetapi tidak ikut dalam daftar peserta tanggungan.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: c.ink,
                        ),
                  ),
                ),
              ],
              const SizedBox(height: AppTheme.sectionGap),
              Text(
                'Rincian tanggungan (${item.shares.length} peserta)',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 10),
              EditorialCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (var i = 0; i < item.shares.length; i++) ...[
                      if (i > 0) const Divider(),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        child: Row(
                          children: [
                            MemberAvatar(
                              displayName:
                                  memberMap[item.shares[i].memberId]?.displayName ??
                                      'Anggota',
                              size: 34,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    memberMap[item.shares[i].memberId]
                                            ?.displayName ??
                                        item.shares[i].memberId,
                                    style:
                                        Theme.of(context).textTheme.titleSmall,
                                  ),
                                  Text(
                                    '@${memberMap[item.shares[i].memberId]?.username ?? ""}',
                                    style:
                                        Theme.of(context).textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              RupiahFormatter.format(
                                item.shares[i].shareAmount,
                                currency: currency,
                              ),
                              style: AppTypography.figure(context, fontSize: 15),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 24),
              if (canEdit)
                Row(
                  children: [
                    Expanded(
                      child: TalanginButton.secondary(
                        label: 'Hapus',
                        icon: LucideIcons.trash2,
                        onPressed: () =>
                            _confirmDelete(context, ref, exp.id, exp.version),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TalanginButton.primary(
                        label: 'Ubah',
                        icon: LucideIcons.pencil,
                        onPressed: () =>
                            context.push('/expense/${exp.id}/edit'),
                      ),
                    ),
                  ],
                )
              else
                EditorialCard(
                  backgroundColor: c.paper,
                  padding: const EdgeInsets.all(14),
                  child: Text(
                    'Hanya pembuat transaksi atau admin grup yang dapat mengubah atau menghapus pengeluaran ini.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    String id,
    int version,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus pengeluaran?'),
        content: const Text(
          'Saldo anggota dan rekomendasi transfer akan dihitung ulang secara otomatis.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: ctx.colors.dustyRose,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref.read(expenseActionViewModelProvider.notifier).deleteExpense(
            expenseId: id,
            expectedVersion: version,
          );
      if (context.mounted) context.pop();
    } on AppException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 110,
          child: Text(label, style: Theme.of(context).textTheme.bodySmall),
        ),
        Expanded(
          child: Text(
            value,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w500,
                ),
          ),
        ),
      ],
    );
  }
}

