import 'dart:async';

enum SyncStatus {
  idle,
  syncing,
  completed,
  error,
}

class SyncService {
  static final SyncService _instance = SyncService._internal();
  factory SyncService() => _instance;
  SyncService._internal();

  final StreamController<SyncStatus> _syncStatusController =
      StreamController<SyncStatus>.broadcast();

  SyncStatus _currentStatus = SyncStatus.idle;

  Stream<SyncStatus> get syncStatusStream => _syncStatusController.stream;
  SyncStatus get currentStatus => _currentStatus;

  /// Démarre une synchronisation
  void startSync() {
    _currentStatus = SyncStatus.syncing;
    _syncStatusController.add(_currentStatus);
  }

  /// Termine une synchronisation avec succès
  void completeSync() {
    _currentStatus = SyncStatus.completed;
    _syncStatusController.add(_currentStatus);

    // Remettre à idle après un délai
    Future.delayed(const Duration(seconds: 3), () {
      if (_currentStatus == SyncStatus.completed) {
        _currentStatus = SyncStatus.idle;
        _syncStatusController.add(_currentStatus);
      }
    });
  }

  /// Termine une synchronisation avec erreur
  void failSync() {
    _currentStatus = SyncStatus.error;
    _syncStatusController.add(_currentStatus);

    // Remettre à idle après un délai
    Future.delayed(const Duration(seconds: 5), () {
      if (_currentStatus == SyncStatus.error) {
        _currentStatus = SyncStatus.idle;
        _syncStatusController.add(_currentStatus);
      }
    });
  }

  /// Met à jour le statut de synchronisation
  void updateStatus(SyncStatus status) {
    _currentStatus = status;
    _syncStatusController.add(_currentStatus);
  }

  void dispose() {
    _syncStatusController.close();
  }
}
