import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../../../core/services/connectivity_service.dart';
import '../../../core/services/session_service.dart';
import '../../sales/models/cart_item.dart';
import '../../inventory/services/stock_movement_engine.dart';
import '../models/debt.dart';
import 'package:hive_flutter/hive_flutter.dart';

class DebtService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final ConnectivityService _connectivityService;
  final SessionService _sessionService;
  final StockMovementEngine _stockMovementEngine;

  StreamSubscription<bool>? _connectivitySub;

  DebtService({
    required ConnectivityService connectivityService,
    required SessionService sessionService,
    required StockMovementEngine stockMovementEngine,
  })  : _connectivityService = connectivityService,
        _sessionService = sessionService,
        _stockMovementEngine = stockMovementEngine;

  Future<void> _ensureSaleCreatedForPaidDebt(Debt debt) async {
    if (debt.status != 'paid') return;

    final saleId = debt.paidSaleId?.trim().isNotEmpty == true
        ? debt.paidSaleId!.trim()
        : _firestore.collection('sales').doc().id;

    // Create sale + sale_items + stock movements
    final batch = _firestore.batch();
    await _stockMovementEngine.processSale(
      saleId: saleId,
      storeId: debt.storeId,
      userId: debt.commercialId,
      totalAmount: debt.totalAmount,
      itemCount: debt.items.length,
      createdAt: DateTime.now(),
      cartItems: debt.items,
      batch: batch,
      orderId: debt.orderId,
    );
    await batch.commit();

    // Persist paidSaleId in Firestore
    await _firestore.collection('debts').doc(debt.id).set({
      'paidSaleId': saleId,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    // Persist locally
    final box = await Hive.openBox<Debt>('debts');
    final local = box.get(debt.id);
    if (local != null && (local.paidSaleId == null || local.paidSaleId!.isEmpty)) {
      await box.put(
        debt.id,
        local.copyWith(paidSaleId: saleId),
      );
    }
  }

  Future<void> markDebtAsCancelled({
    required String debtId,
    required String cancelReason,
  }) async {
    if (debtId.trim().isEmpty) {
      throw Exception('DebtId invalide');
    }

    final reason = cancelReason.trim();
    if (reason.isEmpty) {
      throw Exception('Raison d\'annulation requise');
    }

    final box = await Hive.openBox<Debt>('debts');
    final local = box.get(debtId);
    if (local != null) {
      await box.put(
        debtId,
        local.copyWith(
          status: 'cancelled',
          cancelReason: reason,
          isSynced: false,
        ),
      );
    }

    if (!_connectivityService.isOnline) return;

    try {
      await _firestore.collection('debts').doc(debtId).set({
        'status': 'cancelled',
        'cancelReason': reason,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      final box = await Hive.openBox<Debt>('debts');
      final after = box.get(debtId);
      if (after != null) {
        await box.put(
          debtId,
          after.copyWith(isSynced: true),
        );
      }
    } catch (e) {
      debugPrint('❌ DebtService: Échec cancel $debtId: $e');
    }
  }

  void initialize() {
    _connectivitySub ??=
        _connectivityService.connectivityStream.listen((isOnline) {
      if (isOnline) {
        syncPendingDebts();
      }
    });

    if (_connectivityService.isOnline) {
      syncPendingDebts();
    }
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> debtsStream({
    required String storeId,
    required String status,
  }) {
    return _firestore
        .collection('debts')
        .where('storeId', isEqualTo: storeId)
        .where('status', isEqualTo: status)
        .orderBy('createdAt', descending: true)
        .snapshots();
  }

  Future<List<Debt>> getDebtsOffline({
    required String storeId,
    required String status,
  }) async {
    final box = await Hive.openBox<Debt>('debts');
    final all = box.values.toList();
    return all
        .where((d) => d.storeId == storeId && d.status == status)
        .toList();
  }

  Future<void> markDebtAsPaid({required String debtId}) async {
    if (debtId.trim().isEmpty) {
      throw Exception('DebtId invalide');
    }

    final box = await Hive.openBox<Debt>('debts');
    Debt? local = box.get(debtId);
    if (local != null) {
      final saleId = (local.paidSaleId?.isNotEmpty == true)
            ? local.paidSaleId
            : _firestore.collection('sales').doc().id;
      await box.put(
        debtId,
        local.copyWith(status: 'paid', isSynced: false, paidSaleId: saleId),
      );
      local = local.copyWith(status: 'paid', isSynced: false, paidSaleId: saleId);
    }

    if (!_connectivityService.isOnline) return;

    try {
      // Lire depuis Hive si possible, sinon Firestore
      Debt? debt = local;
      if (debt == null) {
        final snap = await _firestore.collection('debts').doc(debtId).get();
        if (!snap.exists) {
          throw Exception('Dette introuvable');
        }
        debt = Debt.fromFirestore(snap.id, snap.data()!);
      }

      // Update status paid
      await _firestore.collection('debts').doc(debtId).set({
        'status': 'paid',
        'paidSaleId': debt.paidSaleId,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      // Create the real sale (Option B)
      await _ensureSaleCreatedForPaidDebt(debt);

      final box = await Hive.openBox<Debt>('debts');
      final after = box.get(debtId);
      if (after != null) {
        await box.put(
          debtId,
          after.copyWith(isSynced: true),
        );
      }
    } catch (e) {
      debugPrint('❌ DebtService: Échec mark paid $debtId: $e');
    }
  }

  Future<String> createDebt({
    required String orderId,
    required List<CartItem> items,
    required double totalAmount,
    required String clientName,
    required String clientType,
  }) async {
    final storeId = _sessionService.currentUserStoreId;
    final commercialId = _sessionService.currentUserId;

    if (storeId == null || storeId.isEmpty) {
      throw Exception('Store non défini');
    }
    if (commercialId == null || commercialId.isEmpty) {
      throw Exception('Utilisateur non connecté');
    }
    if (clientName.trim().isEmpty) {
      throw Exception('Nom client requis');
    }

    final id = _firestore.collection('debts').doc().id;
    final debt = Debt(
      id: id,
      orderId: orderId,
      items: items,
      totalAmount: totalAmount,
      createdAt: DateTime.now(),
      storeId: storeId,
      commercialId: commercialId,
      clientName: clientName.trim(),
      clientType: clientType,
      status: 'open',
      isSynced: false,
    );

    final box = await Hive.openBox<Debt>('debts');
    await box.put(id, debt);

    // Sync best-effort si online
    if (_connectivityService.isOnline) {
      try {
        await _firestore.collection('debts').doc(id).set({
          ...debt.toFirestore(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
        final box = await Hive.openBox<Debt>('debts');
        await box.put(id, debt.copyWith(isSynced: true));
      } catch (e) {
        debugPrint('⚠️ DebtService: Sync immédiate dette échouée: $e');
      }
    }

    return id;
  }

  Future<void> syncPendingDebts() async {
    if (!_connectivityService.isOnline) return;

    final storeId = _sessionService.currentUserStoreId;
    if (storeId == null || storeId.isEmpty) return;

    final box = await Hive.openBox<Debt>('debts');
    final all = box.values.toList();
    final pending = all
        .where((d) => !d.isSynced && d.storeId == storeId)
        .toList();

    if (pending.isEmpty) return;

    debugPrint('📡 DebtService: ${pending.length} dettes à synchroniser');

    for (final debt in pending) {
      try {
        // Si la dette a été payée offline, on doit d'abord créer la vente
        if (debt.status == 'paid') {
          await _ensureSaleCreatedForPaidDebt(debt);
        }

        await _firestore.collection('debts').doc(debt.id).set({
          ...debt.toFirestore(),
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));

        await box.put(debt.id, debt.copyWith(isSynced: true));
      } catch (e) {
        debugPrint('❌ DebtService: Échec sync dette ${debt.id}: $e');
      }
    }
  }

  void dispose() {
    _connectivitySub?.cancel();
    _connectivitySub = null;
  }
}
