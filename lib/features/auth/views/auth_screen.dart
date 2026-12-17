import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/network/supabase_config.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/editorial_card.dart';
import '../../../core/widgets/talangin_button.dart';
import '../../../core/widgets/talangin_wordmark.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_theme.dart';
import '../viewmodels/auth_viewmodel.dart';

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _usernameController = TextEditingController();
  final _displayNameController = TextEditingController();

  bool _isRegister = false;
  bool _obscurePassword = true;
  bool _submitting = false;
  String? _errorMessage;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _usernameController.dispose();
    _displayNameController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _errorMessage = null);
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _submitting = true);
    try {
      final vm = ref.read(authSessionProvider.notifier);
      if (_isRegister) {
        await vm.signUp(
          email: _emailController.text,
          password: _passwordController.text,
          username: _usernameController.text,
          displayName: _displayNameController.text,
        );
      } else {
        await vm.signIn(
          email: _emailController.text,
          password: _passwordController.text,
        );
      }
      if (mounted) {
        context.go('/home');
      }
    } on AppException catch (e) {
      setState(() => _errorMessage = e.message);
    } catch (e) {
      setState(() => _errorMessage = e.toString());
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _enterDemoWorkspace() async {
    setState(() {
      _errorMessage = null;
      _submitting = true;
    });
    try {
      await ref.read(authSessionProvider.notifier).signInWithDemoWorkspace();
      if (mounted) {
        context.go('/home');
      }
    } catch (e) {
      setState(() => _errorMessage = e.toString());
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(
            horizontal: AppTheme.pagePadding,
            vertical: 24,
          ),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 8),
                const TalanginWordmark(fontSize: 30),
                const SizedBox(height: 8),
                Text(
                  _isRegister
                      ? 'Buat akun untuk mulai mencatat pengeluaran bersama.'
                      : 'Masuk ke akun Talangin Anda.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: c.mutedGray,
                      ),
                ),
                const SizedBox(height: 24),
                _ModeTabs(
                  isRegister: _isRegister,
                  onChanged: (register) {
                    setState(() {
                      _isRegister = register;
                      _errorMessage = null;
                    });
                  },
                ),
                const SizedBox(height: 20),
                if (_errorMessage != null) ...[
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
                            _errorMessage!,
                            style:
                                Theme.of(context).textTheme.bodySmall?.copyWith(
                                      color: c.ink,
                                    ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                if (_isRegister) ...[
                  TextFormField(
                    controller: _displayNameController,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Nama tampilan',
                      hintText: 'Contoh: Andi Pratama',
                    ),
                    validator: Validators.validateDisplayName,
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _usernameController,
                    textInputAction: TextInputAction.next,
                    autocorrect: false,
                    decoration: const InputDecoration(
                      labelText: 'Username unik',
                      hintText: 'andi_pratama',
                      prefixText: '@',
                      helperText:
                          'Dipakai teman untuk mencari akun Anda (tanpa menampilkan email).',
                    ),
                    validator: Validators.validateUsername,
                  ),
                  const SizedBox(height: 14),
                ],
                TextFormField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  autocorrect: false,
                  decoration: InputDecoration(
                    labelText: _isRegister ? 'Email' : 'Email atau username',
                    hintText: _isRegister
                        ? 'nama@email.com'
                        : 'nama@email.com atau @username',
                  ),
                  validator: _isRegister
                      ? Validators.validateEmail
                      : Validators.validateEmailOrUsername,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _passwordController,
                  obscureText: _obscurePassword,
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => _submit(),
                  decoration: InputDecoration(
                    labelText: 'Kata sandi',
                    hintText: 'Minimal 6 karakter',
                    suffixIcon: IconButton(
                      onPressed: () {
                        setState(() => _obscurePassword = !_obscurePassword);
                      },
                      icon: Icon(
                        _obscurePassword
                            ? LucideIcons.eye
                            : LucideIcons.eyeOff,
                        size: 18,
                      ),
                    ),
                  ),
                  validator: Validators.validatePassword,
                ),
                const SizedBox(height: 24),
                TalanginButton.primary(
                  label: _isRegister ? 'Buat akun' : 'Masuk',
                  isLoading: _submitting,
                  onPressed: _submit,
                ),
                if (!SupabaseConfig.isConfigured) ...[
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      const Expanded(child: Divider()),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Text(
                          'Mode SQLite Lokal',
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      ),
                      const Expanded(child: Divider()),
                    ],
                  ),
                  const SizedBox(height: 14),
                  EditorialCard(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Uji alur grup langsung tanpa server',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Muat grup contoh "Liburan ke Bandung" (4 anggota, 4 pengeluaran) yang tersimpan di database SQLite lokal.',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        const SizedBox(height: 12),
                        TalanginButton.secondary(
                          label: 'Buka contoh grup (Bandung)',
                          icon: LucideIcons.bookOpen,
                          onPressed: _submitting ? null : _enterDemoWorkspace,
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ModeTabs extends StatelessWidget {
  const _ModeTabs({
    required this.isRegister,
    required this.onChanged,
  });

  final bool isRegister;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.line),
      ),
      child: Row(
        children: [
          Expanded(
            child: _TabPill(
              label: 'Masuk',
              selected: !isRegister,
              onTap: () => onChanged(false),
            ),
          ),
          Expanded(
            child: _TabPill(
              label: 'Daftar',
              selected: isRegister,
              onTap: () => onChanged(true),
            ),
          ),
        ],
      ),
    );
  }
}

class _TabPill extends StatelessWidget {
  const _TabPill({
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
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: AppTheme.fastDuration,
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: selected ? c.terracottaTint : Colors.transparent,
          borderRadius: BorderRadius.circular(7),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: selected ? c.terracotta : c.mutedGray,
              ),
        ),
      ),
    );
  }
}

