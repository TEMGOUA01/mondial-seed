import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:untitled/features/inventory/services/stock_movement_engine.dart';
import 'package:untitled/features/inventory/services/product_service.dart';
import '../../../core/storage/hive_repositories.dart';
import '../models/pending_sale.dart';

class SyncService extends ChangeNotifier {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final PendingSalesRepository _pendingSalesRepository; // Utilise le repository
  final StockMovementEngine
  _stockMovementEngine; // Ajout du StockMovementEngine
  final ProductService _productService;
  bool _isSyncing = false;

  bool get isSyncing => _isSyncing;

  SyncService(
    this._pendingSalesRepository,
    this._stockMovementEngine,
    this._productService,
  ) {
    // Démarrer la synchronisation automatique
    _startAutoSync();
  }

  void _startAutoSync() {
    // Écouter les changements de connectivité (sera appelé depuis ConnectivityService)
    // Pour l'instant, on peut déclencher manuellement ou périodiquement
  }

  Future<void> addPendingSale(PendingSale sale) async {
    await _pendingSalesRepository.put(sale.id, sale);
    notifyListeners();
  }

  Future<void> syncPendingSales() async {
    if (_isSyncing) return;

    _isSyncing = true;
    notifyListeners();

    try {
      final pendingSales = await _pendingSalesRepository.getAll();

      // Collecter les clés à supprimer après succès
      final keysToDelete = <dynamic>[];

      for (final entry in pendingSales) {
        // Itérer directement sur pendingSales
        final pendingSale = entry;
        final key = pendingSale.id; // Utiliser l'ID de la vente comme clé

        try {
          await _syncSingleSale(pendingSale);
          // Marquer pour suppression seulement après succès
          keysToDelete.add(key);
          debugPrint('Vente synchronisée avec succès: ${pendingSale.id}');
        } catch (e) {
          debugPrint(
            'Erreur lors de la synchronisation de la vente ${pendingSale.id}: $e',
          );
          // Continuer avec les autres ventes
        }
      }

      // Supprimer les ventes synchronisées avec succès
      for (final key in keysToDelete) {
        await _pendingSalesRepository.delete(key);
      }
    } finally {
      _isSyncing = false;
      notifyListeners();
    }
  }

  Future<void> _syncSingleSale(PendingSale pendingSale) async {
    final batch = _firestore.batch();
    final saleId = _firestore.collection('sales').doc().id;

    await _stockMovementEngine.processSale(
      saleId: saleId,
      storeId: pendingSale.storeId,
      userId: pendingSale.userId,
      totalAmount: pendingSale.totalAmount,
      itemCount: pendingSale.itemCount,
      createdAt: pendingSale.createdAt,
      cartItems: pendingSale.items,
      batch: batch,
      orderId: null, // Pas de commande associée pour les ventes synchronisées
    );

    // 4. Commiter le batch
    await batch.commit();

    // Mettre à jour les métriques du dashboard après synchronisation de la vente
    try {
      await _productService.updateDashboardMetrics(pendingSale.storeId);
      debugPrint('📊 SyncService: Dashboard mis à jour après sync vente');
    } catch (e) {
      debugPrint(
        '⚠️ SyncService: Erreur mise à jour dashboard après sync vente: $e',
      );
    }
  }

  Future<List<PendingSale>> getPendingSales() async {
    return await _pendingSalesRepository.getAll();
  }

  Future<int> get pendingSalesCount async =>
      await _pendingSalesRepository.count();
}
