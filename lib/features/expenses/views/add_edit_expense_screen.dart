import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../core/utils/rupiah_formatter.dart';
import '../../../core/widgets/editorial_card.dart';
import '../../../core/widgets/member_avatar.dart';
import '../../../core/widgets/talangin_button.dart';
import '../../../shared/enums/talangin_enums.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/app_typography.dart';
import '../../auth/viewmodels/auth_viewmodel.dart';
import '../../groups/viewmodels/groups_viewmodel.dart';
import '../../members/models/member_models.dart';
import '../../members/viewmodels/members_viewmodel.dart';
import '../domain/expense_splitter.dart';
import '../models/expense_models.dart';
import '../viewmodels/expenses_viewmodel.dart';

class AddEditExpenseScreen extends ConsumerStatefulWidget {
  const AddEditExpenseScreen({super.key, this.expenseId});

  final String? expenseId;

  @override
  ConsumerState<AddEditExpenseScreen> createState() =>
      _AddEditExpenseScreenState();
}

class _AddEditExpenseScreenState extends ConsumerState<AddEditExpenseScreen> {
  final _titleController = TextEditingController();
  final _amountController = TextEditingController();
  final _noteController = TextEditingController();
  final Map<String, TextEditingController> _customControllers = {};

  String? _paidBy;
  final Set<String> _selectedParticipants = {};
  SplitMethod _splitMethod = SplitMethod.equal;
  DateTime _selectedDate = DateTime.now();

  bool _initialized = false;
  bool _saving = false;
  String? _error;
  int _editingVersion = 1;

  bool get _isEditing => widget.expenseId != null;

  @override
  void dispose() {
    _titleController.dispose();
    _amountController.dispose();
    _noteController.dispose();
    for (final c in _customControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _controllerForMember(String memberId) {
    return _customControllers.putIfAbsent(memberId, TextEditingController.new);
  }

  void _initDefaults(
    List<GroupMemberModel> acceptedMembers,
    String? currentUserId,
    ExpenseWithShares? existing,
  ) {
    if (_initialized) return;
    _initialized = true;

    if (existing != null) {
      final exp = existing.expense;
      _titleController.text = exp.title;
      _amountController.text = RupiahFormatter.formatDigits(exp.amount);
      _noteController.text = exp.note ?? '';
      _paidBy = exp.paidBy;
      _splitMethod = exp.splitMethod;
      _selectedDate = exp.date.toLocal();
      _editingVersion = exp.version;

      for (final s in existing.shares) {
        _selectedParticipants.add(s.memberId);
        _controllerForMember(s.memberId).text =
            RupiahFormatter.formatDigits(s.shareAmount);
      }
      return;
    }

    if (acceptedMembers.isNotEmpty) {
      _paidBy = acceptedMembers.any((m) => m.userId == currentUserId)
          ? currentUserId
          : acceptedMembers.first.userId;
      for (final m in acceptedMembers) {
        _selectedParticipants.add(m.userId);
      }
    }
  }

  Map<String, int> _computePreview(int totalAmount) {
    if (totalAmount <= 0 || _selectedParticipants.isEmpty) return const {};
    if (_splitMethod == SplitMethod.equal) {
      return ExpenseSplitter.splitEqually(
        amount: totalAmount,
        participantIds: _selectedParticipants.toList(),
      );
    }
    final map = <String, int>{};
    for (final id in _selectedParticipants) {
      map[id] =
          RupiahFormatter.tryParseInt(_controllerForMember(id).text) ?? 0;
    }
    return map;
  }

  Future<void> _save(String groupId, String currency) async {
    setState(() => _error = null);
    final title = _titleController.text.trim();
    final amount = RupiahFormatter.tryParseInt(_amountController.text) ?? 0;

    if (title.isEmpty) {
      setState(() => _error = 'Nama pengeluaran wajib diisi.');
      return;
    }
    if (amount <= 0) {
      setState(() => _error = 'Masukkan nominal lebih dari Rp0.');
      return;
    }
    if (_paidBy == null) {
      setState(() => _error = 'Pilih siapa yang membayar.');
      return;
    }
    if (_selectedParticipants.isEmpty) {
      setState(
        () => _error = 'Pilih minimal satu anggota yang ikut menanggung.',
      );
      return;
    }

    Map<String, int> shares;
    try {
      if (_splitMethod == SplitMethod.equal) {
        shares = ExpenseSplitter.splitEqually(
          amount: amount,
          participantIds: _selectedParticipants.toList(),
        );
      } else {
        final raw = <String, int>{};
        for (final id in _selectedParticipants) {
          raw[id] =
              RupiahFormatter.tryParseInt(_controllerForMember(id).text) ?? 0;
        }
        shares = ExpenseSplitter.validateCustomShares(
          amount: amount,
          sharesByMember: raw,
        );
      }
    } on AppException catch (e) {
      setState(() => _error = e.message);
      return;
    }

    setState(() => _saving = true);
    try {
      final vm = ref.read(expenseActionViewModelProvider.notifier);
      if (_isEditing) {
        await vm.updateExpense(
          expenseId: widget.expenseId!,
          expectedVersion: _editingVersion,
          title: title,
          amount: amount,
          paidBy: _paidBy!,
          splitMethod: _splitMethod,
          sharesByMember: shares,
          date: _selectedDate,
          note: _noteController.text,
        );
      } else {
        await vm.createExpense(
          groupId: groupId,
          title: title,
          amount: amount,
          paidBy: _paidBy!,
          splitMethod: _splitMethod,
          sharesByMember: shares,
          date: _selectedDate,
          note: _noteController.text,
        );
      }
      if (mounted) context.pop();
    } on SyncConflictException catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Konflik sinkronisasi'),
            content: Text(
              '${e.message}\n\nMuat ulang detail transaksi terbaru sebelum menyimpan ulang.',
            ),
            actions: [
              FilledButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  ref.invalidate(expenseDetailProvider(widget.expenseId!));
                  context.pop();
                },
                child: const Text('Muat ulang'),
              ),
            ],
          ),
        );
      }
    } on AppException catch (e) {
      setState(() {
        _saving = false;
        _error = e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final group = ref.watch(activeGroupProvider);
    final session = ref.watch(authSessionProvider).value;
    final members =
        ref.watch(activeGroupMembersProvider).value ?? const <GroupMemberModel>[];
    final acceptedMembers =
        members.where((m) => m.isAccepted).toList(growable: false);

    final AsyncValue<ExpenseWithShares?> existingAsync = _isEditing
        ? ref.watch(expenseDetailProvider(widget.expenseId!))
        : const AsyncData<ExpenseWithShares?>(null);

    if (group == null) {
      return const Scaffold(
        body: Center(child: Text('Pilih grup terlebih dahulu.')),
      );
    }

    return existingAsync.when(
      loading: () => const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (err, _) => Scaffold(
        appBar: AppBar(title: const Text('Pengeluaran')),
        body: Center(child: Text(err.toString())),
      ),
      data: (existing) {
        // Ensure any archived participant on existing expense is still selectable in edit
        final selectableMembers = [...acceptedMembers];
        if (existing != null) {
          for (final m in members) {
            if (!m.isAccepted &&
                (m.userId == existing.expense.paidBy ||
                    existing.shares.any((s) => s.memberId == m.userId)) &&
                !selectableMembers.any((x) => x.userId == m.userId)) {
              selectableMembers.add(m);
            }
          }
        }

        _initDefaults(selectableMembers, session?.userId, existing);

        final totalAmount =
            RupiahFormatter.tryParseInt(_amountController.text) ?? 0;
        final preview = _computePreview(totalAmount);
        final payerExcluded =
            _paidBy != null && !_selectedParticipants.contains(_paidBy);
        final customAllocated = preview.values.fold<int>(0, (a, b) => a + b);
        final customRemaining = totalAmount - customAllocated;

        return Scaffold(
          appBar: AppBar(
            title: Text(
              _isEditing ? 'Ubah pengeluaran' : 'Tambah pengeluaran',
            ),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppTheme.pagePadding,
              18,
              AppTheme.pagePadding,
              32,
            ),
            children: [
              if (_error != null) ...[
                EditorialCard(
                  backgroundColor: c.dustyRoseTint,
                  borderColor: c.dustyRose.withValues(alpha: 0.35),
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Icon(LucideIcons.circleAlert,
                          size: 18, color: c.dustyRose),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _error!,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: c.ink,
                              ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],
              TextField(
                controller: _titleController,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Nama pengeluaran',
                  hintText: 'Contoh: Tiket masuk',
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _amountController,
                keyboardType: TextInputType.number,
                inputFormatters: [RupiahInputFormatter()],
                onChanged: (_) => setState(() {}),
                style: AppTypography.heroFigure(context, fontSize: 22),
                decoration: InputDecoration(
                  labelText: 'Nominal',
                  prefixText:
                      '${group.currency == "IDR" ? "Rp" : "${group.currency} "} ',
                  hintText: '200.000',
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: EditorialCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: _selectedDate,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2035),
                        );
                        if (picked != null) {
                          setState(() => _selectedDate = picked);
                        }
                      },
                      child: Row(
                        children: [
                          Icon(LucideIcons.calendar,
                              size: 17, color: c.mutedGray),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Tanggal',
                                  style: Theme.of(context).textTheme.labelSmall,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  DateFormatter.formatShortDate(_selectedDate),
                                  style: Theme.of(context).textTheme.titleSmall,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _noteController,
                maxLines: 2,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Catatan (opsional)',
                  hintText: 'Mis. makan malam hari pertama',
                ),
              ),
              const SizedBox(height: AppTheme.sectionGap),
              Text(
                'Dibayar oleh',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 4),
              Text(
                'Pilih satu anggota yang mengeluarkan uang.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: selectableMembers.map((m) {
                  final selected = _paidBy == m.userId;
                  return ChoiceChip(
                    selected: selected,
                    showCheckmark: false,
                    backgroundColor: c.surface,
                    selectedColor: c.terracottaTint,
                    side: BorderSide(
                      color: selected ? c.terracotta : c.line,
                    ),
                    label: Text(
                      m.displayName,
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                            color: selected ? c.terracotta : c.ink,
                          ),
                    ),
                    onSelected: (_) => setState(() => _paidBy = m.userId),
                  );
                }).toList(),
              ),
              const SizedBox(height: AppTheme.sectionGap),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Ditanggung oleh',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text(
                          'Pembayar tidak otomatis ikut menanggung.',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      setState(() {
                        if (_selectedParticipants.length ==
                            selectableMembers.length) {
                          _selectedParticipants.clear();
                        } else {
                          _selectedParticipants.addAll(
                            selectableMembers.map((m) => m.userId),
                          );
                        }
                      });
                    },
                    child: Text(
                      _selectedParticipants.length == selectableMembers.length
                          ? 'Kosongkan'
                          : 'Pilih semua',
                    ),
                  ),
                ],
              ),
              if (payerExcluded) ...[
                const SizedBox(height: 8),
                EditorialCard(
                  backgroundColor: c.terracottaTint,
                  borderColor: c.terracotta.withValues(alpha: 0.3),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: Text(
                    'Pembayar tidak ikut menanggung biaya ini. Seluruh nominal menjadi hak terima pembayar.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: c.ink,
                        ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Text(
                'Metode pembagian',
                style: Theme.of(context).textTheme.labelMedium,
              ),
              const SizedBox(height: 8),
              SegmentedButton<SplitMethod>(
                segments: const [
                  ButtonSegment(
                    value: SplitMethod.equal,
                    label: Text('Sama rata'),
                  ),
                  ButtonSegment(
                    value: SplitMethod.custom,
                    label: Text('Nominal khusus'),
                  ),
                ],
                selected: {_splitMethod},
                onSelectionChanged: (sel) {
                  setState(() {
                    _splitMethod = sel.first;
                    if (_splitMethod == SplitMethod.custom && totalAmount > 0) {
                      final equal = _selectedParticipants.isEmpty
                          ? const <String, int>{}
                          : ExpenseSplitter.splitEqually(
                              amount: totalAmount,
                              participantIds: _selectedParticipants.toList(),
                            );
                      for (final id in _selectedParticipants) {
                        if (_controllerForMember(id).text.isEmpty &&
                            equal.containsKey(id)) {
                          _controllerForMember(id).text =
                              RupiahFormatter.formatDigits(equal[id]!);
                        }
                      }
                    }
                  });
                },
              ),
              const SizedBox(height: 12),
              EditorialCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (var i = 0; i < selectableMembers.length; i++) ...[
                      if (i > 0) const Divider(),
                      _ParticipantSplitRow(
                        member: selectableMembers[i],
                        currency: group.currency,
                        selected: _selectedParticipants
                            .contains(selectableMembers[i].userId),
                        splitMethod: _splitMethod,
                        previewAmount:
                            preview[selectableMembers[i].userId] ?? 0,
                        customController: _controllerForMember(
                          selectableMembers[i].userId,
                        ),
                        onToggle: (checked) {
                          setState(() {
                            if (checked) {
                              _selectedParticipants
                                  .add(selectableMembers[i].userId);
                            } else {
                              _selectedParticipants
                                  .remove(selectableMembers[i].userId);
                            }
                          });
                        },
                        onCustomChanged: () => setState(() {}),
                      ),
                    ],
                  ],
                ),
              ),
              if (_splitMethod == SplitMethod.custom && totalAmount > 0) ...[
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Total teralokasi: ${RupiahFormatter.format(customAllocated, currency: group.currency)}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    Text(
                      customRemaining == 0
                          ? 'Total pas'
                          : 'Sisa: ${RupiahFormatter.format(customRemaining, currency: group.currency)}',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                            color: customRemaining == 0
                                ? c.mutedBlue
                                : c.dustyRose,
                          ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 24),
              TalanginButton.primary(
                label: _isEditing
                    ? 'Simpan perubahan'
                    : 'Simpan pengeluaran',
                isLoading: _saving,
                onPressed: () => _save(group.id, group.currency),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ParticipantSplitRow extends StatelessWidget {
  const _ParticipantSplitRow({
    required this.member,
    required this.currency,
    required this.selected,
    required this.splitMethod,
    required this.previewAmount,
    required this.customController,
    required this.onToggle,
    required this.onCustomChanged,
  });

  final GroupMemberModel member;
  final String currency;
  final bool selected;
  final SplitMethod splitMethod;
  final int previewAmount;
  final TextEditingController customController;
  final ValueChanged<bool> onToggle;
  final VoidCallback onCustomChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          Checkbox(
            value: selected,
            onChanged: (v) => onToggle(v ?? false),
          ),
          MemberAvatar(displayName: member.displayName, size: 32),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  member.displayName,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                Text(
                  '@${member.username}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (!selected)
            Text(
              'Tidak ikut',
              style: Theme.of(context).textTheme.bodySmall,
            )
          else if (splitMethod == SplitMethod.equal)
            Text(
              RupiahFormatter.format(previewAmount, currency: currency),
              style: AppTypography.figure(
                context,
                fontSize: 14,
                color: c.ink,
              ),
            )
          else
            SizedBox(
              width: 118,
              child: TextField(
                controller: customController,
                keyboardType: TextInputType.number,
                inputFormatters: [RupiahInputFormatter()],
                onChanged: (_) => onCustomChanged(),
                textAlign: TextAlign.right,
                style: AppTypography.figure(context, fontSize: 14),
                decoration: const InputDecoration(
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 9,
                  ),
                  prefixText: 'Rp ',
                  hintText: '0',
                ),
              ),
            ),
        ],
      ),
    );
  }
}
