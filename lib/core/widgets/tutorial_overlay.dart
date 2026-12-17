import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import 'editorial_card.dart';
import 'status_pill.dart';

abstract final class TutorialTargets {
  static final GlobalKey groupSwitcherKey = GlobalKey(debugLabel: 'tut_group');
  static final GlobalKey homePrimaryActionKey =
      GlobalKey(debugLabel: 'tut_primary');
  static final GlobalKey transactionsTabKey =
      GlobalKey(debugLabel: 'tut_tx_tab');
  static final GlobalKey membersTabKey =
      GlobalKey(debugLabel: 'tut_members_tab');
  static final GlobalKey settingsTabKey =
      GlobalKey(debugLabel: 'tut_settings_tab');
}

class _TutorialStepSpec {
  const _TutorialStepSpec({
    required this.title,
    required this.description,
    required this.targetKey,
  });

  final String title;
  final String description;
  final GlobalKey targetKey;
}

class TutorialOverlay extends StatefulWidget {
  const TutorialOverlay({
    super.key,
    required this.onDismiss,
  });

  final VoidCallback onDismiss;

  @override
  State<TutorialOverlay> createState() => _TutorialOverlayState();
}

class _TutorialOverlayState extends State<TutorialOverlay> {
  static final List<_TutorialStepSpec> _steps = [
    _TutorialStepSpec(
      title: 'Kelola & pilih grup',
      description:
          'Ketuk di sini untuk membuat grup perjalanan baru, berpindah antar grup, atau gabung memakai kode undangan teman.',
      targetKey: TutorialTargets.groupSwitcherKey,
    ),
    _TutorialStepSpec(
      title: 'Catat pengeluaran & pembagian',
      description:
          'Pembayar dan peserta tanggungan dicatat terpisah, sehingga siapa pun bisa menalangi tanpa harus ikut menanggung beban.',
      targetKey: TutorialTargets.homePrimaryActionKey,
    ),
    _TutorialStepSpec(
      title: 'Riwayat, transfer X → Y & per individu',
      description:
          'Tab Transaksi merangkum pengeluaran dan pelunasan terpisah. Anda bisa catat bayar langsung antar anggota atau pecah pembayaran ke beberapa orang.',
      targetKey: TutorialTargets.transactionsTabKey,
    ),
    _TutorialStepSpec(
      title: 'Undang teman via @username',
      description:
          'Di tab Anggota, undang teman memakai @username unik tanpa membocorkan email, kelola peran admin, atau hapus grup.',
      targetKey: TutorialTargets.membersTabKey,
    ),
    _TutorialStepSpec(
      title: 'Pengaturan & putar ulang tutorial',
      description:
          'Ubah kata sandi, ekspor ringkasan atau CSV grup, dan putar ulang panduan ini kapan saja dari menu Pengaturan.',
      targetKey: TutorialTargets.settingsTabKey,
    ),
  ];

  int _stepIndex = 0;
  Rect? _targetRect;
  final GlobalKey _stackKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _scheduleMeasure();
  }

  void _scheduleMeasure() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _measureCurrentTarget();
    });
  }

  void _measureCurrentTarget() {
    final targetCtx = _steps[_stepIndex].targetKey.currentContext;
    final stackCtx = _stackKey.currentContext;
    if (targetCtx == null || stackCtx == null) {
      if (_targetRect != null) setState(() => _targetRect = null);
      return;
    }
    final targetBox = targetCtx.findRenderObject() as RenderBox?;
    final stackBox = stackCtx.findRenderObject() as RenderBox?;
    if (targetBox == null ||
        stackBox == null ||
        !targetBox.hasSize ||
        !stackBox.hasSize) {
      if (_targetRect != null) setState(() => _targetRect = null);
      return;
    }

    final globalTopLeft = targetBox.localToGlobal(Offset.zero);
    final localTopLeft = stackBox.globalToLocal(globalTopLeft);
    final rect = localTopLeft & targetBox.size;
    if (_targetRect != rect) {
      setState(() => _targetRect = rect);
    }
  }

  void _goToStep(int next) {
    if (next < 0 || next >= _steps.length) return;
    setState(() {
      _stepIndex = next;
      _targetRect = null;
    });
    _scheduleMeasure();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final size = MediaQuery.sizeOf(context);
    final padding = MediaQuery.paddingOf(context);
    final step = _steps[_stepIndex];
    final isLast = _stepIndex == _steps.length - 1;
    final progress = (_stepIndex + 1) / _steps.length;

    final spotlightRect = _targetRect?.inflate(6);
    final targetCenterY = spotlightRect?.center.dy ?? size.height * 0.5;
    final placeAbove = targetCenterY > size.height * 0.52;

    final topLimit = padding.top + 16;
    final bottomLimit = padding.bottom + 16;

    double? cardTop;
    double? cardBottom;
    if (spotlightRect == null) {
      cardTop = (size.height * 0.28).clamp(topLimit, size.height * 0.55);
    } else if (placeAbove) {
      cardBottom =
          (size.height - spotlightRect.top + 14).clamp(bottomLimit, size.height * 0.65);
    } else {
      cardTop =
          (spotlightRect.bottom + 14).clamp(topLimit, size.height * 0.65);
    }

    return Material(
      type: MaterialType.transparency,
      child: Stack(
        key: _stackKey,
        fit: StackFit.expand,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {},
            child: CustomPaint(
              painter: _SpotlightScrimPainter(
                spotlight: spotlightRect,
                scrimColor: const Color(0xAD1E1D1A),
                borderColor: c.terracotta,
              ),
              child: const SizedBox.expand(),
            ),
          ),
          Positioned(
            left: AppTheme.pagePadding,
            right: AppTheme.pagePadding,
            top: cardTop,
            bottom: cardBottom,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: EditorialCard(
                  backgroundColor: c.surface,
                  borderColor: c.line,
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          StatusPill(
                            label: 'Panduan ${_stepIndex + 1}/${_steps.length}',
                            tone: StatusTone.warning,
                            compact: true,
                          ),
                          const Spacer(),
                          IconButton(
                            tooltip: 'Tutup tutorial',
                            visualDensity: VisualDensity.compact,
                            onPressed: widget.onDismiss,
                            icon: Icon(
                              LucideIcons.x,
                              size: 18,
                              color: c.mutedGray,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(2),
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 3,
                          backgroundColor: c.line,
                          valueColor:
                              AlwaysStoppedAnimation<Color>(c.terracotta),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        step.title,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        step.description,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: c.mutedGray,
                              height: 1.45,
                            ),
                      ),
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          TextButton(
                            onPressed: widget.onDismiss,
                            child: Text(
                              'Lewati',
                              style: TextStyle(color: c.mutedGray),
                            ),
                          ),
                          const Spacer(),
                          if (_stepIndex > 0) ...[
                            OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 38),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                              ),
                              onPressed: () => _goToStep(_stepIndex - 1),
                              child: const Text('Kembali'),
                            ),
                            const SizedBox(width: 8),
                          ],
                          FilledButton(
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(0, 38),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                            ),
                            onPressed: isLast
                                ? widget.onDismiss
                                : () => _goToStep(_stepIndex + 1),
                            child: Text(isLast ? 'Selesai' : 'Lanjut'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SpotlightScrimPainter extends CustomPainter {
  const _SpotlightScrimPainter({
    required this.spotlight,
    required this.scrimColor,
    required this.borderColor,
  });

  final Rect? spotlight;
  final Color scrimColor;
  final Color borderColor;

  @override
  void paint(Canvas canvas, Size size) {
    final fullPath = Path()..addRect(Offset.zero & size);
    final scrimPaint = Paint()..color = scrimColor;

    if (spotlight == null) {
      canvas.drawPath(fullPath, scrimPaint);
      return;
    }

    final cutoutRRect =
        RRect.fromRectAndRadius(spotlight!, const Radius.circular(12));
    final holePath = Path()..addRRect(cutoutRRect);
    final combined =
        Path.combine(PathOperation.difference, fullPath, holePath);
    canvas.drawPath(combined, scrimPaint);

    final ringPaint = Paint()
      ..color = borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawRRect(cutoutRRect, ringPaint);
  }

  @override
  bool shouldRepaint(covariant _SpotlightScrimPainter oldDelegate) {
    return oldDelegate.spotlight != spotlight ||
        oldDelegate.scrimColor != scrimColor ||
        oldDelegate.borderColor != borderColor;
  }
}

