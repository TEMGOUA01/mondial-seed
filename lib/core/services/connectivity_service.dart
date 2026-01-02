import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:connectivity_plus/connectivity_plus.dart';

class ConnectivityService extends ChangeNotifier {
  final Connectivity _connectivity = Connectivity();
  StreamSubscription<List<ConnectivityResult>>? _subscription;

  ConnectivityResult _connectionStatus = ConnectivityResult.none;
  bool get isOnline => _connectionStatus != ConnectivityResult.none;

  Stream<bool> get connectivityStream => _connectivity.onConnectivityChanged
      .map((results) => results.isNotEmpty ? results.first : ConnectivityResult.none)
      .map((result) => result != ConnectivityResult.none);

  ConnectivityService() {
    _initConnectivity();
    _subscription = _connectivity.onConnectivityChanged.listen(_updateConnectionStatus);
  }

  Future<void> _initConnectivity() async {
    try {
      final results = await _connectivity.checkConnectivity();
      _updateConnectionStatus(results);
    } catch (e) {
      debugPrint('Erreur lors de l\'initialisation de la connectivité: $e');
    }
  }

  void _updateConnectionStatus(List<ConnectivityResult> results) {
    final result = results.isNotEmpty ? results.first : ConnectivityResult.none;
    if (_connectionStatus != result) {
      _connectionStatus = result;
      notifyListeners();
      debugPrint('État de connexion changé: $result');
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}