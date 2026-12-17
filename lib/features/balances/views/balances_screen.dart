import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/utils/date_formatter.dart';
import '../../../core/utils/rupiah_formatter.dart';
import '../../../core/widgets/editorial_card.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../../../core/widgets/member_avatar.dart';
import '../../../core/widgets/status_pill.dart';
import '../../../shared/enums/talangin_enums.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/app_typography.dart';
import '../../auth/viewmodels/auth_viewmodel.dart';
import '../../groups/viewmodels/groups_viewmodel.dart';
import '../models/balance_models.dart';
import '../viewmodels/balances_viewmodel.dart';

class BalancesScreen extends ConsumerWidget {
  const BalancesScreen({super.key, this.focusMemberId});

  final String? focusMemberId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final group = ref.watch(activeGroupProvider);
    final summaryAsync = ref.watch(activeGroupBalanceSummaryProvider);
    final currentUserId = ref.watch(authSessionProvider).value?.userId;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Ringkasan saldo'),
        actions: [
          if (group != null)
            TextButton(
              onPressed: () => context.push('/settlements'),
              child: const Text('Pelunasan'),
            ),
        ],
      ),
      body: group == null
          ? const Padding(
              padding: EdgeInsets.all(AppTheme.pagePadding),
              child: EmptyStateView(
                icon: LucideIcons.scale,
                title: 'Belum ada grup aktif',
                description: 'Pilih atau buat grup untuk melihat ringkasan saldo.',
              ),
            )
          : summaryAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Center(child: Text(err.toString())),
              data: (summary) {
                if (summary == null) return const SizedBox.shrink();

                final receivers = summary.memberBalances
                    .where((m) => m.direction == BalanceDirection.receiving)
                    .toList();
                final payers = summary.memberBalances
                    .where((m) => m.direction == BalanceDirection.paying)
                    .toList();
                final settled = summary.memberBalances
                    .where((m) => m.direction == BalanceDirection.settled)
                    .toList();

                return ListView(
                  padding: const EdgeInsets.fromLTRB(
                    AppTheme.pagePadding,
                    18,
                    AppTheme.pagePadding,
                    32,
                  ),
                  children: [
                    EditorialCard(
                      backgroundColor: summary.isAllSettled
                          ? c.mutedBlueTint
                          : c.surface,
                      borderColor: summary.isAllSettled
                          ? c.mutedBlue.withValues(alpha: 0.3)
                          : c.line,
                      child: Row(
                        children: [
                          Icon(
                            summary.isAllSettled
                                ? LucideIcons.check
                                : LucideIcons.scale,
                            size: 20,
                            color: summary.isAllSettled
                                ? c.mutedBlue
                                : c.terracotta,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  summary.isAllSettled
                                      ? 'Semua saldo grup seimbang'
                                      : 'Saldo belum selesai',
                                  style:
                                      Theme.of(context).textTheme.titleMedium,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  summary.isAllSettled
                                      ? 'Seluruh pengeluaran dan pelunasan sudah bernilai nol.'
                                      : 'Ketuk tiap anggota untuk menelusuri asal nominal hingga ke transaksi.',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (receivers.isNotEmpty) ...[
                      const SizedBox(height: AppTheme.sectionGap),
                      _BalanceGroupSection(
                        title: 'Berhak menerima',
                        balances: receivers,
                        currency: group.currency,
                        currentUserId: currentUserId,
                        focusMemberId: focusMemberId,
                      ),
                    ],
                    if (payers.isNotEmpty) ...[
                      const SizedBox(height: AppTheme.sectionGap),
                      _BalanceGroupSection(
                        title: 'Perlu membayar',
                        balances: payers,
                        currency: group.currency,
                        currentUserId: currentUserId,
                        focusMemberId: focusMemberId,
                      ),
                    ],
                    if (settled.isNotEmpty) ...[
                      const SizedBox(height: AppTheme.sectionGap),
                      _BalanceGroupSection(
                        title: 'Seimbang',
                        balances: settled,
                        currency: group.currency,
                        currentUserId: currentUserId,
                        focusMemberId: focusMemberId,
                      ),
                    ],
                  ],
                );
              },
            ),
    );
  }
}

class _BalanceGroupSection extends StatelessWidget {
  const _BalanceGroupSection({
    required this.title,
    required this.balances,
    required this.currency,
    required this.currentUserId,
    required this.focusMemberId,
  });

  final String title;
  final List<MemberBalance> balances;
  final String currency;
  final String? currentUserId;
  final String? focusMemberId;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 10),
        ...balances.map(
          (b) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _MemberBalanceCard(
              balance: b,
              currency: currency,
              isSelf: b.memberId == currentUserId,
              initiallyExpanded: b.memberId == focusMemberId,
            ),
          ),
        ),
      ],
    );
  }
}

class _MemberBalanceCard extends StatefulWidget {
  const _MemberBalanceCard({
    required this.balance,
    required this.currency,
    required this.isSelf,
    required this.initiallyExpanded,
  });

  final MemberBalance balance;
  final String currency;
  final bool isSelf;
  final bool initiallyExpanded;

  @override
  State<_MemberBalanceCard> createState() => _MemberBalanceCardState();
}

class _MemberBalanceCardState extends State<_MemberBalanceCard> {
  late bool _expanded = widget.initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final b = widget.balance;

    final netColor = switch (b.direction) {
      BalanceDirection.receiving => c.mutedBlue,
      BalanceDirection.paying => c.dustyRose,
      BalanceDirection.settled => c.mutedGray,
    };

    return EditorialCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          InkWell(
            onTap: () => setState(() => _expanded = !_expanded),
            borderRadius: BorderRadius.circular(AppTheme.cardRadius),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Row(
                    children: [
                      MemberAvatar(
                        displayName: b.displayName,
                        highlightSelf: widget.isSelf,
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
                                    b.displayName,
                                    overflow: TextOverflow.ellipsis,
                                    style:
                                        Theme.of(context).textTheme.titleMedium,
                                  ),
                                ),
                                if (widget.isSelf) ...[
                                  const SizedBox(width: 6),
                                  const StatusPill(
                                    label: 'Anda',
                                    tone: StatusTone.warning,
                                    compact: true,
                                  ),
                                ],
                              ],
                            ),
                            Text(
                              '@${b.username}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            RupiahFormatter.format(
                              b.netBalance,
                              signed: b.netBalance != 0,
                              currency: widget.currency,
                            ),
                            style: AppTypography.figure(
                              context,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: netColor,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _expanded ? 'Tutup rincian' : 'Telusuri asal',
                            style:
                                Theme.of(context).textTheme.labelSmall?.copyWith(
                                      color: c.terracotta,
                                    ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: c.paper,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _StatPair(
                          label: 'Dibayar',
                          value: RupiahFormatter.format(
                            b.totalPaid,
                            currency: widget.currency,
                          ),
                        ),
                        _StatPair(
                          label: 'Tanggungan',
                          value: RupiahFormatter.format(
                            b.totalShare,
                            currency: widget.currency,
                          ),
                        ),
                        if (b.settlementPaidOut > 0 || b.settlementReceivedIn > 0)
                          _StatPair(
                            label: 'Pelunasan',
                            value: RupiahFormatter.format(
                              b.settlementPaidOut - b.settlementReceivedIn,
                              signed: true,
                              currency: widget.currency,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_expanded) ...[
            const Divider(),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Asal perhitungan saldo',
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Saldo bersih = Dibayar (${RupiahFormatter.format(b.totalPaid, currency: widget.currency)}) − Tanggungan (${RupiahFormatter.format(b.totalShare, currency: widget.currency)})'
                    '${b.settlementPaidOut > 0 ? ' + Pelunasan dibayar (${RupiahFormatter.format(b.settlementPaidOut, currency: widget.currency)})' : ''}'
                    '${b.settlementReceivedIn > 0 ? ' − Pelunasan diterima (${RupiahFormatter.format(b.settlementReceivedIn, currency: widget.currency)})' : ''}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  if (b.traces.isEmpty)
                    Text(
                      'Belum ada transaksi terkait anggota ini.',
                      style: Theme.of(context).textTheme.bodySmall,
                    )
                  else
                    ...b.traces.map((t) {
                      final isPlus = t.kind == BalanceTraceKind.paidExpense ||
                          t.kind == BalanceTraceKind.settlementPaid;
                      final signPrefix = isPlus ? '+' : '−';
                      final isExpense =
                          t.kind == BalanceTraceKind.paidExpense ||
                              t.kind == BalanceTraceKind.owedShare;
                      return InkWell(
                        onTap: isExpense
                            ? () => context.push('/expense/${t.referenceId}')
                            : null,
                        borderRadius: BorderRadius.circular(8),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 7),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      t.title,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall,
                                    ),
                                    Text(
                                      '${DateFormatter.formatCompactDate(t.date)} · ${t.subtitle ?? ""}',
                                      style:
                                          Theme.of(context).textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '$signPrefix${RupiahFormatter.format(t.amount, currency: widget.currency)}',
                                style: AppTypography.figure(
                                  context,
                                  fontSize: 13.5,
                                  color: isPlus ? c.mutedBlue : c.dustyRose,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _StatPair extends StatelessWidget {
  const _StatPair({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelSmall),
        const SizedBox(height: 2),
        Text(
          value,
          style: AppTypography.figure(context, fontSize: 13),
        ),
      ],
    );
  }
}

