import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/widgets/editorial_card.dart';
import '../../../core/widgets/talangin_button.dart';
import '../../../core/widgets/talangin_wordmark.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_theme.dart';
import '../../profiles/viewmodels/app_preferences_viewmodel.dart';

class OnboardingScreen extends ConsumerWidget {
  const OnboardingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;

    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              padding: const EdgeInsets.symmetric(
                horizontal: AppTheme.pagePadding,
                vertical: 20,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: (constraints.maxHeight - 40).clamp(0, double.infinity),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 8),
                        Text(
                          'PENGELUARAN BERSAMA',
                          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                letterSpacing: 1.4,
                                color: c.terracotta,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                        const SizedBox(height: 12),
                        const TalanginWordmark(fontSize: 40),
                        const SizedBox(height: 16),
                        Text(
                          'Urus pengeluaran bareng, tanpa hitung-hitungan ribet.',
                          style: Theme.of(context)
                              .textTheme
                              .displaySmall
                              ?.copyWith(height: 1.22),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Catat siapa yang membayar dan siapa yang ikut menanggung secara terpisah, lalu selesaikan selisih dalam transfer paling ringkas.',
                          style: Theme.of(context)
                              .textTheme
                              .bodyMedium
                              ?.copyWith(color: c.mutedGray, height: 1.55),
                        ),
                        const SizedBox(height: 24),
                        const EditorialCard(
                          padding: EdgeInsets.zero,
                          child: Column(
                            children: [
                              _PillarRow(
                                number: '01',
                                title: 'Connect',
                                description:
                                    'Undang teman lewat username unik atau kode grup.',
                              ),
                              Divider(),
                              _PillarRow(
                                number: '02',
                                title: 'Track',
                                description:
                                    'Pembayar tidak harus ikut menanggung biaya yang sama.',
                              ),
                              Divider(),
                              _PillarRow(
                                number: '03',
                                title: 'Settle',
                                description:
                                    'Saldo bersih & rekomendasi transfer dihitung otomatis.',
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 24, bottom: 4),
                      child: TalanginButton.primary(
                        label: 'Mulai',
                        icon: LucideIcons.arrowRight,
                        onPressed: () async {
                          await ref
                              .read(appPreferencesProvider.notifier)
                              .markOnboardingSeen();
                          if (context.mounted) {
                            context.go('/auth');
                          }
                        },
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _PillarRow extends StatelessWidget {
  const _PillarRow({
    required this.number,
    required this.title,
    required this.description,
  });

  final String number;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 28,
            child: Text(
              number,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: c.terracotta,
                  ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 2),
                Text(
                  description,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
