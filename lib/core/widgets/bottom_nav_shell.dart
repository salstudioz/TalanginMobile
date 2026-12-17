import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../features/profiles/viewmodels/app_preferences_viewmodel.dart';
import '../../theme/app_colors.dart';
import '../config/app_edition.dart';
import 'tutorial_overlay.dart';

class BottomNavShell extends ConsumerStatefulWidget {
  const BottomNavShell({
    super.key,
    required this.navigationShell,
  });

  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<BottomNavShell> createState() => _BottomNavShellState();
}

class _BottomNavShellState extends ConsumerState<BottomNavShell> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(tutorialOverlayProvider.notifier).maybeStartOnFirstInstall();
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final showTutorial =
        AppEdition.isV2 && ref.watch(tutorialOverlayProvider);

    return Stack(
      children: [
        Scaffold(
          body: widget.navigationShell,
          bottomNavigationBar: DecoratedBox(
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: c.line, width: 1)),
            ),
            child: NavigationBar(
              selectedIndex: widget.navigationShell.currentIndex,
              onDestinationSelected: (index) {
                if (index != widget.navigationShell.currentIndex) {
                  ScaffoldMessenger.maybeOf(context)?.clearSnackBars();
                }
                widget.navigationShell.goBranch(
                  index,
                  initialLocation:
                      index == widget.navigationShell.currentIndex,
                );
              },
              destinations: [
                const NavigationDestination(
                  icon: Icon(LucideIcons.house),
                  label: 'Beranda',
                ),
                NavigationDestination(
                  icon: Icon(
                    LucideIcons.receiptText,
                    key: TutorialTargets.transactionsTabKey,
                  ),
                  label: 'Transaksi',
                ),
                NavigationDestination(
                  icon: Icon(
                    LucideIcons.users,
                    key: TutorialTargets.membersTabKey,
                  ),
                  label: 'Anggota',
                ),
                NavigationDestination(
                  icon: Icon(
                    LucideIcons.settings,
                    key: TutorialTargets.settingsTabKey,
                  ),
                  label: 'Pengaturan',
                ),
              ],
            ),
          ),
        ),
        if (showTutorial)
          Positioned.fill(
            child: TutorialOverlay(
              onDismiss: () {
                ref.read(tutorialOverlayProvider.notifier).dismiss();
              },
            ),
          ),
      ],
    );
  }
}
