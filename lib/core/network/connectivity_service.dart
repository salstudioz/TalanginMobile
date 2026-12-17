import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class ConnectivityState {
  const ConnectivityState({
    required this.hasDeviceNetwork,
    required this.simulatedOffline,
  });

  final bool hasDeviceNetwork;
  final bool simulatedOffline;

  bool get isOnline => hasDeviceNetwork && !simulatedOffline;

  ConnectivityState copyWith({
    bool? hasDeviceNetwork,
    bool? simulatedOffline,
  }) {
    return ConnectivityState(
      hasDeviceNetwork: hasDeviceNetwork ?? this.hasDeviceNetwork,
      simulatedOffline: simulatedOffline ?? this.simulatedOffline,
    );
  }
}

class ConnectivityNotifier extends Notifier<ConnectivityState> {
  StreamSubscription<List<ConnectivityResult>>? _sub;

  @override
  ConnectivityState build() {
    _init();
    ref.onDispose(() => _sub?.cancel());
    return const ConnectivityState(
      hasDeviceNetwork: true,
      simulatedOffline: false,
    );
  }

  Future<void> _init() async {
    try {
      final connectivity = Connectivity();
      final results = await connectivity.checkConnectivity();
      _apply(results);
      _sub = connectivity.onConnectivityChanged.listen(_apply);
    } catch (_) {
      // Tests or unsupported platforms stay online by default unless simulated.
    }
  }

  void _apply(List<ConnectivityResult> results) {
    final online = results.any((r) => r != ConnectivityResult.none);
    state = state.copyWith(hasDeviceNetwork: online);
  }

  void setSimulatedOffline(bool offline) {
    state = state.copyWith(simulatedOffline: offline);
  }
}

final connectivityProvider =
    NotifierProvider<ConnectivityNotifier, ConnectivityState>(
  ConnectivityNotifier.new,
);

