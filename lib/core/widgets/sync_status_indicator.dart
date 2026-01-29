import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/services/connectivity_service.dart';
import '../../core/services/synchronization_service.dart';

class SyncStatusIndicator extends StatefulWidget {
  const SyncStatusIndicator({super.key});

  @override
  State<SyncStatusIndicator> createState() => _SyncStatusIndicatorState();
}

class _SyncStatusIndicatorState extends State<SyncStatusIndicator>
    with TickerProviderStateMixin {
  late AnimationController _animationController;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      duration: const Duration(seconds: 2),
      vsync: this,
    )..repeat();
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer2<ConnectivityService?, SynchronizationService?>(
      builder: (context, connectivityService, syncService, child) {
        if (connectivityService == null) {
          // Fallback si ConnectivityService n'est pas disponible
          return _buildBasicIndicator();
        }

        return StreamBuilder<bool>(
          stream: connectivityService.connectivityStream,
          initialData: connectivityService.isOnline,
          builder: (context, connectivitySnapshot) {
            final isOnline = connectivitySnapshot.data ?? connectivityService.isOnline;

            if (syncService == null) {
              // SyncService non disponible, afficher seulement la connectivité
              return _buildConnectivityOnlyIndicator(isOnline);
            }

            return StreamBuilder<SyncStatus>(
              stream: syncService.syncStatusStream,
              initialData: SyncStatus.idle,
              builder: (context, syncSnapshot) {
                final syncStatus = syncSnapshot.data ?? SyncStatus.idle;
                return _buildCombinedIndicator(isOnline, syncStatus);
              },
            );
          },
        );
      },
    );
  }

  Widget _buildBasicIndicator() {
    return const Tooltip(
      message: 'État inconnu',
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 8),
        child: Icon(Icons.help_outline, size: 16, color: Colors.grey),
      ),
    );
  }

  Widget _buildConnectivityOnlyIndicator(bool isOnline) {
    final icon = Icon(
      isOnline ? Icons.wifi : Icons.wifi_off,
      size: 16,
      color: isOnline ? Colors.green.shade600 : Colors.red,
    );

    return Tooltip(
      message: isOnline ? 'Connecté' : 'Hors ligne',
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: icon,
      ),
    );
  }

  Widget _buildCombinedIndicator(bool isOnline, SyncStatus syncStatus) {
    // Indicateur de connexion
    final connectionIcon = Icon(
      isOnline ? Icons.wifi : Icons.wifi_off,
      size: 16,
      color: isOnline ? Colors.green.shade600 : Colors.red,
    );

    // Indicateur de synchronisation
    Widget? syncIndicator;
    String syncTooltip = '';

    if (!isOnline) {
      syncIndicator = Icon(
        Icons.cloud_off,
        size: 16,
        color: Colors.orange,
      );
      syncTooltip = 'Mode hors ligne';
    } else if (syncStatus == SyncStatus.syncing) {
      syncIndicator = RotationTransition(
        turns: _animationController,
        child: Icon(
          Icons.sync,
          size: 16,
          color: Colors.blue,
        ),
      );
      syncTooltip = 'Synchronisation en cours...';
    } else if (syncStatus == SyncStatus.completed) {
      syncIndicator = Icon(
        Icons.cloud_done,
        size: 16,
        color: Colors.green.shade600,
      );
      syncTooltip = 'Données synchronisées';
    } else {
      syncIndicator = Icon(
        Icons.cloud_queue,
        size: 16,
        color: Colors.grey,
      );
      syncTooltip = 'Prêt à synchroniser';
    }

    return Tooltip(
      message: syncTooltip,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            connectionIcon,
            const SizedBox(width: 4),
            syncIndicator,
          ],
        ),
      ),
    );
  }
}
