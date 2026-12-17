import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/widgets/editorial_card.dart';
import '../../../core/widgets/talangin_button.dart';
import '../../../theme/app_colors.dart';
import '../../invitations/viewmodels/invitations_viewmodel.dart';
import '../../profiles/viewmodels/app_preferences_viewmodel.dart';
import '../models/group_models.dart';
import '../viewmodels/groups_viewmodel.dart';

Future<void> showGroupSwitcherSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => const _GroupSwitcherSheet(),
  );
}

Future<void> showCreateGroupDialog(
  BuildContext context, [
  WidgetRef? _,
]) async {
  await showDialog<void>(
    context: context,
    builder: (_) => const _CreateGroupDialog(),
  );
}

class _CreateGroupDialog extends ConsumerStatefulWidget {
  const _CreateGroupDialog();

  @override
  ConsumerState<_CreateGroupDialog> createState() => _CreateGroupDialogState();
}

class _CreateGroupDialogState extends ConsumerState<_CreateGroupDialog> {
  final _nameController = TextEditingController();
  late String _selectedCurrency;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _selectedCurrency = ref.read(appPreferencesProvider).defaultCurrency;
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(groupActionViewModelProvider.notifier).createGroup(
            name: _nameController.text,
            currency: _selectedCurrency,
          );
      if (mounted) Navigator.pop(context);
    } on AppException catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.message;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Buat grup baru'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _nameController,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Nama perjalanan atau grup',
              hintText: 'Contoh: Liburan ke Bandung',
            ),
            onSubmitted: (_) => _saving ? null : _submit(),
          ),
          const SizedBox(height: 14),
          DropdownButtonFormField<String>(
            initialValue: _selectedCurrency,
            decoration: const InputDecoration(labelText: 'Mata uang'),
            items: const [
              DropdownMenuItem(value: 'IDR', child: Text('IDR — Rupiah')),
              DropdownMenuItem(value: 'USD', child: Text('USD — Dolar AS')),
              DropdownMenuItem(value: 'SGD', child: Text('SGD — Dolar Singapura')),
              DropdownMenuItem(value: 'MYR', child: Text('MYR — Ringgit')),
            ],
            onChanged: (v) {
              if (v != null) setState(() => _selectedCurrency = v);
            },
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(
              _error!,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: context.colors.dustyRose,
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
          onPressed: _saving ? null : _submit,
          child: _saving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('Buat grup'),
        ),
      ],
    );
  }
}

Future<void> showJoinByCodeDialog(
  BuildContext context, [
  WidgetRef? _,
]) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  await showDialog<void>(
    context: context,
    builder: (_) => _JoinByCodeDialog(messenger: messenger),
  );
}

class _JoinByCodeDialog extends ConsumerStatefulWidget {
  const _JoinByCodeDialog({required this.messenger});

  final ScaffoldMessengerState? messenger;

  @override
  ConsumerState<_JoinByCodeDialog> createState() => _JoinByCodeDialogState();
}

class _JoinByCodeDialogState extends ConsumerState<_JoinByCodeDialog> {
  final _codeController = TextEditingController();
  String? _error;
  bool _submitting = false;

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final inv = await ref
          .read(invitationActionViewModelProvider.notifier)
          .requestJoinByCode(_codeController.text);
      if (mounted) {
        Navigator.pop(context);
        widget.messenger?.showSnackBar(
          SnackBar(
            content: Text(
              'Permintaan bergabung ke ${inv.groupName ?? "grup"} terkirim ke admin.',
            ),
          ),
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
    return AlertDialog(
      title: const Text('Gabung lewat kode'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Masukkan kode undangan grup. Permintaan Anda akan diteruskan ke admin grup untuk disetujui.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _codeController,
            autofocus: true,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(
              labelText: 'Kode undangan',
              hintText: 'Contoh: BDG2026A',
            ),
            onSubmitted: (_) => _submitting ? null : _submit(),
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(
              _error!,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: context.colors.dustyRose,
                  ),
            ),
          ],
        ],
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
              : const Text('Kirim permintaan'),
        ),
      ],
    );
  }
}

class _GroupSwitcherSheet extends ConsumerWidget {
  const _GroupSwitcherSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final groups = ref.watch(userGroupsProvider).value ?? const <GroupModel>[];
    final active = ref.watch(activeGroupProvider);

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: c.line,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Pilih grup aktif',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 14),
          if (groups.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'Belum ada grup yang diikuti.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 280),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: groups.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (ctx, i) {
                  final g = groups[i];
                  final selected = g.id == active?.id;
                  return EditorialCard(
                    backgroundColor: selected ? c.terracottaTint : c.surface,
                    borderColor: selected ? c.terracotta : c.line,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    onTap: () async {
                      await ref
                          .read(appPreferencesProvider.notifier)
                          .setActiveGroupId(g.id);
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                g.name,
                                style: Theme.of(ctx).textTheme.titleMedium,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${g.currency} · Kode ${g.inviteCode}',
                                style: Theme.of(ctx).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        if (selected)
                          Icon(
                            LucideIcons.check,
                            size: 18,
                            color: c.terracotta,
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: TalanginButton.secondary(
                  label: 'Pakai kode',
                  icon: LucideIcons.keyRound,
                  onPressed: () {
                    final rootContext =
                        Navigator.of(context, rootNavigator: true).context;
                    Navigator.pop(context);
                    showJoinByCodeDialog(rootContext);
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TalanginButton.primary(
                  label: 'Buat grup',
                  icon: LucideIcons.plus,
                  onPressed: () {
                    final rootContext =
                        Navigator.of(context, rootNavigator: true).context;
                    Navigator.pop(context);
                    showCreateGroupDialog(rootContext);
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

