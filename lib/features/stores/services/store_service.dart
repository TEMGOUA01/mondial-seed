import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import '../../../core/storage/hive_repositories.dart';
import '../models/store.dart';

class StoreService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final StoresRepository _storesRepo;
  bool _syncStarted = false;

  StoreService(this._storesRepo);

  void _ensureSyncStarted() {
    if (_syncStarted) return;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    _syncStarted = true;
    unawaited(syncStoresOnce());
  }

  Stream<List<Store>> watchStores({bool activeOnly = false}) {
    _ensureSyncStarted();
    return Stream<List<Store>>.fromFuture(
      _storesRepo.isReady ? _get(activeOnly) : _initializeAndGet(activeOnly),
    ).asyncExpand((initial) {
      return Stream<List<Store>>.multi((controller) {
        controller.add(initial);

        final sub = _storesRepo.watch().listen((_) async {
          controller.add(await _get(activeOnly));
        });

        controller.onCancel = sub.cancel;
      });
    }).asBroadcastStream();
  }

  Future<List<Store>> _initializeAndGet(bool activeOnly) async {
    await _storesRepo.initialize();
    _ensureSyncStarted();
    return _get(activeOnly);
  }

  Future<List<Store>> _get(bool activeOnly) async {
    final items = activeOnly
        ? await _storesRepo.getActiveStores()
        : await _storesRepo.getAll();
    items.sort((a, b) => a.name.compareTo(b.name));
    return items;
  }

  Future<void> syncStoresOnce() async {
    if (!_storesRepo.isReady) {
      await _storesRepo.initialize();
    }

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return;
    }

    try {
      final FirebaseApp app = Firebase.app();
      debugPrint(
        '🧭 StoreService.syncStoresOnce: uid=${user.uid} projectId=${app.options.projectId} appName=${app.name}',
      );

      final snapshot = await _firestore.collection('stores').get();
      for (final doc in snapshot.docs) {
        try {
          final store = Store.fromFirestore(doc.data(), doc.id);
          await _storesRepo.put(doc.id, store);
        } catch (e) {
          debugPrint('❌ StoreService: Erreur traitement store ${doc.id}: $e');
        }
      }
    } catch (e) {
      debugPrint('❌ StoreService: Erreur syncStoresOnce: $e');
      rethrow;
    }
  }

  Future<String> createStore({
    required String id,
    required String name,
    required String address,
    required String managerName,
    bool isWarehouse = false,
    bool isConsignment = false,
  }) async {
    final ref = _firestore.collection('stores').doc(id);
    await ref.set({
      'name': name,
      'address': address,
      'managerName': managerName,
      'createdAt': FieldValue.serverTimestamp(),
      'isActive': true,
      'isWarehouse': isWarehouse,
      'isConsignment': isConsignment,
    });

    if (_storesRepo.isReady) {
      await _storesRepo.put(
        id,
        Store(
          id: id,
          name: name,
          address: address,
          managerName: managerName,
          createdAt: DateTime.now(),
          isActive: true,
          isWarehouse: isWarehouse,
          isConsignment: isConsignment,
        ),
      );
    }

    return id;
  }

  Future<void> deleteStore(String storeId) async {
    await _firestore.collection('stores').doc(storeId).delete();
    if (_storesRepo.isReady) {
      await _storesRepo.delete(storeId);
    }
  }

  Future<void> setStoreActive(String storeId, bool isActive) async {
    await _firestore.collection('stores').doc(storeId).update({'isActive': isActive});

    if (_storesRepo.isReady) {
      final existing = await _storesRepo.get(storeId);
      if (existing != null) {
        await _storesRepo.put(storeId, existing.copyWith(isActive: isActive));
      }
    }
  }

  Future<void> setStoreConsignment(String storeId, bool isConsignment) async {
    await _firestore
        .collection('stores')
        .doc(storeId)
        .update({'isConsignment': isConsignment});

    if (_storesRepo.isReady) {
      final existing = await _storesRepo.get(storeId);
      if (existing != null) {
        await _storesRepo.put(
          storeId,
          existing.copyWith(isConsignment: isConsignment),
        );
      }
    }
  }
}
