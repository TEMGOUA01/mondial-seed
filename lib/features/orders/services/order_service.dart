import 'package:cloud_firestore/cloud_firestore.dart'; // Import FirebaseFirestore
import 'package:flutter/foundation.dart'; // Import debugPrint
import '../../../core/services/session_service.dart';
import '../../../core/services/connectivity_service.dart';
import '../../../core/storage/hive_repositories.dart'; // Import du repository
import '../models/order_model.dart';
import '../models/order_hive_model.dart';
import '../../sales/models/sale_item.dart';
import '../../../core/utils/safe_cast.dart'; // Import SafeCast

/// Service pour accéder aux commandes
/// Utilise SessionService pour récupérer automatiquement le storeId
///
/// ARCHITECTURE OFFLINE :
/// - OrdersRepository _ordersRepository pour le stockage local
/// - ConnectivityService pour détecter l'état de connexion
/// - Création intelligente selon l'état réseau
class OrderService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final SessionService _sessionService;
  final ConnectivityService _connectivityService;
  final OrdersRepository _ordersRepository; // Utilise le repository

  OrderService(
    this._sessionService,
    this._connectivityService,
    this._ordersRepository,
  ) {
    // Écouter les changements de connectivité pour synchroniser automatiquement
    // ATTENTION: Ne pas appeler syncPendingOrders() automatiquement pour éviter les boucles
    _connectivityService.connectivityStream.listen((isOnline) {
      if (isOnline) {
        debugPrint(
          '🌐 Connectivité revenue - Prêt pour synchronisation commandes manuelle',
        );
        // syncPendingOrders() sera appelée manuellement depuis l'UI si nécessaire
      }
    });
  }

  /// Récupère TOUTES les commandes pour le magasin actuel
  /// Lit UNIQUEMENT depuis Hive pour afficher toutes les données (online/offline/non synchronisées)
  /// Affiche un badge orange pour les données non synchronisées
  /// OPTIMISÉ: Évite les re-renders inutiles en filtrant les événements pertinents
  Stream<List<OrderModel>> getOrders() {
    final storeId = _sessionService.currentUserStoreId;

    if (storeId == null || storeId.isEmpty) {
      return Stream.value([]);
    }

    debugPrint('📋 Lecture des commandes depuis Hive pour storeId: $storeId');

    // Lire UNIQUEMENT depuis Hive (comprend toutes les données)
    // OPTIMISATION: Filtrer les événements pour éviter les re-renders inutiles
    return _ordersRepository
        .watch()
        .asyncMap((event) async {
          try {
            // Récupérer toutes les commandes pour ce magasin
            final allOrders = (await _ordersRepository.getAll())
                .where((hiveOrder) => hiveOrder.storeId == storeId)
                .map((hiveOrder) => hiveOrder.toOrderModel())
                .toList();

            // Trier par date décroissante (optimisé: trier seulement si nécessaire)
            if (allOrders.length > 1) {
              allOrders.sort((a, b) => b.createdAt.compareTo(a.createdAt));
            }

            // Log moins verbeux pour éviter la surcharge
            if (allOrders.isNotEmpty && allOrders.length % 5 == 0) {
              debugPrint('📋 ${allOrders.length} commandes pour $storeId');
            }

            return allOrders;
          } catch (e) {
            debugPrint('❌ Erreur lecture commandes Hive: $e');
            return <OrderModel>[];
          }
        })
        .handleError((error) {
          debugPrint('❌ Erreur stream commandes: $error');
          return <OrderModel>[];
        });
  }

  /// Convertit de manière sûre les données Firestore
  Map<String, dynamic> _safeFirestoreMap(dynamic data) {
    if (data == null) return {};
    if (data is Map<String, dynamic>) return data;

    // Conversion sûre depuis Map<dynamic, dynamic>
    if (data is Map) {
      return Map<String, dynamic>.fromEntries(
        data.entries.map(
          (entry) => MapEntry(entry.key.toString(), entry.value),
        ),
      );
    }

    debugPrint('⚠️ OrderService: Type Firestore inattendu ${data.runtimeType}');
    return {};
  }

  /// Convertit un document Sale en OrderModel
  OrderModel _saleToOrderModel(DocumentSnapshot doc) {
    final data = _safeFirestoreMap(doc.data());

    return OrderModel(
      id: doc.id,
      type: data['type'] ?? 'sale',
      storeId: data['storeId'] ?? '',
      totalAmount: SafeCast.toDoubleDefault(data['totalAmount'], 0.0),
      status:
          data['status'] ??
          'synced', // Les ventes sont automatiquement synchronisées
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  /// Récupère une commande par son ID
  /// Cherche d'abord dans 'orders', puis dans 'sales' pour compatibilité
  Future<OrderModel?> getOrderById(String orderId) async {
    try {
      // Essayer d'abord dans la collection 'orders' (nouvelles commandes)
      var doc = await _firestore.collection('orders').doc(orderId).get();
      if (doc.exists) {
        return _saleToOrderModel(doc);
      }

      // Fallback vers 'sales' pour compatibilité avec anciennes données
      doc = await _firestore.collection('sales').doc(orderId).get();
      if (doc.exists) {
        return _saleToOrderModel(doc);
      }

      return null;
    } catch (e) {
      debugPrint('Erreur dans getOrderById($orderId): $e');
      return null;
    }
  }

  /// Crée une commande de manière intelligente selon l'état de la connexion
  /// ONLINE : Enregistre directement dans Firestore (status: "synced", isOffline: false)
  /// OFFLINE : Enregistre dans Hive (status: "pending", isOffline: true)
  Future<String> createOrder({
    required String type,
    required String storeId,
    required double totalAmount,
    String status = 'pending',
  }) async {
    final orderId = _firestore.collection('orders').doc().id;
    final now = DateTime.now();

    final order = OrderModel(
      id: orderId,
      type: type,
      storeId: storeId,
      totalAmount: totalAmount,
      status: _connectivityService.isOnline ? 'synced' : 'pending',
      createdAt: now,
      isSynced: false, // Toujours false pour les commandes créées localement
    );

    if (_connectivityService.isOnline) {
      // MODE ONLINE : Enregistrer directement dans Firestore
      try {
        await _firestore.collection('orders').doc(orderId).set({
          'type': order.type,
          'storeId': order.storeId,
          'totalAmount': order.totalAmount,
          'status': order.status,
          'createdAt': FieldValue.serverTimestamp(),
        });

        debugPrint('✅ Commande créée online: $orderId');
        return orderId;
      } catch (e) {
        debugPrint('❌ Erreur création commande online: $e');
        // En cas d'erreur réseau imprévue, basculer en mode offline
        return await _createOrderOffline(orderId, order);
      }
    } else {
      // MODE OFFLINE : Enregistrer dans Hive
      return await _createOrderOffline(orderId, order);
    }
  }

  /// Crée une commande en mode offline (Hive)
  Future<String> _createOrderOffline(String orderId, OrderModel order) async {
    try {
      await saveOrderOffline(orderId, order);
      debugPrint('💾 Commande créée offline: $orderId');
      return orderId;
    } catch (e) {
      debugPrint('❌ Erreur création commande offline: $e');
      rethrow;
    }
  }

  /// Récupère les items d'une vente
  Future<List<SaleItem>> getOrderItems(String orderId) async {
    try {
      final querySnapshot = await _firestore
          .collection('sale_items')
          .where('saleId', isEqualTo: orderId)
          .get();

      return querySnapshot.docs
          .map((doc) => SaleItem.fromFirestore(doc.data(), doc.id))
          .toList();
    } catch (e) {
      return [];
    }
  }

  // ============================================================================
  // MÉTHODES OFFLINE IMPLÉMENTÉES
  // ============================================================================

  /// Sauvegarde une commande localement pour utilisation offline
  /// Utilisée quand l'app est hors ligne
  Future<void> saveOrderOffline(String orderId, OrderModel order) async {
    try {
      final hiveOrder = OrderHiveModel.fromOrderModel(orderId, order);
      // Utiliser firestoreId si disponible, sinon localId pour éviter les doublons
      final key = order.firestoreId ?? hiveOrder.localId;
      await _ordersRepository.put(key, hiveOrder);
      debugPrint('✅ Commande sauvegardée offline: $key');
    } catch (e) {
      debugPrint('❌ Erreur sauvegarde offline: $e');
      rethrow;
    }
  }

  /// Récupère toutes les commandes en attente (offline)
  Future<List<OrderHiveModel>> getPendingOrders() async {
    try {
      final pendingOrders = (await _ordersRepository.getAll())
          .where((order) => order.isOffline)
          .toList();

      debugPrint('📋 ${pendingOrders.length} commandes en attente trouvées');
      return pendingOrders;
    } catch (e) {
      debugPrint('❌ Erreur récupération commandes en attente: $e');
      return [];
    }
  }

  /// Supprime une commande de la box locale (après synchronisation réussie)
  Future<void> removePendingOrder(String localId) async {
    try {
      await _ordersRepository.delete(localId);
      debugPrint('🗑️ Commande supprimée du cache local: $localId');
    } catch (e) {
      debugPrint('❌ Erreur suppression commande locale: $e');
    }
  }

  /// Synchronise les commandes en attente avec Firestore
  /// Synchronise TOUTES les commandes depuis Firestore vers Hive
  /// Contrairement à syncPendingOrders(), cette méthode récupère toutes les commandes
  Future<void> syncAllOrdersFromFirestore({
    String? storeIdOverride,
    String? legacyStoreId,
  }) async {
    // Vérifier la connexion Internet
    if (!_connectivityService.isOnline) {
      debugPrint('🚫 Pas de connexion internet - synchronisation annulée');
      return;
    }

    try {
      debugPrint(
        '🔄 Début synchronisation complète des commandes depuis Firestore',
      );

      final storeId = (storeIdOverride ?? _sessionService.currentUserStoreId)?.trim();
      if (storeId == null || storeId.isEmpty) {
        debugPrint('⚠️ syncAllOrdersFromFirestore: storeId null/vide, annulation');
        return;
      }

      final legacyId = (legacyStoreId ?? _sessionService.currentUserRawStoreId)?.trim();

      Future<QuerySnapshot<Map<String, dynamic>>> loadCollection({
        required String collection,
        required String sid,
      }) async {
        try {
          return await _firestore
              .collection(collection)
              .where('storeId', isEqualTo: sid)
              .orderBy('createdAt', descending: true)
              .get();
        } catch (e) {
          debugPrint(
            '⚠️ syncAllOrdersFromFirestore: requête $collection avec orderBy a échoué: $e',
          );
          debugPrint(
            '⚠️ syncAllOrdersFromFirestore: fallback $collection sans orderBy (tri local)',
          );
          return await _firestore
              .collection(collection)
              .where('storeId', isEqualTo: sid)
              .get();
        }
      }

      QuerySnapshot<Map<String, dynamic>> ordersSnapshot;
      ordersSnapshot = await loadCollection(collection: 'orders', sid: storeId);

      final List<QueryDocumentSnapshot<Map<String, dynamic>>> ordersDocs = [
        ...ordersSnapshot.docs,
      ];

      if (legacyId != null && legacyId.isNotEmpty && legacyId != storeId) {
        final legacyOrders =
            await loadCollection(collection: 'orders', sid: legacyId);
        ordersDocs.addAll(legacyOrders.docs);
      }

      QuerySnapshot<Map<String, dynamic>> salesSnapshot;
      salesSnapshot = await loadCollection(collection: 'sales', sid: storeId);

      final List<QueryDocumentSnapshot<Map<String, dynamic>>> salesDocs = [
        ...salesSnapshot.docs,
      ];

      if (legacyId != null && legacyId.isNotEmpty && legacyId != storeId) {
        final legacySales = await loadCollection(collection: 'sales', sid: legacyId);
        salesDocs.addAll(legacySales.docs);
      }

      debugPrint(
        '📦 syncAllOrdersFromFirestore: ${ordersDocs.length} docs dans orders, ${salesDocs.length} docs dans sales (store: $storeId)',
      );

      // Fusionner (éviter doublons via doc.id)
      final Map<String, DocumentSnapshot<Map<String, dynamic>>> merged = {
        for (final d in salesDocs) d.id: d,
        for (final d in ordersDocs) d.id: d,
      };

      final firestoreDocs = merged.values.toList();
      firestoreDocs.sort((a, b) {
        final aData = a.data();
        final bData = b.data();
        final aTs = aData != null ? aData['createdAt'] : null;
        final bTs = bData != null ? bData['createdAt'] : null;
        final aDate = (aTs is Timestamp) ? aTs.toDate() : DateTime.fromMillisecondsSinceEpoch(0);
        final bDate = (bTs is Timestamp) ? bTs.toDate() : DateTime.fromMillisecondsSinceEpoch(0);
        return bDate.compareTo(aDate);
      });

      // Convertir et sauvegarder dans Hive (avec filtrage des doublons)
      for (final doc in firestoreDocs) {
        try {
          // Compatibilité: certains historiques sont des ventes (structure différente)
          OrderModel orderModel;
          try {
            orderModel = OrderModel.fromFirestore(doc);
          } catch (_) {
            orderModel = _saleToOrderModel(doc);
          }
          debugPrint(
            '📋 Conversion commande ${doc.id}: storeId=${orderModel.storeId}, type=${orderModel.type}, total=${orderModel.totalAmount}',
          );

          final hiveOrder = OrderHiveModel.fromOrderModel(
            doc.id,
            orderModel,
            fromFirestore: true,
          );

          // Vérifier si la commande existe déjà dans Hive pour éviter les doublons
          final key = orderModel.firestoreId ?? hiveOrder.localId;
          if (await _ordersRepository.containsKey(key)) {
            debugPrint(
              '⚠️ Commande $key existe déjà dans Hive, mise à jour au lieu d\'ajouter',
            );
            // Mettre à jour l'existante au lieu d'ajouter
            await _ordersRepository.put(key, hiveOrder);
          } else {
            // Nouvelle commande, l'ajouter
            await _ordersRepository.put(key, hiveOrder);
          }

          debugPrint(
            '✅ Commande synchronisée: ${hiveOrder.orderId} (clé: $key)',
          );
        } catch (e) {
          debugPrint('❌ Erreur conversion commande ${doc.id}: $e');
        }
      }

      debugPrint('✅ Synchronisation complète des commandes terminée');
    } catch (e) {
      debugPrint('❌ Erreur synchronisation complète des commandes: $e');
      rethrow;
    }
  }

  /// Utilise un batch Firestore pour optimiser les performances
  /// Vérifie la connexion et gère les erreurs de manière robuste
  Future<void> syncPendingOrders() async {
    // Vérifier la connexion Internet
    if (!_connectivityService.isOnline) {
      debugPrint('🚫 Pas de connexion internet - synchronisation annulée');
      return;
    }

    try {
      final pendingOrders = await getPendingOrders();

      if (pendingOrders.isEmpty) {
        debugPrint('📝 Aucune commande en attente à synchroniser');
        return;
      }

      debugPrint(
        '🔄 Début synchronisation de ${pendingOrders.length} commandes',
      );

      // Utiliser un batch Firestore pour optimiser les performances
      final batch = _firestore.batch();
      final ordersToSync = <OrderHiveModel>[];

      // Préparer le batch : vérifier l'existence des documents
      for (final hiveOrder in pendingOrders) {
        try {
          // Vérifier si la commande existe déjà dans Firestore (éviter doublons)
          final existingDoc = await _firestore
              .collection('orders')
              .doc(hiveOrder.orderId)
              .get();

          if (!existingDoc.exists) {
            // Ajouter au batch seulement si n'existe pas
            final orderRef = _firestore
                .collection('orders')
                .doc(hiveOrder.orderId);
            batch.set(orderRef, {
              'type': hiveOrder.type,
              'storeId': hiveOrder.storeId,
              'totalAmount': hiveOrder.totalAmount,
              'status':
                  'synced', // Forcer le statut à "synced" lors de la synchro
              'createdAt': hiveOrder.createdAt,
              'syncedAt': FieldValue.serverTimestamp(),
            });
            ordersToSync.add(hiveOrder);
          } else {
            // Commande existe déjà, nettoyer les ID temporaires
            await _ordersRepository.delete(hiveOrder.localId);

            final syncedOrder = OrderHiveModel(
              localId: hiveOrder.localId,
              orderId: hiveOrder.orderId,
              type: hiveOrder.type,
              storeId: hiveOrder.storeId,
              totalAmount: hiveOrder.totalAmount,
              status: 'synced', // Forcer le statut à "synced"
              createdAt: hiveOrder.createdAt,
              isOffline: false, // Maintenant synchronisée
              synced: true, // Maintenant synchronisée
            );

            // Utiliser firestoreId comme clé
            await _ordersRepository.put(hiveOrder.orderId, syncedOrder);

            debugPrint(
              '⚠️ Commande ${hiveOrder.orderId} existe déjà dans Firestore - nettoyée',
            );
          }
        } catch (e) {
          debugPrint('❌ Erreur vérification commande ${hiveOrder.orderId}: $e');
          // Continuer avec les autres commandes
        }
      }

      // Exécuter le batch si des commandes à synchroniser
      if (ordersToSync.isNotEmpty) {
        try {
          await batch.commit();
          debugPrint(
            '✅ Batch synchronisé avec ${ordersToSync.length} commandes',
          );

          // Nettoyer les ID temporaires : supprimer ancienne entrée et créer avec firestoreId
          for (final hiveOrder in ordersToSync) {
            try {
              // Supprimer l'ancienne entrée avec localId
              await _ordersRepository.delete(hiveOrder.localId);

              // Créer une nouvelle entrée avec firestoreId comme clé
              final syncedOrder = OrderHiveModel(
                localId: hiveOrder.localId, // Garder localId pour référence
                orderId: hiveOrder.orderId, // firestoreId
                type: hiveOrder.type,
                storeId: hiveOrder.storeId,
                totalAmount: hiveOrder.totalAmount,
                status: 'synced', // Forcer le statut à "synced"
                createdAt: hiveOrder.createdAt,
                isOffline: false, // Maintenant synchronisée
                synced: true, // Maintenant synchronisée
              );

              // Utiliser firestoreId comme clé pour éviter les doublons
              await _ordersRepository.put(hiveOrder.orderId, syncedOrder);

              debugPrint(
                '✅ Commande nettoyée: supprimé ${hiveOrder.localId}, créé ${hiveOrder.orderId}',
              );
            } catch (e) {
              debugPrint('❌ Erreur nettoyage synchro ${hiveOrder.orderId}: $e');
            }
          }
        } catch (batchError) {
          debugPrint('❌ Échec du batch de synchronisation: $batchError');
          // Les commandes restent en attente pour retry ultérieur
        }
      }

      debugPrint('🎯 Synchronisation des commandes terminée');
    } catch (e) {
      debugPrint('💥 Erreur générale lors de la synchronisation: $e');
      // Ne pas relancer l'exception pour éviter de casser le flow
    }
  }

  /// Récupère les commandes avec support offline
  /// Combine les données locales (prioritaires) et distantes
  Stream<List<OrderModel>> getOrdersWithOfflineSupport() {
    return Stream.fromFuture(getPendingOrders()).asyncExpand((pendingOrders) {
      // Convertir les commandes locales en OrderModel
      final localOrders = pendingOrders
          .map((hiveOrder) => hiveOrder.toOrderModel())
          .toList();

      // Retourner un stream qui combine local + distant
      return getOrders().map((remoteOrders) {
        // Fusionner : local d'abord, puis distant (éviter les doublons)
        final allOrders = [...localOrders];

        for (final remoteOrder in remoteOrders) {
          // Éviter les doublons (même orderId)
          if (!allOrders.any((local) => local.id == remoteOrder.id)) {
            allOrders.add(remoteOrder);
          }
        }

        // Trier par date décroissante
        allOrders.sort((a, b) => b.createdAt.compareTo(a.createdAt));

        return allOrders;
      });
    });
  }
}
