import 'package:flutter/foundation.dart';
import '../interfaces/i_stock_movement_repository.dart';
import '../interfaces/i_sale_repository.dart';
import '../interfaces/i_order_repository.dart';
import '../interfaces/i_invoice_repository.dart';
import '../interfaces/i_delivery_repository.dart';

/// SYNCHRONISATION CENTRALISÉE DES DONNÉES OFFLINE
///
/// ORDRE STRICT DE SYNCHRONISATION :
/// 1️⃣ StockMovements (fondation du stock)
/// 2️⃣ Sales & Orders (ventes et commandes)
/// 3️⃣ Invoices (factures)
/// 4️⃣ Deliveries (livraisons)
///
/// PRINCIPES :
/// ✅ Vérification préalable des données pending
/// ✅ Synchronisation atomique par étape
/// ✅ Arrêt en cas d'échec (pas de suppression locale)
/// ✅ Marquage synced uniquement après succès Firestore
/// ✅ Clean Architecture (interfaces uniquement)
///
/// STRATÉGIE :
/// - Chaque étape vérifie s'il y a des données à synchroniser
/// - Si échec à une étape → STOP complet
/// - Succès total → marquage synced de TOUT
class SyncPendingDataUseCase {
  final IStockMovementRepository _stockMovementRepository;
  final ISaleRepository _saleRepository;
  final IInvoiceRepository _invoiceRepository;
  final IDeliveryRepository _deliveryRepository;

  SyncPendingDataUseCase(
    this._stockMovementRepository,
    this._saleRepository,
    this._invoiceRepository,
    this._deliveryRepository,
  );

  /// SYNCHRONISATION COMPLÈTE DE TOUTES LES DONNÉES PENDING
  /// Ordre strict : StockMovements → Sales/Orders → Invoices → Deliveries
  Future<SyncResult> execute({
    required String storeId,
  }) async {
    debugPrint('🚀 SyncPendingDataUseCase: Début synchronisation complète pour $storeId');

    final syncStats = SyncStats();
    final startTime = DateTime.now();

    try {
      // ÉTAPE 1 : SYNCHRONISER LES MOUVEMENTS DE STOCK
      debugPrint('📦 SyncPendingDataUseCase: Étape 1/4 - Synchronisation StockMovements');
      final stockResult = await _syncStockMovements(storeId);
      if (!stockResult.success) {
        return SyncResult.failure(
          'Échec synchronisation mouvements de stock: ${stockResult.errorMessage}',
          stats: syncStats,
        );
      }
      syncStats.stockMovementsSynced = stockResult.count;
      debugPrint('✅ SyncPendingDataUseCase: StockMovements synchronisés: ${stockResult.count}');

      // ÉTAPE 2 : SYNCHRONISER LES VENTES
      // (Les commandes sont gérées automatiquement avec les ventes)
      debugPrint('🛒 SyncPendingDataUseCase: Étape 2/4 - Synchronisation Sales');
      final salesResult = await _syncSales(storeId);
      if (!salesResult.success) {
        return SyncResult.failure(
          'Échec synchronisation ventes: ${salesResult.errorMessage}',
          stats: syncStats,
        );
      }
      syncStats.salesSynced = salesResult.count;
      debugPrint('✅ SyncPendingDataUseCase: Sales synchronisées: ${salesResult.count}');

      // ÉTAPE 3 : SYNCHRONISER LES FACTURES
      debugPrint('📄 SyncPendingDataUseCase: Étape 3/4 - Synchronisation Invoices');
      final invoiceResult = await _syncInvoices(storeId);
      if (!invoiceResult.success) {
        return SyncResult.failure(
          'Échec synchronisation factures: ${invoiceResult.errorMessage}',
          stats: syncStats,
        );
      }
      syncStats.invoicesSynced = invoiceResult.count;
      debugPrint('✅ SyncPendingDataUseCase: Invoices synchronisées: ${invoiceResult.count}');

      // ÉTAPE 4 : SYNCHRONISER LES LIVRAISONS
      debugPrint('🚚 SyncPendingDataUseCase: Étape 4/4 - Synchronisation Deliveries');
      final deliveryResult = await _syncDeliveries(storeId);
      if (!deliveryResult.success) {
        return SyncResult.failure(
          'Échec synchronisation livraisons: ${deliveryResult.errorMessage}',
          stats: syncStats,
        );
      }
      syncStats.deliveriesSynced = deliveryResult.count;
      debugPrint('✅ SyncPendingDataUseCase: Deliveries synchronisées: ${deliveryResult.count}');

      // SUCCÈS TOTAL
      final duration = DateTime.now().difference(startTime);
      debugPrint('🎉 SyncPendingDataUseCase: Synchronisation complète réussie en ${duration.inSeconds}s');
      debugPrint('📊 Stats: ${syncStats.totalSynced} éléments synchronisés');

      return SyncResult.success(
        syncedCount: syncStats.totalSynced,
        stats: syncStats,
        duration: duration,
      );

    } catch (e) {
      debugPrint('❌ SyncPendingDataUseCase: Erreur critique lors de la synchronisation: $e');
      return SyncResult.failure(
        'Erreur critique lors de la synchronisation: $e',
        stats: syncStats,
      );
    }
  }

  /// ÉTAPE 1 : SYNCHRONISER LES MOUVEMENTS DE STOCK
  /// Ces mouvements sont la base de tout le système de stock
  Future<SyncStepResult> _syncStockMovements(String storeId) async {
    try {
      // Vérifier s'il y a des mouvements à synchroniser
      final hasPendingMovements = await _stockMovementRepository.hasPendingMovements(storeId);
      if (!hasPendingMovements) {
        debugPrint('ℹ️ SyncPendingDataUseCase: Aucun mouvement de stock en attente');
        return SyncStepResult.success(0);
      }

      // Synchroniser les mouvements
      final syncSuccess = await _stockMovementRepository.syncPendingMovements(storeId);
      if (!syncSuccess) {
        return SyncStepResult.failure('Échec synchronisation mouvements de stock');
      }

      // Compter les mouvements synchronisés
      final syncedCount = await _stockMovementRepository.getSyncedMovementsCount(storeId);
      return SyncStepResult.success(syncedCount);

    } catch (e) {
      debugPrint('❌ SyncPendingDataUseCase: Erreur sync mouvements: $e');
      return SyncStepResult.failure('Erreur lors de la synchronisation des mouvements: $e');
    }
  }

  /// ÉTAPE 2 : SYNCHRONISER LES VENTES
  /// Les ventes dépendent des mouvements de stock déjà synchronisés
  Future<SyncStepResult> _syncSales(String storeId) async {
    try {
      // Vérifier s'il y a des ventes à synchroniser
      final hasPendingSales = await _saleRepository.hasPendingSales(storeId);
      if (!hasPendingSales) {
        debugPrint('ℹ️ SyncPendingDataUseCase: Aucune vente en attente');
        return SyncStepResult.success(0);
      }

      // Synchroniser les ventes (cette méthode gère aussi les commandes associées)
      final syncSuccess = await _saleRepository.syncPendingSales(storeId);
      if (!syncSuccess) {
        return SyncStepResult.failure('Échec synchronisation ventes');
      }

      final syncedCount = await _saleRepository.getSyncedSalesCount(storeId);
      return SyncStepResult.success(syncedCount);

    } catch (e) {
      debugPrint('❌ SyncPendingDataUseCase: Erreur sync ventes: $e');
      return SyncStepResult.failure('Erreur lors de la synchronisation des ventes: $e');
    }
  }

  /// ÉTAPE 3 : SYNCHRONISER LES FACTURES
  /// Les factures dépendent des ventes déjà synchronisées
  Future<SyncStepResult> _syncInvoices(String storeId) async {
    try {
      // Vérifier s'il y a des factures à synchroniser
      final hasPendingInvoices = await _invoiceRepository.hasPendingInvoices(storeId);
      if (!hasPendingInvoices) {
        debugPrint('ℹ️ SyncPendingDataUseCase: Aucune facture en attente');
        return SyncStepResult.success(0);
      }

      // Synchroniser les factures
      final syncSuccess = await _invoiceRepository.syncPendingInvoices(storeId);
      if (!syncSuccess) {
        return SyncStepResult.failure('Échec synchronisation factures');
      }

      final syncedCount = await _invoiceRepository.getSyncedInvoicesCount(storeId);
      return SyncStepResult.success(syncedCount);

    } catch (e) {
      debugPrint('❌ SyncPendingDataUseCase: Erreur sync factures: $e');
      return SyncStepResult.failure('Erreur lors de la synchronisation des factures: $e');
    }
  }

  /// ÉTAPE 4 : SYNCHRONISER LES LIVRAISONS
  /// Dernière étape, dépend de tout le reste
  Future<SyncStepResult> _syncDeliveries(String storeId) async {
    try {
      // Vérifier s'il y a des livraisons à synchroniser
      final hasPendingDeliveries = await _deliveryRepository.hasPendingDeliveries(storeId);
      if (!hasPendingDeliveries) {
        debugPrint('ℹ️ SyncPendingDataUseCase: Aucune livraison en attente');
        return SyncStepResult.success(0);
      }

      // Synchroniser les livraisons
      final syncSuccess = await _deliveryRepository.syncPendingDeliveries(storeId);
      if (!syncSuccess) {
        return SyncStepResult.failure('Échec synchronisation livraisons');
      }

      final syncedCount = await _deliveryRepository.getSyncedDeliveriesCount(storeId);
      return SyncStepResult.success(syncedCount);

    } catch (e) {
      debugPrint('❌ SyncPendingDataUseCase: Erreur sync livraisons: $e');
      return SyncStepResult.failure('Erreur lors de la synchronisation des livraisons: $e');
    }
  }
}

/// RÉSULTAT D'UNE ÉTAPE DE SYNCHRONISATION
class SyncStepResult {
  final bool success;
  final String? errorMessage;
  final int count;

  SyncStepResult._({
    required this.success,
    this.errorMessage,
    this.count = 0,
  });

  factory SyncStepResult.success(int count) {
    return SyncStepResult._(success: true, count: count);
  }

  factory SyncStepResult.failure(String errorMessage) {
    return SyncStepResult._(success: false, errorMessage: errorMessage);
  }
}

/// STATISTIQUES DE SYNCHRONISATION DÉTAILLÉES
class SyncStats {
  int stockMovementsSynced = 0;
  int salesSynced = 0;
  int invoicesSynced = 0;
  int deliveriesSynced = 0;

  int get totalSynced => stockMovementsSynced + salesSynced + invoicesSynced + deliveriesSynced;

  @override
  String toString() {
    return 'StockMovements: $stockMovementsSynced, Sales: $salesSynced, Invoices: $invoicesSynced, Deliveries: $deliveriesSynced, Total: $totalSynced';
  }
}

/// Résultat d'une opération de synchronisation
class SyncResult {
  final bool success;
  final String? errorMessage;
  final int syncedCount;
  final SyncStats? stats;
  final Duration? duration;

  SyncResult._({
    required this.success,
    this.errorMessage,
    this.syncedCount = 0,
    this.stats,
    this.duration,
  });

  factory SyncResult.success({
    int syncedCount = 0,
    SyncStats? stats,
    Duration? duration,
  }) {
    return SyncResult._(
      success: true,
      syncedCount: syncedCount,
      stats: stats,
      duration: duration,
    );
  }

  factory SyncResult.failure(
    String errorMessage, {
    SyncStats? stats,
  }) {
    return SyncResult._(
      success: false,
      errorMessage: errorMessage,
      stats: stats,
    );
  }
}
