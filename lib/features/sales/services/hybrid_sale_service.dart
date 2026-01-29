import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../../core/services/connectivity_service.dart';
import '../../../core/services/session_service.dart';
import '../../../features/dashboard/repositories/dashboard_local_repository.dart';
import '../../../core/storage/hive_repositories.dart'; // NOUVELLE COUCHE SÉCURISÉE
import '../../../core/storage/hive_safe_wrapper.dart'; // Casts sécurisés

/// Service hybride pour les ventes du jour
/// Combine les ventes locales (Hive) et distantes (Firestore)
///
/// ARCHITECTURE: Ce service sauvegarde automatiquement les ventes du jour
/// dans DashboardLocalRepository pour que l'écran d'accueil les affiche.
/// Firestore ne sert qu'à la synchronisation des données sources.
class HybridSaleService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final ConnectivityService _connectivityService;
  final SessionService _sessionService;
  final DashboardLocalRepository _dashboardRepository;

  // REPOSITORY SÉCURISÉ au lieu de LocalSaleRepository
  final PendingSalesRepository _pendingSalesRepo = HiveRepositoryProvider.pendingSales;

  StreamController<double>? _todaySalesController;
  StreamSubscription<bool>? _connectivitySubscription;
  StreamSubscription? _boxSubscription;

  HybridSaleService(
    this._connectivityService,
    this._sessionService,
    this._dashboardRepository,
  );

  Future<void> refreshTodaySalesOnce() async {
    await _refreshTodaySales();
  }

  /// Stream des ventes du jour combinées (locales + distantes)
  Stream<double> getTodaySalesTotal() {
    _todaySalesController ??= StreamController<double>.broadcast(
      onListen: _startListening,
      onCancel: _stopListening,
    );
    return _todaySalesController!.stream;
  }

  void _startListening() async {
    // Écouter les changements de manière sécurisée via le repository
    final storeId = _sessionService.currentUserStoreId;
    if (storeId == null) return;

    _boxSubscription = _pendingSalesRepo.watch().listen(
      (event) async {
        // Recalculer le total des ventes du jour de manière sécurisée
        final todaySales = await _getTodayPendingSalesTotal(storeId);
        final remoteTotal = _connectivityService.isOnline ? await _getTodayRemoteSalesTotal() : 0.0;
        final combinedTotal = todaySales + remoteTotal;

        // Sauvegarder automatiquement dans le dashboard repository
        await _dashboardRepository.saveTodaySales(storeId, combinedTotal);
        await _dashboardRepository.saveLastSyncTime(storeId);

        final raw = (_sessionService.currentUserRawStoreId ?? '').trim();
        if (raw.isNotEmpty && raw != storeId) {
          await _dashboardRepository.saveTodaySales(raw, combinedTotal);
          await _dashboardRepository.saveLastSyncTime(raw);
        }

        _todaySalesController?.add(combinedTotal);
      },
    );

    // Écouter les changements de connectivité pour rafraîchir
    _connectivitySubscription = _connectivityService.connectivityStream.listen(
      (isOnline) async {
        if (isOnline) {
          // Quand on repasse en ligne, rafraîchir immédiatement les données distantes
          await _refreshTodaySales();
        } else {
          // Quand on passe hors ligne, utiliser seulement les données locales
          final storeId = _sessionService.currentUserStoreId;
          if (storeId != null) {
            final localTotal = await _getTodayPendingSalesTotal(storeId);
            _todaySalesController?.add(localTotal);
          }
        }
      },
    );

    // Calcul initial
    _refreshTodaySales();
  }

  void _stopListening() {
    _boxSubscription?.cancel();
    _connectivitySubscription?.cancel();
    _todaySalesController?.close();
    _todaySalesController = null;
  }

  Future<void> _refreshTodaySales() async {
    try {
      final storeId = _sessionService.currentUserStoreId;
      if (storeId == null) return;

      final localTotal = await _getTodayPendingSalesTotal(storeId);
      final remoteTotal = await _getTodayRemoteSalesTotal();
      final combinedTotal = localTotal + remoteTotal;

      await _dashboardRepository.saveTodaySales(storeId, combinedTotal);
      await _dashboardRepository.saveLastSyncTime(storeId);

      final raw = (_sessionService.currentUserRawStoreId ?? '').trim();
      if (raw.isNotEmpty && raw != storeId) {
        await _dashboardRepository.saveTodaySales(raw, combinedTotal);
        await _dashboardRepository.saveLastSyncTime(raw);
      }

      _todaySalesController?.add(combinedTotal);
    } catch (e) {
      debugPrint('Erreur lors du rafraîchissement des ventes du jour: $e');
    }
  }

  /// Calcule le total des ventes en attente pour aujourd'hui de manière sécurisée
  Future<double> _getTodayPendingSalesTotal(String storeId) async {
    try {
      final todaySales = await _pendingSalesRepo.getByStoreId(storeId);
      final now = DateTime.now();

      // Filtrer les ventes d'aujourd'hui
      final todayPendingSales = todaySales.where((sale) =>
        sale.createdAt.year == now.year &&
        sale.createdAt.month == now.month &&
        sale.createdAt.day == now.day
      ).toList();

      return todayPendingSales.fold<double>(0.0, (total, sale) => total + sale.totalAmount);
    } catch (e) {
      debugPrint('Erreur calcul total ventes du jour: $e');
      return 0.0;
    }
  }

  /// Récupère les ventes du jour depuis Firestore
  Future<double> _getTodayRemoteSalesTotal() async {
    try {
      final storeId = _sessionService.currentUserStoreId;
      if (storeId == null) return 0.0;

      final today = DateTime.now();
      final startOfDay = DateTime(today.year, today.month, today.day);
      final endOfDay = startOfDay.add(const Duration(days: 1));

      final querySnapshot = await _firestore
          .collection('sales')
          .where('storeId', isEqualTo: storeId)
          .where('createdAt', isGreaterThanOrEqualTo: Timestamp.fromDate(startOfDay))
          .where('createdAt', isLessThan: Timestamp.fromDate(endOfDay))
          .get();

      double total = 0.0;
      for (var doc in querySnapshot.docs) {
        final data = doc.data();
        total += SafeCast.toDoubleDefault(data['totalAmount'], 0.0);
      }

      return total;
    } catch (e) {
      debugPrint('Erreur lors de la récupération des ventes distantes: $e');
      return 0.0;
    }
  }

  void dispose() {
    _stopListening();
  }
}
