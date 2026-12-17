import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../core/utils/rupiah_formatter.dart';
import '../../../core/widgets/editorial_card.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../../../core/widgets/section_header.dart';
import '../../../core/widgets/status_pill.dart';
import '../../../core/widgets/talangin_button.dart';
import '../../../shared/enums/talangin_enums.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/app_typography.dart';
import '../../auth/viewmodels/auth_viewmodel.dart';
import '../../balances/domain/balance_calculator.dart';
import '../../balances/models/balance_models.dart';
import '../../balances/viewmodels/balances_viewmodel.dart';
import '../../groups/models/group_models.dart';
import '../../groups/viewmodels/groups_viewmodel.dart';
import '../../members/models/member_models.dart';
import '../../members/viewmodels/members_viewmodel.dart';
import '../models/settlement_models.dart';
import '../viewmodels/settlements_viewmodel.dart';

Future<void> showRecordSettlementSheet(
  BuildContext context,
  WidgetRef _, {
  required GroupModel group,
  required RecommendedTransfer transfer,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _RecordSettlementSheet(group: group, transfer: transfer),
  );
}

Future<void> showManualTransferSheet(
  BuildContext context, {
  required GroupModel group,
  required List<GroupMemberModel> members,
  required GroupBalanceSummary? summary,
  String? currentUserId,
  String? initialFromMemberId,
  String? initialToMemberId,
  int? initialAmount,
}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  await showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _ManualTransferSheet(
      group: group,
      members: members,
      summary: summary,
      currentUserId: currentUserId,
      initialFromMemberId: initialFromMemberId,
      initialToMemberId: initialToMemberId,
      initialAmount: initialAmount,
      messenger: messenger,
    ),
  );
}

Future<void> showSplitIndividualPaymentSheet(
  BuildContext context, {
  required GroupModel group,
  required IndividualPayablePlan plan,
  required GroupBalanceSummary summary,
}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  await showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _SplitIndividualPaymentSheet(
      group: group,
      plan: plan,
      summary: summary,
      messenger: messenger,
    ),
  );
}

class SettlementsScreen extends ConsumerStatefulWidget {
  const SettlementsScreen({super.key});

  @override
  ConsumerState<SettlementsScreen> createState() => _SettlementsScreenState();
}

class _SettlementsScreenState extends ConsumerState<SettlementsScreen> {
  bool _individualMode = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final group = ref.watch(activeGroupProvider);
    final summary = ref.watch(activeGroupBalanceSummaryProvider).value;
    final members =
        ref.watch(activeGroupMembersProvider).value ?? const <GroupMemberModel>[];
    final settlements =
        ref.watch(activeGroupSettlementsProvider).value ?? const <SettlementModel>[];
    final currentUserId = ref.watch(authSessionProvider).value?.userId;

    final acceptedMembers =
        members.where((m) => m.isAccepted).toList(growable: false);
    final memberNames = {for (final m in members) m.userId: m.displayName};
    final individualPlans = summary == null
        ? const <IndividualPayablePlan>[]
        : BalanceCalculator.buildIndividualPlans(summary);

    return Scaffold(
      appBar: AppBar(title: const Text('Penyelesaian pembayaran')),
      body: group == null
          ? const Padding(
              padding: EdgeInsets.all(AppTheme.pagePadding),
              child: EmptyStateView(
                icon: LucideIcons.arrowLeftRight,
                title: 'Belum ada grup aktif',
                description:
                    'Pilih grup terlebih dahulu untuk mengelola pelunasan.',
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(
                AppTheme.pagePadding,
                18,
                AppTheme.pagePadding,
                32,
              ),
              children: [
                if (acceptedMembers.length >= 2) ...[
                  TalanginButton.primary(
                    label: 'Catat bayar antar anggota (X → Y)',
                    icon: LucideIcons.arrowLeftRight,
                    onPressed: () => showManualTransferSheet(
                      context,
                      group: group,
                      members: acceptedMembers,
                      summary: summary,
                      currentUserId: currentUserId,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Catat pembayaran langsung kapan saja, termasuk di tengah perjalanan sebelum semua transaksi selesai.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: c.mutedGray,
                        ),
                  ),
                  const SizedBox(height: AppTheme.sectionGap),
                ],
                const SectionHeader(title: 'Opsi pembayaran'),
                const SizedBox(height: 10),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: false, label: Text('Disarankan')),
                    ButtonSegment(value: true, label: Text('Per individu')),
                  ],
                  selected: {_individualMode},
                  onSelectionChanged: (s) {
                    setState(() => _individualMode = s.first);
                  },
                ),
                const SizedBox(height: 8),
                Text(
                  _individualMode
                      ? 'Lihat kewajiban tiap pembayar dan pilih pecah pembayaran ke beberapa penerima sekaligus dengan perhitungan sisa otomatis.'
                      : 'Rekomendasi transfer paling ringkas dari sisa saldo saat ini. Menandai pembayaran akan langsung memperbarui semua saldo.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                if (summary == null || summary.recommendedTransfers.isEmpty)
                  const EmptyStateView(
                    icon: LucideIcons.check,
                    title: 'Tidak ada selisih tersisa',
                    description:
                        'Semua anggota sudah seimbang. Anda tetap bisa mencatat transfer manual di atas bila diperlukan.',
                  )
                else if (!_individualMode)
                  EditorialCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        for (var i = 0;
                            i < summary.recommendedTransfers.length;
                            i++) ...[
                          if (i > 0) const Divider(),
                          _RecommendedRow(
                            transfer: summary.recommendedTransfers[i],
                            currency: group.currency,
                            onConfirm: () => showRecordSettlementSheet(
                              context,
                              ref,
                              group: group,
                              transfer: summary.recommendedTransfers[i],
                            ),
                          ),
                        ],
                      ],
                    ),
                  )
                else
                  Column(
                    children: individualPlans
                        .map(
                          (plan) => Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: _IndividualPlanCard(
                              plan: plan,
                              currency: group.currency,
                              onConfigureSplit: () =>
                                  showSplitIndividualPaymentSheet(
                                context,
                                group: group,
                                plan: plan,
                                summary: summary,
                              ),
                              onQuickPayCreditor: (creditor, suggestedAmount) =>
                                  showManualTransferSheet(
                                context,
                                group: group,
                                members: acceptedMembers,
                                summary: summary,
                                currentUserId: currentUserId,
                                initialFromMemberId: plan.payer.memberId,
                                initialToMemberId: creditor.memberId,
                                initialAmount: suggestedAmount,
                              ),
                            ),
                          ),
                        )
                        .toList(),
                  ),
                const SizedBox(height: AppTheme.sectionGap),
                const SectionHeader(title: 'Riwayat & status pelunasan'),
                const SizedBox(height: 10),
                if (settlements.isEmpty)
                  const EmptyStateView(
                    icon: LucideIcons.history,
                    title: 'Belum ada pelunasan tercatat',
                    description:
                        'Pembayaran penuh, sebagian, atau transfer langsung yang dikonfirmasi akan muncul terpisah di sini.',
                  )
                else
                  ...settlements.map(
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
            ),
    );
  }
}

class _IndividualPlanCard extends StatelessWidget {
  const _IndividualPlanCard({
    required this.plan,
    required this.currency,
    required this.onConfigureSplit,
    required this.onQuickPayCreditor,
  });

  final IndividualPayablePlan plan;
  final String currency;
  final VoidCallback onConfigureSplit;
  final void Function(CreditorReceivable creditor, int suggestedAmount)
      onQuickPayCreditor;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return EditorialCard(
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
                      plan.payer.displayName,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    Text(
                      '@${plan.payer.username}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    'Perlu membayar',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                  Text(
                    RupiahFormatter.format(plan.totalOwed, currency: currency),
                    style: AppTypography.figure(
                      context,
                      fontSize: 16.5,
                      fontWeight: FontWeight.w700,
                      color: c.dustyRose,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(),
          const SizedBox(height: 8),
          Text(
            'Pilihan penerima yang berhak menerima pembayaran:',
            style: Theme.of(context).textTheme.labelSmall,
          ),
          const SizedBox(height: 8),
          for (final creditor in plan.creditors) ...[
            Builder(
              builder: (context) {
                final greedyAmt = plan.suggestedByGreedy[creditor.memberId] ?? 0;
                final maxSafe = plan.totalOwed < creditor.remainingReceivable
                    ? plan.totalOwed
                    : creditor.remainingReceivable;
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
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
                                    creditor.displayName,
                                    overflow: TextOverflow.ellipsis,
                                    style:
                                        Theme.of(context).textTheme.titleSmall,
                                  ),
                                ),
                                if (greedyAmt > 0) ...[
                                  const SizedBox(width: 6),
                                  StatusPill(
                                    label:
                                        'Saran ${RupiahFormatter.format(greedyAmt, currency: currency)}',
                                    tone: StatusTone.positive,
                                    compact: true,
                                  ),
                                ],
                              ],
                            ),
                            Text(
                              'Berhak menerima ${RupiahFormatter.format(creditor.remainingReceivable, currency: currency)}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 34),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                        ),
                        onPressed: () => onQuickPayCreditor(
                          creditor,
                          greedyAmt > 0 ? greedyAmt : maxSafe,
                        ),
                        child: const Text('Bayar'),
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
          const SizedBox(height: 12),
          TalanginButton.secondary(
            label: 'Atur / pecah pembayaran ${plan.payer.displayName}',
            icon: LucideIcons.split,
            onPressed: onConfigureSplit,
          ),
        ],
      ),
    );
  }
}

class _RecordSettlementSheet extends ConsumerStatefulWidget {
  const _RecordSettlementSheet({
    required this.group,
    required this.transfer,
  });

  final GroupModel group;
  final RecommendedTransfer transfer;

  @override
  ConsumerState<_RecordSettlementSheet> createState() =>
      _RecordSettlementSheetState();
}

class _RecordSettlementSheetState
    extends ConsumerState<_RecordSettlementSheet> {
  bool _isPartial = false;
  late final TextEditingController _amountController;
  final _noteController = TextEditingController();
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _amountController = TextEditingController(
      text: RupiahFormatter.formatDigits(widget.transfer.amount),
    );
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final transfer = widget.transfer;
    final paidAmount = _isPartial
        ? (RupiahFormatter.tryParseInt(_amountController.text) ?? 0)
        : transfer.amount;
    if (paidAmount <= 0 || paidAmount > transfer.amount) {
      setState(() {
        _error =
            'Nominal harus antara Rp1 dan ${RupiahFormatter.format(transfer.amount, currency: widget.group.currency)}.';
      });
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(settlementActionViewModelProvider.notifier).recordSettlement(
            groupId: widget.group.id,
            fromMember: transfer.fromMemberId,
            toMember: transfer.toMemberId,
            targetAmount: transfer.amount,
            paidAmount: paidAmount,
            note: _noteController.text,
          );
      if (mounted) Navigator.pop(context);
    } on AppException catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final c = context.colors;
    final transfer = widget.transfer;
    final parsedPaid = _isPartial
        ? (RupiahFormatter.tryParseInt(_amountController.text) ?? 0)
        : transfer.amount;
    final remaining = (transfer.amount - parsedPaid).clamp(0, transfer.amount);

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 18, 20, 20 + bottomInset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Konfirmasi pelunasan',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 6),
          Text(
            '${transfer.fromDisplayName} -> ${transfer.toDisplayName} · Tagihan ${RupiahFormatter.format(transfer.amount, currency: widget.group.currency)}',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 16),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('Bayar penuh')),
              ButtonSegment(value: true, label: Text('Bayar sebagian')),
            ],
            selected: {_isPartial},
            onSelectionChanged: (s) {
              setState(() {
                _isPartial = s.first;
                _error = null;
                if (!_isPartial) {
                  _amountController.text =
                      RupiahFormatter.formatDigits(transfer.amount);
                } else {
                  _amountController.clear();
                }
              });
            },
          ),
          if (_isPartial) ...[
            const SizedBox(height: 14),
            TextField(
              controller: _amountController,
              keyboardType: TextInputType.number,
              inputFormatters: [RupiahInputFormatter()],
              onChanged: (_) => setState(() => _error = null),
              decoration: InputDecoration(
                labelText: 'Nominal yang dibayar sekarang',
                prefixText:
                    '${widget.group.currency == "IDR" ? "Rp" : "${widget.group.currency} "} ',
                helperText:
                    'Sisa kewajiban setelah pembayaran ini: ${RupiahFormatter.format(remaining, currency: widget.group.currency)}',
              ),
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            controller: _noteController,
            decoration: const InputDecoration(
              labelText: 'Catatan (opsional)',
              hintText: 'Mis. transfer BCA / tunai',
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
          const SizedBox(height: 18),
          TalanginButton.primary(
            label: _isPartial
                ? 'Simpan pelunasan sebagian'
                : 'Tandai sudah dibayar',
            isLoading: _saving,
            onPressed: _save,
          ),
        ],
      ),
    );
  }
}

class _ManualTransferSheet extends ConsumerStatefulWidget {
  const _ManualTransferSheet({
    required this.group,
    required this.members,
    required this.summary,
    this.currentUserId,
    this.initialFromMemberId,
    this.initialToMemberId,
    this.initialAmount,
    this.messenger,
  });

  final GroupModel group;
  final List<GroupMemberModel> members;
  final GroupBalanceSummary? summary;
  final String? currentUserId;
  final String? initialFromMemberId;
  final String? initialToMemberId;
  final int? initialAmount;
  final ScaffoldMessengerState? messenger;

  @override
  ConsumerState<_ManualTransferSheet> createState() =>
      _ManualTransferSheetState();
}

class _ManualTransferSheetState extends ConsumerState<_ManualTransferSheet> {
  late String _fromMemberId;
  late String _toMemberId;
  late final TextEditingController _amountCtrl;
  final _noteCtrl = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final ids = widget.members.map((m) => m.userId).toList();
    if (widget.initialFromMemberId != null &&
        ids.contains(widget.initialFromMemberId)) {
      _fromMemberId = widget.initialFromMemberId!;
    } else if (widget.currentUserId != null &&
        ids.contains(widget.currentUserId)) {
      _fromMemberId = widget.currentUserId!;
    } else {
      _fromMemberId = ids.first;
    }

    if (widget.initialToMemberId != null &&
        ids.contains(widget.initialToMemberId) &&
        widget.initialToMemberId != _fromMemberId) {
      _toMemberId = widget.initialToMemberId!;
    } else {
      _toMemberId = ids.firstWhere((id) => id != _fromMemberId);
    }

    _amountCtrl = TextEditingController(
      text: widget.initialAmount != null && widget.initialAmount! > 0
          ? RupiahFormatter.formatDigits(widget.initialAmount!)
          : '',
    );
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final amount = RupiahFormatter.tryParseInt(_amountCtrl.text) ?? 0;
    if (_fromMemberId == _toMemberId) {
      setState(() => _error = 'Pembayar dan penerima tidak boleh sama.');
      return;
    }
    if (amount <= 0) {
      setState(() => _error = 'Masukkan nominal pembayaran lebih dari Rp0.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(settlementActionViewModelProvider.notifier).recordSettlement(
            groupId: widget.group.id,
            fromMember: _fromMemberId,
            toMember: _toMemberId,
            targetAmount: amount,
            paidAmount: amount,
            note: _noteCtrl.text.trim().isEmpty
                ? 'Pembayaran langsung'
                : _noteCtrl.text.trim(),
          );
      if (mounted) {
        Navigator.pop(context);
        widget.messenger?.showSnackBar(
          SnackBar(
            content: Text(
              'Pembayaran ${RupiahFormatter.format(amount, currency: widget.group.currency)} dicatat.',
            ),
          ),
        );
      }
    } on AppException catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final amount = RupiahFormatter.tryParseInt(_amountCtrl.text) ?? 0;

    final fromBal = widget.summary?.balanceFor(_fromMemberId)?.netBalance ?? 0;
    final toBal = widget.summary?.balanceFor(_toMemberId)?.netBalance ?? 0;
    final preview = widget.summary == null || amount <= 0
        ? null
        : BalanceCalculator.previewAfterTransfers(
            summary: widget.summary!,
            fromMemberId: _fromMemberId,
            paymentsToRecipients: {_toMemberId: amount},
          );

    final fromName = widget.members
        .firstWhere((m) => m.userId == _fromMemberId)
        .displayName;
    final toName =
        widget.members.firstWhere((m) => m.userId == _toMemberId).displayName;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 18, 20, 20 + bottomInset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Catat pembayaran antar anggota',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 6),
          Text(
            'Catat ketika satu anggota membayar atau menyerahkan uang ke anggota lain kapan saja. Saldo seluruh grup otomatis disesuaikan.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            initialValue: _fromMemberId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Dari (yang membayar)'),
            items: widget.members
                .map(
                  (m) => DropdownMenuItem(
                    value: m.userId,
                    child: Text(
                      '${m.displayName} (@${m.username})',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                )
                .toList(),
            onChanged: (v) {
              if (v == null) return;
              setState(() {
                _fromMemberId = v;
                if (_toMemberId == _fromMemberId) {
                  _toMemberId = widget.members
                      .firstWhere((m) => m.userId != _fromMemberId)
                      .userId;
                }
                _error = null;
              });
            },
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _toMemberId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Ke (yang menerima)'),
            items: widget.members
                .where((m) => m.userId != _fromMemberId)
                .map(
                  (m) => DropdownMenuItem(
                    value: m.userId,
                    child: Text(
                      '${m.displayName} (@${m.username})',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                )
                .toList(),
            onChanged: (v) {
              if (v == null) return;
              setState(() {
                _toMemberId = v;
                _error = null;
              });
            },
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _amountCtrl,
            keyboardType: TextInputType.number,
            inputFormatters: [RupiahInputFormatter()],
            onChanged: (_) => setState(() => _error = null),
            decoration: InputDecoration(
              labelText: 'Nominal dibayar',
              prefixText:
                  '${widget.group.currency == "IDR" ? "Rp" : "${widget.group.currency} "} ',
            ),
          ),
          if (fromBal < 0 || toBal > 0) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (fromBal < 0)
                  ActionChip(
                    label: Text(
                      'Kewajiban $fromName: ${RupiahFormatter.format(-fromBal, currency: widget.group.currency)}',
                    ),
                    onPressed: () {
                      setState(() {
                        _amountCtrl.text = RupiahFormatter.formatDigits(-fromBal);
                        _error = null;
                      });
                    },
                  ),
                if (toBal > 0)
                  ActionChip(
                    label: Text(
                      'Hak $toName: ${RupiahFormatter.format(toBal, currency: widget.group.currency)}',
                    ),
                    onPressed: () {
                      setState(() {
                        _amountCtrl.text = RupiahFormatter.formatDigits(toBal);
                        _error = null;
                      });
                    },
                  ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            controller: _noteCtrl,
            decoration: const InputDecoration(
              labelText: 'Catatan (opsional)',
              hintText: 'Mis. talangan di tengah perjalanan',
            ),
          ),
          const SizedBox(height: 12),
          EditorialCard(
            backgroundColor: c.paper,
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Dampak ke saldo bersih',
                  style: Theme.of(context).textTheme.labelSmall,
                ),
                const SizedBox(height: 6),
                Text(
                  preview == null
                      ? '$fromName: ${RupiahFormatter.format(fromBal, signed: fromBal != 0, currency: widget.group.currency)} · $toName: ${RupiahFormatter.format(toBal, signed: toBal != 0, currency: widget.group.currency)}'
                      : '$fromName: ${RupiahFormatter.format(fromBal, signed: fromBal != 0, currency: widget.group.currency)} → ${RupiahFormatter.format(preview.projectedBalances[_fromMemberId] ?? 0, signed: (preview.projectedBalances[_fromMemberId] ?? 0) != 0, currency: widget.group.currency)}\n'
                          '$toName: ${RupiahFormatter.format(toBal, signed: toBal != 0, currency: widget.group.currency)} → ${RupiahFormatter.format(preview.projectedBalances[_toMemberId] ?? 0, signed: (preview.projectedBalances[_toMemberId] ?? 0) != 0, currency: widget.group.currency)}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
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
          const SizedBox(height: 18),
          TalanginButton.primary(
            label: 'Simpan pembayaran',
            isLoading: _saving,
            onPressed: _save,
          ),
        ],
      ),
    );
  }
}

class _SplitIndividualPaymentSheet extends ConsumerStatefulWidget {
  const _SplitIndividualPaymentSheet({
    required this.group,
    required this.plan,
    required this.summary,
    this.messenger,
  });

  final GroupModel group;
  final IndividualPayablePlan plan;
  final GroupBalanceSummary summary;
  final ScaffoldMessengerState? messenger;

  @override
  ConsumerState<_SplitIndividualPaymentSheet> createState() =>
      _SplitIndividualPaymentSheetState();
}

class _SplitIndividualPaymentSheetState
    extends ConsumerState<_SplitIndividualPaymentSheet> {
  final Map<String, TextEditingController> _controllers = {};
  final _noteCtrl = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    for (final c in widget.plan.creditors) {
      final greedyAmt = widget.plan.suggestedByGreedy[c.memberId] ?? 0;
      _controllers[c.memberId] = TextEditingController(
        text: greedyAmt > 0 ? RupiahFormatter.formatDigits(greedyAmt) : '',
      );
    }
  }

  @override
  void dispose() {
    for (final ctrl in _controllers.values) {
      ctrl.dispose();
    }
    _noteCtrl.dispose();
    super.dispose();
  }

  Map<String, int> _currentPayments() {
    return {
      for (final entry in _controllers.entries)
        entry.key: RupiahFormatter.tryParseInt(entry.value.text) ?? 0,
    };
  }

  void _applyGreedy() {
    setState(() {
      _error = null;
      for (final c in widget.plan.creditors) {
        final greedyAmt = widget.plan.suggestedByGreedy[c.memberId] ?? 0;
        _controllers[c.memberId]!.text =
            greedyAmt > 0 ? RupiahFormatter.formatDigits(greedyAmt) : '';
      }
    });
  }

  void _clearAll() {
    setState(() {
      _error = null;
      for (final ctrl in _controllers.values) {
        ctrl.clear();
      }
    });
  }

  Future<void> _save() async {
    final payments = _currentPayments();
    final totalPaid = payments.values.fold<int>(0, (sum, v) => sum + v);
    if (totalPaid <= 0) {
      setState(() => _error = 'Isi minimal satu nominal pembayaran lebih dari Rp0.');
      return;
    }
    if (totalPaid > widget.plan.totalOwed) {
      setState(() {
        _error =
            'Total pembayaran (${RupiahFormatter.format(totalPaid, currency: widget.group.currency)}) melebihi kewajiban ${widget.plan.payer.displayName} (${RupiahFormatter.format(widget.plan.totalOwed, currency: widget.group.currency)}).';
      });
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(settlementActionViewModelProvider.notifier)
          .recordSplitPayments(
            groupId: widget.group.id,
            fromMember: widget.plan.payer.memberId,
            paymentsByRecipient: payments,
            note: _noteCtrl.text.trim().isEmpty
                ? 'Pembayaran per individu'
                : _noteCtrl.text.trim(),
          );
      if (mounted) {
        Navigator.pop(context);
        widget.messenger?.showSnackBar(
          SnackBar(
            content: Text(
              'Pembayaran ${widget.plan.payer.displayName} (${RupiahFormatter.format(totalPaid, currency: widget.group.currency)}) berhasil disimpan.',
            ),
          ),
        );
      }
    } on AppException catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final payments = _currentPayments();
    final totalPaid = payments.values.fold<int>(0, (sum, v) => sum + v);
    final preview = BalanceCalculator.previewAfterTransfers(
      summary: widget.summary,
      fromMemberId: widget.plan.payer.memberId,
      paymentsToRecipients: payments,
    );
    final payerAfter =
        preview.projectedBalances[widget.plan.payer.memberId] ?? 0;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 18, 20, 20 + bottomInset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Atur pembayaran ${widget.plan.payer.displayName}',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 6),
          Text(
            'Total kewajiban: ${RupiahFormatter.format(widget.plan.totalOwed, currency: widget.group.currency)}. Anda bisa mengikuti saran atau membagi pembayaran ke penerima lain.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            children: [
              ActionChip(
                label: const Text('Ikuti saran'),
                onPressed: _applyGreedy,
              ),
              ActionChip(
                label: const Text('Reset nol'),
                onPressed: _clearAll,
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (final creditor in widget.plan.creditors) ...[
            Builder(
              builder: (context) {
                final afterCred =
                    preview.projectedBalances[creditor.memberId] ?? 0;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: TextField(
                    controller: _controllers[creditor.memberId],
                    keyboardType: TextInputType.number,
                    inputFormatters: [RupiahInputFormatter()],
                    onChanged: (_) => setState(() => _error = null),
                    decoration: InputDecoration(
                      labelText: 'Bayar ke ${creditor.displayName}',
                      prefixText:
                          '${widget.group.currency == "IDR" ? "Rp" : "${widget.group.currency} "} ',
                      helperText:
                          'Hak saat ini ${RupiahFormatter.format(creditor.remainingReceivable, currency: widget.group.currency)} · Setelah bayar: ${RupiahFormatter.format(afterCred, signed: afterCred != 0, currency: widget.group.currency)}',
                    ),
                  ),
                );
              },
            ),
          ],
          TextField(
            controller: _noteCtrl,
            decoration: const InputDecoration(
              labelText: 'Catatan (opsional)',
              hintText: 'Mis. patungan dibagi ke beberapa penerima',
            ),
          ),
          const SizedBox(height: 12),
          EditorialCard(
            backgroundColor: c.paper,
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Ringkasan setelah pembayaran (sudah menghitung semua anggota)',
                  style: Theme.of(context).textTheme.labelSmall,
                ),
                const SizedBox(height: 6),
                Text(
                  'Total dibayar: ${RupiahFormatter.format(totalPaid, currency: widget.group.currency)} dari ${RupiahFormatter.format(widget.plan.totalOwed, currency: widget.group.currency)} · Sisa ${widget.plan.payer.displayName}: ${RupiahFormatter.format(payerAfter, signed: payerAfter != 0, currency: widget.group.currency)}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                ),
                const SizedBox(height: 6),
                if (preview.remainingTransfers.isEmpty)
                  Text(
                    'Semua saldo grup menjadi seimbang (Rp0).',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: c.mutedBlue,
                        ),
                  )
                else ...[
                  Text(
                    'Sisa rekomendasi grup setelah ini:',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 4),
                  for (final t in preview.remainingTransfers)
                    Text(
                      '• ${t.fromDisplayName} → ${t.toDisplayName}: ${RupiahFormatter.format(t.amount, currency: widget.group.currency)}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                ],
              ],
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
          const SizedBox(height: 18),
          TalanginButton.primary(
            label: 'Simpan semua pembayaran',
            isLoading: _saving,
            onPressed: _save,
          ),
        ],
      ),
    );
  }
}

class _RecommendedRow extends StatelessWidget {
  const _RecommendedRow({
    required this.transfer,
    required this.currency,
    required this.onConfirm,
  });

  final RecommendedTransfer transfer;
  final String currency;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Flexible(
                child: Text(
                  transfer.fromDisplayName,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Icon(
                  LucideIcons.arrowRight,
                  size: 15,
                  color: c.mutedGray,
                ),
              ),
              Flexible(
                child: Text(
                  transfer.toDisplayName,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  RupiahFormatter.format(transfer.amount, currency: currency),
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.figure(
                    context,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 38),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
                onPressed: onConfirm,
                child: const Text('Tandai dibayar'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class SettlementHistoryCard extends ConsumerWidget {
  const SettlementHistoryCard({
    super.key,
    required this.settlement,
    required this.currency,
    required this.fromName,
    required this.toName,
  });

  final SettlementModel settlement;
  final String currency;
  final String fromName;
  final String toName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final tone = switch (settlement.status) {
      SettlementStatus.completed => StatusTone.positive,
      SettlementStatus.partial => StatusTone.warning,
      SettlementStatus.cancelled => StatusTone.negative,
      SettlementStatus.unpaid => StatusTone.neutral,
    };

    return EditorialCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        fromName,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium,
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
                        toName,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                  ],
                ),
              ),
              StatusPill(label: settlement.status.label, tone: tone),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 4,
              children: [
                Text(
                  'Dibayar: ${RupiahFormatter.format(settlement.paidAmount, currency: currency)}',
                  style: AppTypography.figure(context, fontSize: 14),
                ),
                Text(
                  'Target: ${RupiahFormatter.format(settlement.amount, currency: currency)}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          if (settlement.status == SettlementStatus.partial ||
              settlement.status == SettlementStatus.unpaid) ...[
            const SizedBox(height: 4),
            Text(
              'Sisa kewajiban: ${RupiahFormatter.format(settlement.remainingAmount, currency: currency)}',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: c.terracotta,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ],
          if (settlement.paidAt != null) ...[
            const SizedBox(height: 4),
            Text(
              'Diperbarui ${DateFormatter.formatDateTime(settlement.paidAt!)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          if (settlement.note != null && settlement.note!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Catatan: ${settlement.note}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          if (settlement.status != SettlementStatus.cancelled) ...[
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => _confirmCancel(context, ref),
                  child: Text(
                    'Batalkan',
                    style: TextStyle(color: c.dustyRose),
                  ),
                ),
                if (settlement.remainingAmount > 0) ...[
                  const SizedBox(width: 8),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 38),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                    ),
                    onPressed: () => _showAddPaymentDialog(context),
                    child: const Text('Tambah bayar'),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _showAddPaymentDialog(BuildContext context) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _AddPaymentDialog(
        settlement: settlement,
        currency: currency,
      ),
    );
  }

  Future<void> _confirmCancel(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Batalkan catatan pelunasan?'),
        content: const Text(
          'Jika dibatalkan, kewajiban pembayaran ini akan dikembalikan ke saldo belum terselesaikan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Tidak'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: ctx.colors.dustyRose,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Ya, batalkan'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref
          .read(settlementActionViewModelProvider.notifier)
          .cancelSettlement(
            settlementId: settlement.id,
            expectedVersion: settlement.version,
          );
    }
  }
}

class _AddPaymentDialog extends ConsumerStatefulWidget {
  const _AddPaymentDialog({
    required this.settlement,
    required this.currency,
  });

  final SettlementModel settlement;
  final String currency;

  @override
  ConsumerState<_AddPaymentDialog> createState() => _AddPaymentDialogState();
}

class _AddPaymentDialogState extends ConsumerState<_AddPaymentDialog> {
  late final TextEditingController _controller;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: RupiahFormatter.formatDigits(widget.settlement.remainingAmount),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AlertDialog(
      title: const Text('Tambah pembayaran'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Sisa kewajiban: ${RupiahFormatter.format(widget.settlement.remainingAmount, currency: widget.currency)}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            keyboardType: TextInputType.number,
            inputFormatters: [RupiahInputFormatter()],
            decoration: InputDecoration(
              labelText: 'Nominal tambahan',
              prefixText:
                  '${widget.currency == "IDR" ? "Rp" : "${widget.currency} "} ',
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: c.dustyRose,
                  ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: _saving
              ? null
              : () async {
                  final amt = RupiahFormatter.tryParseInt(_controller.text) ?? 0;
                  setState(() {
                    _saving = true;
                    _error = null;
                  });
                  try {
                    await ref
                        .read(settlementActionViewModelProvider.notifier)
                        .addPayment(
                          settlementId: widget.settlement.id,
                          additionalPaidAmount: amt,
                          expectedVersion: widget.settlement.version,
                        );
                    if (context.mounted) Navigator.pop(context);
                  } on AppException catch (e) {
                    if (mounted) {
                      setState(() {
                        _saving = false;
                        _error = e.message;
                      });
                    }
                  }
                },
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}
