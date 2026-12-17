import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/utils/date_formatter.dart';
import '../../../core/utils/rupiah_formatter.dart';
import '../../../core/widgets/editorial_card.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../../../core/widgets/status_pill.dart';
import '../../../core/widgets/sync_banner.dart';
import '../../../shared/enums/talangin_enums.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/app_typography.dart';
import '../../groups/viewmodels/groups_viewmodel.dart';
import '../../members/models/member_models.dart';
import '../../members/viewmodels/members_viewmodel.dart';
import '../../settlements/models/settlement_models.dart';
import '../../settlements/viewmodels/settlements_viewmodel.dart';
import '../../settlements/views/settlements_screen.dart';
import '../models/expense_models.dart';
import '../viewmodels/expenses_viewmodel.dart';

enum _HistoryTab { expenses, settlements }

enum _DatePreset { all, last7Days, last30Days, custom }

class TransactionsScreen extends ConsumerStatefulWidget {
  const TransactionsScreen({super.key});

  @override
  ConsumerState<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends ConsumerState<TransactionsScreen> {
  _HistoryTab _tab = _HistoryTab.expenses;
  _DatePreset _datePreset = _DatePreset.all;
  DateTimeRange? _customRange;
  String? _memberFilterId;
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool _matchesDate(DateTime dt) {
    final local = dt.toLocal();
    final now = DateTime.now();
    switch (_datePreset) {
      case _DatePreset.all:
        return true;
      case _DatePreset.last7Days:
        return local.isAfter(now.subtract(const Duration(days: 7)));
      case _DatePreset.last30Days:
        return local.isAfter(now.subtract(const Duration(days: 30)));
      case _DatePreset.custom:
        if (_customRange == null) return true;
        final start = DateTime(
          _customRange!.start.year,
          _customRange!.start.month,
          _customRange!.start.day,
        );
        final end = DateTime(
          _customRange!.end.year,
          _customRange!.end.month,
          _customRange!.end.day,
          23,
          59,
          59,
        );
        return !local.isBefore(start) && !local.isAfter(end);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final group = ref.watch(activeGroupProvider);
    final members =
        ref.watch(activeGroupMembersProvider).value ?? const <GroupMemberModel>[];
    final expenses =
        ref.watch(activeGroupExpensesProvider).value ?? const <ExpenseWithShares>[];
    final settlements =
        ref.watch(activeGroupSettlementsProvider).value ?? const <SettlementModel>[];

    final memberNames = {for (final m in members) m.userId: m.displayName};
    final query = _searchController.text.trim().toLowerCase();

    final filteredExpenses = expenses.where((item) {
      final e = item.expense;
      if (!_matchesDate(e.date)) return false;
      if (_memberFilterId != null &&
          e.paidBy != _memberFilterId &&
          !item.shares.any((s) => s.memberId == _memberFilterId)) {
        return false;
      }
      if (query.isNotEmpty && !e.title.toLowerCase().contains(query)) {
        return false;
      }
      return true;
    }).toList();

    final filteredSettlements = settlements.where((s) {
      if (!_matchesDate(s.paidAt ?? s.createdAt)) return false;
      if (_memberFilterId != null &&
          s.fromMember != _memberFilterId &&
          s.toMember != _memberFilterId) {
        return false;
      }
      if (query.isNotEmpty) {
        final from = (memberNames[s.fromMember] ?? '').toLowerCase();
        final to = (memberNames[s.toMember] ?? '').toLowerCase();
        if (!from.contains(query) && !to.contains(query)) return false;
      }
      return true;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Transaksi'),
        actions: [
          if (group != null)
            IconButton(
              onPressed: () => context.push(
                _tab == _HistoryTab.expenses ? '/expense/new' : '/settlements',
              ),
              icon: Icon(
                _tab == _HistoryTab.expenses
                    ? LucideIcons.plus
                    : LucideIcons.arrowLeftRight,
              ),
              tooltip: _tab == _HistoryTab.expenses
                  ? 'Tambah pengeluaran'
                  : 'Kelola pelunasan',
            ),
        ],
      ),
      body: group == null
          ? const Padding(
              padding: EdgeInsets.all(AppTheme.pagePadding),
              child: EmptyStateView(
                icon: LucideIcons.receiptText,
                title: 'Belum ada grup aktif',
                description:
                    'Pilih atau buat grup untuk melihat riwayat pengeluaran dan pelunasan.',
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(
                AppTheme.pagePadding,
                16,
                AppTheme.pagePadding,
                32,
              ),
              children: [
                const SyncBanner(),
                SegmentedButton<_HistoryTab>(
                  segments: [
                    ButtonSegment(
                      value: _HistoryTab.expenses,
                      label: Text('Pengeluaran (${expenses.length})'),
                    ),
                    ButtonSegment(
                      value: _HistoryTab.settlements,
                      label: Text('Pelunasan (${settlements.length})'),
                    ),
                  ],
                  selected: {_tab},
                  onSelectionChanged: (sel) => setState(() => _tab = sel.first),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _searchController,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: _tab == _HistoryTab.expenses
                        ? 'Cari nama pengeluaran...'
                        : 'Cari nama anggota pelunasan...',
                    prefixIcon: const Icon(LucideIcons.search, size: 18),
                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                            onPressed: () =>
                                setState(() => _searchController.clear()),
                            icon: const Icon(LucideIcons.x, size: 16),
                          )
                        : null,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _FilterChip(
                      label: 'Semua waktu',
                      selected: _datePreset == _DatePreset.all,
                      onTap: () =>
                          setState(() => _datePreset = _DatePreset.all),
                    ),
                    _FilterChip(
                      label: '7 hari',
                      selected: _datePreset == _DatePreset.last7Days,
                      onTap: () => setState(
                        () => _datePreset = _DatePreset.last7Days,
                      ),
                    ),
                    _FilterChip(
                      label: '30 hari',
                      selected: _datePreset == _DatePreset.last30Days,
                      onTap: () => setState(
                        () => _datePreset = _DatePreset.last30Days,
                      ),
                    ),
                    _FilterChip(
                      label: _datePreset == _DatePreset.custom &&
                              _customRange != null
                          ? '${DateFormatter.formatCompactDate(_customRange!.start)}–${DateFormatter.formatCompactDate(_customRange!.end)}'
                          : 'Pilih tanggal',
                      selected: _datePreset == _DatePreset.custom,
                      onTap: () async {
                        final picked = await showDateRangePicker(
                          context: context,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2035),
                          initialDateRange: _customRange,
                        );
                        if (picked != null) {
                          setState(() {
                            _customRange = picked;
                            _datePreset = _DatePreset.custom;
                          });
                        }
                      },
                    ),
                    PopupMenuButton<String?>(
                      onSelected: (v) => setState(() => _memberFilterId = v),
                      itemBuilder: (_) => [
                        const PopupMenuItem<String?>(
                          value: null,
                          child: Text('Semua anggota'),
                        ),
                        ...members
                            .where((m) => m.canAppearInLedger)
                            .map(
                              (m) => PopupMenuItem<String?>(
                                value: m.userId,
                                child: Text(m.displayName),
                              ),
                            ),
                      ],
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: _memberFilterId != null
                              ? c.terracottaTint
                              : c.surface,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: _memberFilterId != null
                                ? c.terracotta
                                : c.line,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _memberFilterId != null
                                  ? (memberNames[_memberFilterId!] ??
                                      'Anggota')
                                  : 'Semua anggota',
                              style: Theme.of(context)
                                  .textTheme
                                  .labelMedium
                                  ?.copyWith(
                                    color: _memberFilterId != null
                                        ? c.terracotta
                                        : c.ink,
                                  ),
                            ),
                            const SizedBox(width: 4),
                            Icon(
                              LucideIcons.chevronDown,
                              size: 14,
                              color: c.mutedGray,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (_tab == _HistoryTab.expenses) ...[
                  if (filteredExpenses.isEmpty)
                    EmptyStateView(
                      icon: LucideIcons.receiptText,
                      title: 'Tidak ada pengeluaran ditemukan',
                      description: expenses.isEmpty
                          ? 'Belum ada pengeluaran dicatat di grup ini.'
                          : 'Coba ubah filter tanggal atau anggota.',
                      actionLabel: expenses.isEmpty ? 'Tambah pengeluaran' : null,
                      onAction: expenses.isEmpty
                          ? () => context.push('/expense/new')
                          : null,
                    )
                  else
                    EditorialCard(
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          for (var i = 0; i < filteredExpenses.length; i++) ...[
                            if (i > 0) const Divider(),
                            _ExpenseListTile(
                              item: filteredExpenses[i],
                              currency: group.currency,
                              payerName:
                                  memberNames[filteredExpenses[i].expense.paidBy] ??
                                      'Anggota',
                              onTap: () => context.push(
                                '/expense/${filteredExpenses[i].expense.id}',
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                ] else ...[
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () => context.push('/settlements'),
                      icon: const Icon(LucideIcons.arrowLeftRight, size: 15),
                      label: const Text('Buka halaman penyelesaian'),
                    ),
                  ),
                  const SizedBox(height: 4),
                  if (filteredSettlements.isEmpty)
                    EmptyStateView(
                      icon: LucideIcons.history,
                      title: 'Belum ada riwayat pelunasan',
                      description:
                          'Pelunasan dicatat terpisah dari pengeluaran agar arus biaya tetap jelas.',
                      actionLabel: 'Lihat rekomendasi transfer',
                      onAction: () => context.push('/settlements'),
                    )
                  else
                    ...filteredSettlements.map(
                      (s) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: SettlementHistoryCard(
                          settlement: s,
                          currency: group.currency,
                          fromName: memberNames[s.fromMember] ?? 'Anggota',
                          toName: memberNames[s.toMember] ?? 'Anggota',
                        ),
                      ),
                    ),
                ],
              ],
            ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? c.terracottaTint : c.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: selected ? c.terracotta : c.line),
        ),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: selected ? c.terracotta : c.ink,
              ),
        ),
      ),
    );
  }
}

class _ExpenseListTile extends StatelessWidget {
  const _ExpenseListTile({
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
    final c = context.colors;
    final e = item.expense;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          e.title,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      if (e.syncStatus != SyncStatus.synced) ...[
                        const SizedBox(width: 6),
                        StatusPill(
                          label: e.syncStatus.label,
                          tone: e.syncStatus == SyncStatus.conflict
                              ? StatusTone.negative
                              : StatusTone.warning,
                          compact: true,
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${DateFormatter.formatShortDate(e.date)} · Dibayar $payerName',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${item.shares.length} peserta · ${e.splitMethod.label}'
                    '${!item.payerIsParticipant ? " · Pembayar tidak ikut" : ""}',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: c.mutedGray,
                        ),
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
