import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../features/auth/viewmodels/auth_viewmodel.dart';
import '../../theme/app_colors.dart';
import '../network/sync_engine.dart';

class SyncBanner extends ConsumerWidget {
  const SyncBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isOnline = ref.watch(isOnlineProvider);
    final pendingCount = ref.watch(pendingSyncCountProvider).value ?? 0;
    final c = context.colors;

    if (isOnline && pendingCount == 0) {
      return const SizedBox.shrink();
    }

    final isOffline = !isOnline;
    final bg = isOffline ? c.dustyRoseTint : c.terracottaTint;
    final fg = isOffline ? c.dustyRose : c.terracotta;
    final icon = isOffline ? LucideIcons.wifiOff : LucideIcons.refreshCw;
    final text = isOffline
        ? pendingCount > 0
            ? 'Sedang offline · $pendingCount perubahan menunggu sinkronisasi'
            : 'Sedang offline · perubahan disimpan di perangkat'
        : '$pendingCount perubahan menunggu sinkronisasi';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: fg.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 16, color: fg),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: c.ink,
                    fontWeight: FontWeight.w500,
                  ),
            ),
          ),
          if (!isOffline && pendingCount > 0)
            InkWell(
              onTap: () async {
                final userId = ref.read(authSessionProvider).value?.userId;
                final result = await ref.read(syncEngineProvider).flushOutbox(
                      isOnline: true,
                      activeUserId: userId,
                    );
                if (context.mounted) {
                  final msg = result.conflictCount > 0
                      ? '${result.conflictCount} konflik sinkronisasi perlu ditinjau.'
                      : '${result.pushedCount} perubahan berhasil disinkronkan.';
                  ScaffoldMessenger.of(context)
                      .showSnackBar(SnackBar(content: Text(msg)));
                }
              },
              borderRadius: BorderRadius.circular(6),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Text(
                  'Sinkronkan',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: c.terracotta,
                      ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
