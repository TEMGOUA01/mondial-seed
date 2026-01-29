import 'package:cloud_firestore/cloud_firestore.dart'; // Import FirebaseFirestore
import 'package:flutter/foundation.dart'; // Import debugPrint
import '../../../core/services/session_service.dart';
import '../../../core/services/connectivity_service.dart';
import '../../../core/storage/hive_repositories.dart'; // Import du repository
import '../models/invoice_model.dart';
import '../models/invoice_hive_model.dart';
import '../../orders/models/order_model.dart';
import '../../sales/models/sale_item.dart';
import '../../../core/utils/safe_cast.dart'; // Import SafeCast

/// Service pour gérer les factures
/// Les factures sont créées à partir de commandes existantes
/// ARCHITECTURE: Sauvegarde dans Hive pour affichage offline + sync arrière-plan
class InvoiceService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final SessionService _sessionService;
  final ConnectivityService _connectivityService;
  final InvoicesRepository _invoicesRepository; // Utilise le repository

  InvoiceService(this._sessionService, this._connectivityService, this._invoicesRepository) {
    // Écouter les changements de connectivité pour synchroniser automatiquement
    // ATTENTION: Ne pas appeler syncPendingInvoices() automatiquement pour éviter les boucles
    _connectivityService.connectivityStream.listen((isOnline) {
      if (isOnline) {
        debugPrint('🌐 Connectivité revenue - Prêt pour synchronisation factures manuelle');
        // syncPendingInvoices() sera appelée manuellement depuis l'UI si nécessaire
      }
    });
  }

  /// Créer une facture à partir d'une commande existante
  Future<String> createInvoiceFromOrder(
    OrderModel order, {
    String? customerName,
    required String paymentMethod,
    required String status,
  }) async {
    debugPrint('🧾 Début création facture pour commande: ${order.id}');
    try {
      final storeId = _sessionService.currentUserStoreId;
      if (storeId == null) {
        debugPrint('❌ Pas de storeId dans session');
        throw Exception('Utilisateur non connecté ou magasin non défini');
      }

      debugPrint('🏪 StoreId actuel: $storeId, commande storeId: ${order.storeId}');

      // Vérifier que la commande appartient au bon magasin
      if (order.storeId != storeId) {
        debugPrint('❌ La commande ${order.id} n\'appartient pas au magasin $storeId');
        throw Exception('La commande n\'appartient pas à ce magasin');
      }

      // Créer l'ID de facture
      final invoiceId = _firestore.collection('invoices').doc().id;
      debugPrint('🆔 ID facture généré: $invoiceId');

      // Créer la facture
      var invoice = InvoiceModel(
        id: invoiceId,
        orderId: order.id,
        storeId: storeId,
        customerName: customerName,
        totalAmount: order.totalAmount,
        paymentMethod: paymentMethod,
        status: status,
        createdAt: DateTime.now(),
      );

      debugPrint('💾 Sauvegarde facture: ${invoice.toFirestore()}');

      // Sauvegarder dans Firestore (si online)
      if (_connectivityService.isOnline) {
        try {
          await _firestore.collection('invoices').doc(invoiceId).set(invoice.toFirestore());
          debugPrint('✅ Facture synchronisée Firestore: $invoiceId');

          // Marquer comme synchronisée dans Hive
          invoice = invoice.copyWith(synced: true);
        } catch (e) {
          debugPrint('⚠️ Erreur sync Firestore, sauvegarde offline uniquement: $e');
        }
      }

      // Sauvegarder TOUJOURS dans Hive pour l'affichage
      try {
        final hiveInvoice = InvoiceHiveModel.fromInvoiceModel(invoiceId, invoice);
        await _invoicesRepository.put(hiveInvoice.localId, hiveInvoice);
        debugPrint('💾 Facture sauvegardée Hive: ${hiveInvoice.localId} (synced: ${invoice.synced})');
      } catch (e) {
        debugPrint('❌ Erreur sauvegarde Hive: $e');
        // Ne pas échouer si Hive échoue
      }

      debugPrint('✅ Facture créée avec succès: $invoiceId');
      return invoiceId;
    } catch (e) {
      debugPrint('❌ Erreur création facture: $e');
      throw Exception('Erreur lors de la création de la facture: $e');
    }
  }

  /// Récupère TOUTES les factures pour le magasin actuel
  /// Lit UNIQUEMENT depuis Hive pour afficher toutes les données (online/offline/non synchronisées)
  /// Affiche un badge orange pour les données non synchronisées
  Stream<List<InvoiceModel>> getInvoices() {
    final storeId = _sessionService.currentUserStoreId;
    debugPrint('📋 Lecture des factures depuis Hive pour storeId: $storeId');

    if (storeId == null || storeId.isEmpty) {
      debugPrint('❌ StoreId null ou vide');
      return Stream.value([]);
    }

    // Stream simplifié pour éviter les boucles infinies
    return _invoicesRepository.watch().asyncMap((event) async {
      try {
        final allInvoices = await _invoicesRepository.getAll();
        final filteredInvoices = allInvoices
            .where((hiveInvoice) => hiveInvoice.storeId == storeId)
            .map((hiveInvoice) => hiveInvoice.toInvoiceModel())
            .toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

        return filteredInvoices;
      } catch (e) {
        debugPrint('❌ Erreur lecture factures Hive: $e');
        return <InvoiceModel>[];
      }
    }).handleError((error) {
      debugPrint('❌ Erreur stream factures: $error');
      return <InvoiceModel>[];
    });
  }

  /// Récupère les factures en attente pour le magasin actuel
  /// Lit depuis Hive uniquement pour cohérence avec getInvoices()
  Stream<List<InvoiceModel>> getPendingInvoices() {
    final storeId = _sessionService.currentUserStoreId;
    debugPrint('⏳ Récupération factures en attente depuis Hive pour storeId: $storeId');

    if (storeId == null || storeId.isEmpty) {
      debugPrint('❌ StoreId null ou vide');
      return Stream.value([]);
    }

    return _invoicesRepository.watch().asyncMap((event) async { // Changé en asyncMap
      try {
        // Récupérer les factures en attente pour ce magasin
        final pendingInvoices = (await _invoicesRepository.getAll())
            .where((hiveInvoice) =>
                hiveInvoice.storeId == storeId &&
                hiveInvoice.status == 'pending')
            .map((hiveInvoice) => hiveInvoice.toInvoiceModel())
            .toList();

        // Trier par date décroissante
        pendingInvoices.sort((a, b) => b.createdAt.compareTo(a.createdAt));

        debugPrint('⏳ ${pendingInvoices.length} factures en attente trouvées');
        return pendingInvoices;
      } catch (e) {
        debugPrint('❌ Erreur lecture factures en attente Hive: $e');
        return <InvoiceModel>[];
      }
    }).handleError((error) {
      debugPrint('❌ Erreur stream factures en attente: $error');
      return <InvoiceModel>[];
    });
  }

  /// Récupère une facture par son ID
  Future<InvoiceModel?> getInvoiceById(String invoiceId) async {
    try {
      final doc = await _firestore.collection('invoices').doc(invoiceId).get();
      if (doc.exists) {
        return InvoiceModel.fromFirestore(doc);
      }
      return null;
    } catch (e) {
      debugPrint('Erreur dans InvoiceService.getInvoiceById(): $e');
      return null;
    }
  }

  /// Récupère les items de vente pour une facture (via la commande associée)
  Future<List<SaleItem>> getInvoiceItems(String invoiceId) async {
    try {
      // Récupérer la facture
      final invoice = await getInvoiceById(invoiceId);
      if (invoice == null) {
        debugPrint('Facture non trouvée: $invoiceId');
        return [];
      }

      // Récupérer la vente associée à la commande
      final saleQuery = await _firestore
          .collection('sales')
          .where('orderId', isEqualTo: invoice.orderId)
          .limit(1)
          .get();

      if (saleQuery.docs.isEmpty) {
        debugPrint('Aucune vente trouvée pour la commande: ${invoice.orderId}');
        return [];
      }

      final saleDoc = saleQuery.docs.first;
      final saleData = saleDoc.data();

      // Récupérer les items de vente
      final itemIds = List<String>.from(saleData['itemIds'] ?? []);

      if (itemIds.isEmpty) {
        debugPrint('Aucun item trouvé pour la vente: ${saleDoc.id}');
        return [];
      }

      final items = <SaleItem>[];
      for (final itemId in itemIds) {
        final itemDoc = await _firestore.collection('sale_items').doc(itemId).get();
        if (itemDoc.exists) {
          final itemData = itemDoc.data()!;
          items.add(SaleItem.fromFirestore(itemData, itemDoc.id));
        }
      }

      debugPrint('Items récupérés pour facture $invoiceId: ${items.length}');
      return items;
    } catch (e) {
      debugPrint('Erreur dans InvoiceService.getInvoiceItems(): $e');
      return [];
    }
  }

  /// Marquer une facture comme payée (depuis pending)
  Future<void> markInvoiceAsPaid(String invoiceId, String paymentMethod) async {
    try {
      debugPrint('💰 Marquage facture payée: $invoiceId avec méthode $paymentMethod');
      await _firestore.collection('invoices').doc(invoiceId).update({
        'status': 'paid',
        'paymentMethod': paymentMethod,
        'paidAt': FieldValue.serverTimestamp(),
      });
      debugPrint('✅ Facture marquée comme payée: $invoiceId');
    } catch (e) {
      debugPrint('❌ Erreur marquage facture payée: $e');
      throw Exception('Erreur lors du marquage de la facture comme payée: $e');
    }
  }

  /// Reprendre et payer une facture en attente
  Future<bool> resumePendingInvoice({
    required String invoiceId,
    required String paymentMethod,
  }) async {
    try {
      debugPrint('🔄 Reprise facture en attente: $invoiceId');

      // 1. Vérifier que la facture existe et est en attente
      final invoice = await getInvoiceById(invoiceId);
      if (invoice == null) {
        throw Exception('Facture non trouvée');
      }

      if (!invoice.isPending) {
        throw Exception('Cette facture n\'est pas en attente');
      }

      // 2. Marquer la facture comme payée
      await markInvoiceAsPaid(invoiceId, paymentMethod);

      debugPrint('✅ Facture reprise avec succès: $invoiceId');
      return true;

    } catch (e) {
      debugPrint('❌ Erreur reprise facture: $e');
      throw Exception('Erreur lors de la reprise de la facture: $e');
    }
  }

  /// Annuler une facture en attente
  Future<void> cancelPendingInvoice(String invoiceId) async {
    try {
      debugPrint('🚫 Annulation facture en attente: $invoiceId');
      await _firestore.collection('invoices').doc(invoiceId).update({
        'status': 'cancelled',
        'paidAt': null,
      });
      debugPrint('✅ Facture annulée: $invoiceId');
    } catch (e) {
      debugPrint('❌ Erreur annulation facture: $e');
      throw Exception('Erreur lors de l\'annulation de la facture: $e');
    }
  }

  /// Supprimer une facture (usage limité, principalement pour corrections)
  Future<void> deleteInvoice(String invoiceId) async {
    try {
      await _firestore.collection('invoices').doc(invoiceId).delete();
    } catch (e) {
      throw Exception('Erreur lors de la suppression de la facture: $e');
    }
  }

  /// Synchronise les factures non synchronisées avec Firestore en arrière-plan
  /// Synchronise TOUTES les factures depuis Firestore vers Hive
  /// Contrairement à syncPendingInvoices(), cette méthode récupère toutes les factures
  Future<void> syncAllInvoicesFromFirestore() async {
    // Vérifier la connexion Internet
    if (!_connectivityService.isOnline) {
      debugPrint('🚫 Pas de connexion internet - synchronisation annulée');
      return;
    }

    try {
      debugPrint('🔄 Début synchronisation complète des factures depuis Firestore');

      // Récupérer TOUTES les factures depuis Firestore pour ce store
      final invoicesSnapshot = await _firestore
          .collection('invoices')
          .where('storeId', isEqualTo: _sessionService.currentUserStoreId)
          .orderBy('createdAt', descending: true)
          .get();

      final firestoreInvoices = invoicesSnapshot.docs;
      debugPrint('📦 ${firestoreInvoices.length} factures trouvées dans Firestore pour store: ${_sessionService.currentUserStoreId}');

      // Convertir et sauvegarder dans Hive
      for (final doc in firestoreInvoices) {
        try {
          final invoiceModel = InvoiceModel.fromFirestore(doc);
          final hiveInvoice = InvoiceHiveModel.fromInvoiceModel(doc.id, invoiceModel);

          await _invoicesRepository.put(hiveInvoice.localId, hiveInvoice);
          debugPrint('✅ Facture synchronisée: ${hiveInvoice.invoiceId}');
        } catch (e) {
          debugPrint('❌ Erreur conversion facture ${doc.id}: $e');
        }
      }

      debugPrint('✅ Synchronisation complète des factures terminée');

    } catch (e) {
      debugPrint('❌ Erreur synchronisation complète des factures: $e');
      rethrow;
    }
  }

  Future<void> syncPendingInvoices() async {
    if (!_connectivityService.isOnline) {
      debugPrint('🔌 Hors ligne, synchronisation factures ignorée');
      return;
    }

    try {
      final storeId = _sessionService.currentUserStoreId;
      if (storeId == null) return;

      // Récupérer les factures non synchronisées
      final pendingInvoices = (await _invoicesRepository.getAll())
          .where((hiveInvoice) =>
              hiveInvoice.storeId == storeId &&
              !hiveInvoice.synced)
          .toList();

      if (pendingInvoices.isEmpty) {
        debugPrint('✅ Aucune facture à synchroniser');
        return;
      }

      debugPrint('🔄 Synchronisation de ${pendingInvoices.length} factures...');

      for (final hiveInvoice in pendingInvoices) {
        try {
          // Créer l'InvoiceModel depuis Hive
          final invoice = hiveInvoice.toInvoiceModel();

          // Sauvegarder dans Firestore
          await _firestore.collection('invoices').doc(invoice.id).set(invoice.toFirestore());

          // Marquer comme synchronisée dans Hive
          final syncedInvoice = hiveInvoice.copyWithSynced();
          await _invoicesRepository.put(hiveInvoice.localId, syncedInvoice);

          debugPrint('✅ Facture synchronisée: ${invoice.id}');

        } catch (e) {
          debugPrint('❌ Erreur sync facture ${hiveInvoice.invoiceId}: $e');
          // Continuer avec les autres
        }
      }

      debugPrint('🎉 Synchronisation factures terminée');

    } catch (e) {
      debugPrint('❌ Erreur générale synchronisation factures: $e');
    }
  }

  /// Récupère les statistiques des factures pour le magasin
  Future<Map<String, dynamic>> getInvoiceStats() async {
    try {
      final storeId = _sessionService.currentUserStoreId;
      if (storeId == null) return {};

      final querySnapshot = await _firestore
          .collection('invoices')
          .where('storeId', isEqualTo: storeId)
          .get();

      double totalRevenue = 0.0; // Seulement les factures PAYÉES
      int paidInvoices = 0;
      int pendingInvoices = 0;
      int cancelledInvoices = 0;

      for (final doc in querySnapshot.docs) {
        final data = doc.data();
        final amount = SafeCast.toDoubleDefault(data['totalAmount'], 0.0);
        final status = data['status'] ?? 'pending';

        // Le revenu total ne compte que les factures PAYÉES
        if (status == 'paid') {
          totalRevenue += amount;
          paidInvoices++;
        } else if (status == 'pending') {
          pendingInvoices++;
        } else if (status == 'cancelled') {
          cancelledInvoices++;
        }
      }

      debugPrint('📊 Stats factures - Payées: $paidInvoices, En attente: $pendingInvoices, Annulées: $cancelledInvoices, Revenu: $totalRevenue');

      return {
        'totalRevenue': totalRevenue, // UNIQUEMENT les payées
        'paidInvoices': paidInvoices,
        'pendingInvoices': pendingInvoices,
        'cancelledInvoices': cancelledInvoices,
        'totalInvoices': querySnapshot.docs.length,
      };
    } catch (e) {
      debugPrint('Erreur dans InvoiceService.getInvoiceStats(): $e');
      return {};
    }
  }
}
