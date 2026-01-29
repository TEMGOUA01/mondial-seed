import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart'; // Import FirebaseFirestore

import 'package:flutter/foundation.dart'; // Import debugPrint
import '../../../core/services/session_service.dart';
import '../../../core/services/connectivity_service.dart';
import '../../../core/storage/hive_repositories.dart'; // Import du repository
import '../../../core/storage/hive_safe_wrapper.dart' as hive_safe;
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
  final InvoicesRepository _invoicesRepository;

  final bool _verboseLogs = false;

  static const String _invoiceItemsCacheBoxName = 'invoice_items_cache';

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

  Future<void> setInvoicePaidDetails({
    required String invoiceId,
    required String paymentMethod,
    required DateTime paidAt,
    String? cashAccount,
  }) async {
    try {
      final update = <String, dynamic>{
        'status': 'paid',
        'paymentMethod': paymentMethod,
        'paidAt': Timestamp.fromDate(paidAt),
      };
      if (cashAccount != null && cashAccount.trim().isNotEmpty) {
        update['cashAccount'] = cashAccount.trim();
      }
      await _firestore.collection('invoices').doc(invoiceId).update(update);

      try {
        final all = await _invoicesRepository.getAll();
        final matching = all.where((i) => i.invoiceId == invoiceId).toList();
        if (matching.isEmpty) return;

        InvoiceHiveModel best = matching.first;
        for (final candidate in matching.skip(1)) {
          if (_isBetterHiveInvoice(candidate, best)) {
            best = candidate;
          }
        }

        final updatedHive = InvoiceHiveModel(
          localId: best.localId,
          invoiceId: best.invoiceId,
          orderId: best.orderId,
          storeId: best.storeId,
          customerName: best.customerName,
          totalAmount: best.totalAmount,
          paymentMethod: paymentMethod,
          status: 'paid',
          createdAt: best.createdAt,
          paidAt: paidAt,
          synced: true,
        );

        await _invoicesRepository.put(updatedHive.localId, updatedHive);
        for (final candidate in matching) {
          if (candidate.localId != updatedHive.localId) {
            await _invoicesRepository.delete(candidate.localId);
          }
        }
      } catch (_) {
        // ignore hive update
      }
    } catch (e) {
      debugPrint('❌ Erreur setInvoicePaidDetails: $e');
      throw Exception('Erreur setInvoicePaidDetails: $e');
    }
  }

  /// Créer une facture à partir d'une commande existante
  Future<String> createInvoiceFromOrder(
    OrderModel order, {
      String? customerName,
    required String paymentMethod,
    required String status,
  }) async {
    debugPrint('🧾 [CREATE] Début création facture pour commande: ${order.id}');
    debugPrint('📋 [CREATE] Commande - Type: ${order.type}, Total: ${order.totalAmount}, Status: ${order.status}');

    try {
      final storeId = _sessionService.currentUserStoreId;
      if (storeId == null) {
        debugPrint('❌ [CREATE] Pas de storeId dans session');
        throw Exception('Utilisateur non connecté ou magasin non défini');
      }

      debugPrint('🏪 [CREATE] StoreId actuel: $storeId, commande storeId: ${order.storeId}');

      // Vérifier que la commande appartient au bon magasin
      if (order.storeId != storeId) {
        debugPrint('❌ [CREATE] La commande ${order.id} n\'appartient pas au magasin $storeId');
        throw Exception('La commande n\'appartient pas à ce magasin');
      }

      // Créer l'ID de facture
      final invoiceId = _firestore.collection('invoices').doc().id;
      debugPrint('🆔 [CREATE] ID facture généré: $invoiceId');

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

      debugPrint('📝 [CREATE] Facture créée - ID: $invoiceId, OrderId: ${order.id}, Total: ${order.totalAmount}, Status: $status');
      debugPrint('💾 [CREATE] Données facture: ${invoice.toFirestore()}');

      // Sauvegarder dans Firestore (si online)
      if (_connectivityService.isOnline) {
        try {
          debugPrint('☁️ [CREATE] Tentative sauvegarde Firestore...');
          await _firestore.collection('invoices').doc(invoiceId).set(invoice.toFirestore());
          debugPrint('✅ [CREATE] Facture synchronisée Firestore: $invoiceId');

          // Marquer comme synchronisée dans Hive
          invoice = invoice.copyWith(synced: true);
          debugPrint('🔄 [CREATE] Facture marquée comme synchronisée');
        } catch (e) {
          debugPrint('⚠️ [CREATE] Erreur sync Firestore, sauvegarde offline uniquement: $e');
        }
      } else {
        debugPrint('📴 [CREATE] Hors ligne, sauvegarde uniquement dans Hive');
      }

      // Sauvegarder TOUJOURS dans Hive pour l'affichage
      try {
        debugPrint('💾 [CREATE] Sauvegarde dans Hive...');
        final hiveInvoice = InvoiceHiveModel.fromInvoiceModel(invoiceId, invoice);
        await _invoicesRepository.put(hiveInvoice.localId, hiveInvoice);
        debugPrint('✅ [CREATE] Facture sauvegardée Hive: localId=${hiveInvoice.localId}, synced=${invoice.synced}');
        debugPrint('📊 [CREATE] HiveInvoice - invoiceId: ${hiveInvoice.invoiceId}, storeId: ${hiveInvoice.storeId}, status: ${hiveInvoice.status}');
      } catch (e) {
        debugPrint('❌ [CREATE] Erreur sauvegarde Hive: $e');
        debugPrint('🔍 [CREATE] Stack trace Hive: ${StackTrace.current}');
        // Ne pas échouer si Hive échoue
      }

      debugPrint('🎉 [CREATE] Facture créée avec succès: $invoiceId');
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
    if (_verboseLogs) {
      debugPrint('📋 [INVOICES] getInvoices() appelé - storeId: $storeId');
    }

    if (storeId == null || storeId.isEmpty) {
      debugPrint('❌ [INVOICES] StoreId null ou vide - retour liste vide');
      return Stream.value([]);
    }

    if (_verboseLogs) {
      debugPrint('✅ [INVOICES] StoreId valide, création du stream watcher');
    }

    return _debouncedInvoicesStream(
      storeId: storeId,
      loader: () => _loadInvoices(storeId),
    );
  }

  Stream<List<InvoiceModel>> _debouncedInvoicesStream({
    required String storeId,
    required Future<List<InvoiceModel>> Function() loader,
  }) {
    final controller = StreamController<List<InvoiceModel>>();
    StreamSubscription? sub;
    Timer? timer;
    bool disposed = false;

    Future<void> emit() async {
      try {
        final result = await loader();
        if (!disposed) controller.add(result);
      } catch (e) {
        if (!disposed) controller.add(<InvoiceModel>[]);
      }
    }

    controller.onListen = () {
      emit();

      sub = _invoicesRepository.watch().listen(
        (_) {
          timer?.cancel();
          timer = Timer(const Duration(milliseconds: 350), emit);
        },
        onError: (error) {
          debugPrint('❌ [INVOICES] Erreur stream factures: $error');
          if (!disposed) controller.add(<InvoiceModel>[]);
        },
      );
    };

    controller.onCancel = () async {
      disposed = true;
      timer?.cancel();
      await sub?.cancel();
      await controller.close();
    };

    return controller.stream;
  }

  /// Charge les factures de manière asynchrone (pour initialisation)
  Future<List<InvoiceModel>> _loadInvoices(String storeId) async {
    if (_verboseLogs) {
      debugPrint('🔍 [INVOICES] _loadInvoices() appelé pour storeId: $storeId');
    }

    try {
      if (_verboseLogs) {
        debugPrint('⏳ [INVOICES] Récupération de toutes les factures depuis Hive...');
      }
      final allInvoices = await _invoicesRepository.getAll();
      await _dedupeHiveInvoices(storeId: storeId, invoices: allInvoices);
      if (_verboseLogs) {
        debugPrint('📦 [INVOICES] ${allInvoices.length} factures totales trouvées dans Hive');
        debugPrint('🔍 [INVOICES] Repository prêt: ${_invoicesRepository.isReady}');
      }

      if (_verboseLogs && allInvoices.isNotEmpty) {
        debugPrint('📋 [INVOICES] Échantillon des factures Hive:');
        for (var i = 0; i < allInvoices.length && i < 3; i++) {
          final inv = allInvoices[i];
          debugPrint('   - ID: ${inv.invoiceId}, Store: ${inv.storeId}, Status: ${inv.status}, Synced: ${inv.synced}');
        }
      }

      if (_verboseLogs) {
        debugPrint('🔎 [INVOICES] Filtrage pour storeId: $storeId');
      }
      final filteredInvoices = allInvoices
          .where((hiveInvoice) => hiveInvoice.storeId == storeId)
          .map((hiveInvoice) => hiveInvoice.toInvoiceModel())
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

      if (_verboseLogs) {
        debugPrint('✅ [INVOICES] ${filteredInvoices.length} factures filtrées pour le magasin $storeId');
      }

      if (_verboseLogs && filteredInvoices.isNotEmpty) {
        debugPrint('📋 [INVOICES] Échantillon des factures filtrées:');
        for (var i = 0; i < filteredInvoices.length && i < 3; i++) {
          final inv = filteredInvoices[i];
          debugPrint('   - ID: ${inv.id}, OrderId: ${inv.orderId}, Total: ${inv.totalAmount}, Status: ${inv.status}');
        }
      }

      return filteredInvoices;
    } catch (e) {
      debugPrint('❌ [INVOICES] Erreur chargement factures: $e');
      return <InvoiceModel>[];
    }
  }


  /// Récupère les factures en attente pour le magasin actuel
  /// Lit depuis Hive uniquement pour cohérence avec getInvoices()
  Stream<List<InvoiceModel>> getPendingInvoices() {
    final storeId = _sessionService.currentUserStoreId;
    if (_verboseLogs) {
      debugPrint('⏳ [INVOICES] getPendingInvoices() appelé - storeId: $storeId');
    }

    if (storeId == null || storeId.isEmpty) {
      debugPrint('❌ [INVOICES] StoreId null ou vide pour pending invoices');
      return Stream.value([]);
    }

    if (_verboseLogs) {
      debugPrint('✅ [INVOICES] StoreId valide, création du stream watcher pour pending');
    }

    return _debouncedInvoicesStream(
      storeId: storeId,
      loader: () => _loadPendingInvoices(storeId),
    );
  }

  /// Charge les factures en attente de manière asynchrone
  Future<List<InvoiceModel>> _loadPendingInvoices(String storeId) async {
    if (_verboseLogs) {
      debugPrint('🔍 [INVOICES] _loadPendingInvoices() appelé pour storeId: $storeId');
    }

    try {
      if (_verboseLogs) {
        debugPrint('⏳ [INVOICES] Récupération de toutes les factures pour filtrage pending...');
      }
      final allInvoices = await _invoicesRepository.getAll();
      await _dedupeHiveInvoices(storeId: storeId, invoices: allInvoices);
      if (_verboseLogs) {
        debugPrint('📦 [INVOICES] ${allInvoices.length} factures totales pour filtrage pending');
      }

      if (_verboseLogs) {
        debugPrint('🔎 [INVOICES] Filtrage pending: storeId=$storeId AND status=pending');
      }
      final pendingInvoices = allInvoices
          .where((hiveInvoice) =>
              hiveInvoice.storeId == storeId &&
              hiveInvoice.status == 'pending')
          .map((hiveInvoice) => hiveInvoice.toInvoiceModel())
          .toList();

      // Trier par date décroissante
      pendingInvoices.sort((a, b) => b.createdAt.compareTo(a.createdAt));

      if (_verboseLogs) {
        debugPrint('✅ [INVOICES] ${pendingInvoices.length} factures en attente filtrées');
      }

      if (_verboseLogs && pendingInvoices.isNotEmpty) {
        debugPrint('📋 [INVOICES] Échantillon des factures pending:');
        for (var i = 0; i < pendingInvoices.length && i < 3; i++) {
          final inv = pendingInvoices[i];
          debugPrint('   - ID: ${inv.id}, OrderId: ${inv.orderId}, Total: ${inv.totalAmount}, Status: ${inv.status}');
        }
      } else if (_verboseLogs) {
        debugPrint('⚠️ [INVOICES] Aucune facture en attente trouvée pour storeId: $storeId');
      }

      return pendingInvoices;
    } catch (e) {
      debugPrint('❌ [INVOICES] Erreur chargement factures en attente: $e');
      return [];
    }
  }

  Future<void> _dedupeHiveInvoices({
    required String storeId,
    required List<InvoiceHiveModel> invoices,
  }) async {
    try {
      final forStore = invoices.where((i) => i.storeId == storeId).toList();
      if (forStore.length <= 1) return;

      final byInvoiceId = <String, List<InvoiceHiveModel>>{};
      for (final inv in forStore) {
        (byInvoiceId[inv.invoiceId] ??= <InvoiceHiveModel>[]).add(inv);
      }

      for (final entry in byInvoiceId.entries) {
        final group = entry.value;
        if (group.length <= 1) continue;

        InvoiceHiveModel best = group.first;
        for (final candidate in group.skip(1)) {
          if (_isBetterHiveInvoice(candidate, best)) {
            best = candidate;
          }
        }

        for (final candidate in group) {
          if (candidate.localId == best.localId) continue;
          await _invoicesRepository.delete(candidate.localId);
        }

        if (best.localId != best.invoiceId) {
          final normalized = InvoiceHiveModel(
            localId: best.invoiceId,
            invoiceId: best.invoiceId,
            orderId: best.orderId,
            storeId: best.storeId,
            customerName: best.customerName,
            totalAmount: best.totalAmount,
            paymentMethod: best.paymentMethod,
            status: best.status,
            createdAt: best.createdAt,
            paidAt: best.paidAt,
            synced: best.synced,
          );
          await _invoicesRepository.put(normalized.localId, normalized);
          await _invoicesRepository.delete(best.localId);
        }
      }
    } catch (e) {
      debugPrint('❌ [INVOICES] Erreur déduplication Hive factures: $e');
    }
  }

  bool _isBetterHiveInvoice(InvoiceHiveModel a, InvoiceHiveModel b) {
    if (a.status == 'paid' && b.status != 'paid') return true;
    if (a.status != 'paid' && b.status == 'paid') return false;

    if (a.synced && !b.synced) return true;
    if (!a.synced && b.synced) return false;

    final aPaid = a.paidAt?.millisecondsSinceEpoch ?? -1;
    final bPaid = b.paidAt?.millisecondsSinceEpoch ?? -1;
    if (aPaid != bPaid) return aPaid > bPaid;

    return a.createdAt.isAfter(b.createdAt);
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
    debugPrint('🔍 [ITEMS] getInvoiceItems() appelé pour invoiceId: $invoiceId');

    try {
      // 0) Offline-first: lire le cache local
      final cached = _readCachedInvoiceItems(invoiceId);
      if (cached != null) {
        debugPrint('📦 [ITEMS] Cache local trouvé: ${cached.length} items');
        return cached;
      }

      // Récupérer la facture depuis Hive d'abord
      debugPrint('⏳ [ITEMS] Recherche facture dans Hive...');
      final allInvoices = await _invoicesRepository.getAll();
      debugPrint('📦 [ITEMS] ${allInvoices.length} factures trouvées dans Hive');

      final invoiceHive = allInvoices.cast<InvoiceHiveModel?>().firstWhere(
        (inv) => inv?.invoiceId == invoiceId,
        orElse: () => null,
      );

      InvoiceModel? invoice;

      if (invoiceHive == null) {
        debugPrint('⚠️ [ITEMS] Facture $invoiceId non trouvée dans Hive, fallback Firestore...');
        // Fallback vers Firestore
        invoice = await getInvoiceById(invoiceId);
        if (invoice == null) {
          debugPrint('❌ [ITEMS] Facture $invoiceId non trouvée dans Firestore non plus');
          return [];
        }
      } else {
        invoice = invoiceHive.toInvoiceModel();
        debugPrint('✅ [ITEMS] Facture trouvée dans Hive: ${invoice.id}, orderId: ${invoice.orderId}');
      }

      debugPrint('🔄 [ITEMS] Recherche items pour orderId: ${invoice.orderId}');
      // Si hors-ligne, on ne peut pas récupérer les items sur Firestore.
      if (!_connectivityService.isOnline) {
        debugPrint('📴 [ITEMS] Hors ligne et pas de cache: retour liste vide');
        return [];
      }

      final items = await _getSaleItemsByOrderId(invoice.orderId);

      // Sauvegarder en cache pour consultation hors-ligne
      _writeCachedInvoiceItems(invoiceId, items);

      debugPrint('📊 [ITEMS] ${items.length} items trouvés pour facture $invoiceId');
      return items;
    } catch (e) {
      debugPrint('❌ [ITEMS] Erreur dans getInvoiceItems(): $e');
      debugPrint('🔍 [ITEMS] Stack trace: ${StackTrace.current}');
      return [];
    }
  }

  List<SaleItem>? _readCachedInvoiceItems(String invoiceId) {
    try {
      final box = hive_safe.HiveSafe.box<dynamic>(_invoiceItemsCacheBoxName);
      if (box == null) return null;
      final raw = box.get(invoiceId);
      if (raw is! List) return null;

      final items = <SaleItem>[];
      for (final e in raw) {
        if (e is Map) {
          final data = Map<String, dynamic>.from(e);
          final id = SafeCast.toStringValue(data['id']) ?? '';
          items.add(SaleItem.fromFirestore(data, id));
        }
      }
      return items;
    } catch (e) {
      debugPrint('❌ [ITEMS] Erreur lecture cache items facture: $e');
      return null;
    }
  }

  void _writeCachedInvoiceItems(String invoiceId, List<SaleItem> items) {
    try {
      final box = hive_safe.HiveSafe.box<dynamic>(_invoiceItemsCacheBoxName);
      if (box == null) return;
      final payload = items
          .map(
            (i) => <String, dynamic>{
              'id': i.id,
              ...i.toFirestore(),
              // Stocker DateTime directement pour lecture offline (SaleItem.fromFirestore le gère).
              'createdAt': i.createdAt,
            },
          )
          .toList();
      box.put(invoiceId, payload);
    } catch (e) {
      debugPrint('❌ [ITEMS] Erreur écriture cache items facture: $e');
    }
  }

  /// Récupère les items de vente par orderId
  Future<List<SaleItem>> _getSaleItemsByOrderId(String orderId) async {
    debugPrint('🔍 [SALE_ITEMS] _getSaleItemsByOrderId() pour orderId: $orderId');

    try {
      // Récupérer la vente associée à la commande
      debugPrint('📡 [SALE_ITEMS] Requête Firestore pour vente avec orderId: $orderId');
      final saleQuery = await _firestore
          .collection('sales')
          .where('orderId', isEqualTo: orderId)
          .limit(1)
          .get();

      if (saleQuery.docs.isEmpty) {
        debugPrint('⚠️ [SALE_ITEMS] Aucune vente trouvée pour la commande: $orderId');
        return [];
      }

      final saleDoc = saleQuery.docs.first;
      final saleData = saleDoc.data();
      debugPrint('✅ [SALE_ITEMS] Vente trouvée: ${saleDoc.id} pour commande $orderId');

      // Récupérer les items de vente
      final itemIds = List<String>.from(saleData['itemIds'] ?? []);
      debugPrint('📋 [SALE_ITEMS] ${itemIds.length} itemIds trouvés dans la vente');

      if (itemIds.isEmpty) {
        debugPrint('⚠️ [SALE_ITEMS] Aucun itemId dans la vente: ${saleDoc.id}');
        return [];
      }

      if (itemIds.isNotEmpty) {
        debugPrint('📋 [SALE_ITEMS] Échantillon itemIds: ${itemIds.take(3).join(', ')}');
      }

      final items = <SaleItem>[];
      int successCount = 0;
      int errorCount = 0;

      for (final itemId in itemIds) {
        try {
          debugPrint('🔄 [SALE_ITEMS] Récupération item $itemId...');
          final itemDoc = await _firestore.collection('sale_items').doc(itemId).get();
          if (itemDoc.exists) {
            final itemData = itemDoc.data()!;
            final item = SaleItem.fromFirestore(itemData, itemDoc.id);
            items.add(item);
            successCount++;
            debugPrint('✅ [SALE_ITEMS] Item $itemId récupéré: ${item.productName}');
          } else {
            errorCount++;
            debugPrint('⚠️ [SALE_ITEMS] Item $itemId n\'existe pas');
          }
        } catch (e) {
          errorCount++;
          debugPrint('❌ [SALE_ITEMS] Erreur récupération item $itemId: $e');
        }
      }

      debugPrint('📊 [SALE_ITEMS] Résultats: $successCount items récupérés, $errorCount erreurs');
      debugPrint('🎯 [SALE_ITEMS] Total items pour commande $orderId: ${items.length}');

      if (items.isNotEmpty) {
        debugPrint('📋 [SALE_ITEMS] Échantillon des items récupérés:');
        for (var i = 0; i < items.length && i < 3; i++) {
          final item = items[i];
          debugPrint('   - ${item.productName}: ${item.quantity} x ${item.unitPrice} = ${item.totalPrice}');
        }
      }

      return items;
    } catch (e) {
      debugPrint('❌ [SALE_ITEMS] Erreur récupération items pour commande $orderId: $e');
      debugPrint('🔍 [SALE_ITEMS] Stack trace: ${StackTrace.current}');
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
      await _updateInvoiceInHiveAsPaid(invoiceId: invoiceId, paymentMethod: paymentMethod);
      debugPrint('✅ Facture marquée comme payée: $invoiceId');
    } catch (e) {
      debugPrint('❌ Erreur marquage facture payée: $e');
      throw Exception('Erreur lors du marquage de la facture comme payée: $e');
    }
  }

  Future<void> _updateInvoiceInHiveAsPaid({
    required String invoiceId,
    required String paymentMethod,
  }) async {
    try {
      final all = await _invoicesRepository.getAll();
      final matching = all.where((i) => i.invoiceId == invoiceId).toList();

      if (matching.isEmpty) {
        final remote = await getInvoiceById(invoiceId);
        if (remote == null) return;
        final updated = remote
            .markAsPaid(paymentMethod: paymentMethod)
            .copyWith(synced: true);
        final hiveInvoice = InvoiceHiveModel.fromInvoiceModel(invoiceId, updated);
        await _invoicesRepository.put(hiveInvoice.localId, hiveInvoice);
        return;
      }

      InvoiceHiveModel best = matching.first;
      for (final candidate in matching.skip(1)) {
        if (_isBetterHiveInvoice(candidate, best)) {
          best = candidate;
        }
      }

      final paidAt = DateTime.now();
      final updatedHive = InvoiceHiveModel(
        localId: best.invoiceId,
        invoiceId: best.invoiceId,
        orderId: best.orderId,
        storeId: best.storeId,
        customerName: best.customerName,
        totalAmount: best.totalAmount,
        paymentMethod: paymentMethod,
        status: 'paid',
        createdAt: best.createdAt,
        paidAt: paidAt,
        synced: true,
      );

      await _invoicesRepository.put(updatedHive.localId, updatedHive);
      for (final candidate in matching) {
        if (candidate.localId != updatedHive.localId) {
          await _invoicesRepository.delete(candidate.localId);
        }
      }
    } catch (e) {
      debugPrint('❌ [INVOICES] Erreur mise à jour Hive facture payée: $e');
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
    debugPrint('🔄 [SYNC] Début syncAllInvoicesFromFirestore');

    // Vérifier la connexion Internet
    if (!_connectivityService.isOnline) {
      debugPrint('🚫 [SYNC] Pas de connexion internet - synchronisation annulée');
      return;
    }

    debugPrint('✅ [SYNC] Connexion disponible, début synchronisation');

    try {
      final storeId = _sessionService.currentUserStoreId;
      debugPrint('🏪 [SYNC] StoreId pour sync: $storeId');

      if (storeId == null || storeId.isEmpty) {
        debugPrint('⚠️ [SYNC] StoreId null/vide - synchronisation annulée');
        return;
      }

      debugPrint('📡 [SYNC] Requête Firestore en cours...');
      // Récupérer TOUTES les factures depuis Firestore pour ce store
      QuerySnapshot<Map<String, dynamic>> invoicesSnapshot;
      try {
        invoicesSnapshot = await _firestore
            .collection('invoices')
            .where('storeId', isEqualTo: storeId)
            .orderBy('createdAt', descending: true)
            .get();
      } catch (e) {
        debugPrint(
          '⚠️ [SYNC] Requête invoices avec orderBy a échoué: $e',
        );
        debugPrint(
          '⚠️ [SYNC] Fallback sans orderBy (tri local)',
        );
        invoicesSnapshot = await _firestore
            .collection('invoices')
            .where('storeId', isEqualTo: storeId)
            .get();
      }

      final firestoreInvoices = invoicesSnapshot.docs;
      debugPrint('📦 [SYNC] ${firestoreInvoices.length} factures trouvées dans Firestore pour store: $storeId');

      if (firestoreInvoices.isNotEmpty) {
        debugPrint('📋 [SYNC] Échantillon des factures Firestore:');
        for (var i = 0; i < firestoreInvoices.length && i < 3; i++) {
          final doc = firestoreInvoices[i];
          final data = doc.data();
          debugPrint('   - ID: ${doc.id}, OrderId: ${data['orderId']}, Status: ${data['status']}, Total: ${data['totalAmount']}');
        }
      }

      // Convertir et sauvegarder dans Hive
      int successCount = 0;
      int errorCount = 0;

      for (final doc in firestoreInvoices) {
        try {
          debugPrint('🔄 [SYNC] Conversion facture ${doc.id}...');
          final invoiceModel = InvoiceModel.fromFirestore(doc);
          final hiveInvoice = InvoiceHiveModel.fromInvoiceModel(doc.id, invoiceModel);

          debugPrint('💾 [SYNC] Sauvegarde Hive pour ${hiveInvoice.invoiceId} (localId: ${hiveInvoice.localId})...');
          await _invoicesRepository.put(hiveInvoice.localId, hiveInvoice);

          successCount++;
          debugPrint('✅ [SYNC] Facture synchronisée: ${hiveInvoice.invoiceId}');
        } catch (e) {
          errorCount++;
          debugPrint('❌ [SYNC] Erreur conversion facture ${doc.id}: $e');
        }
      }

      debugPrint('📊 [SYNC] Résultats: $successCount succès, $errorCount erreurs');

      // Vérifier que les données sont bien dans Hive après sync
      final allInvoicesAfterSync = await _invoicesRepository.getAll();
      debugPrint('🔍 [SYNC] Vérification post-sync: ${allInvoicesAfterSync.length} factures dans Hive');
      if (allInvoicesAfterSync.isNotEmpty) {
        debugPrint('📋 [SYNC] Échantillon post-sync:');
        for (var i = 0; i < allInvoicesAfterSync.length && i < 2; i++) {
          final inv = allInvoicesAfterSync[i];
          debugPrint('   - ${inv.invoiceId} (${inv.storeId})');
        }
      }

      debugPrint('✅ [SYNC] Synchronisation complète des factures terminée');

    } catch (e) {
      debugPrint('❌ [SYNC] Erreur synchronisation complète des factures: $e');
      debugPrint('🔍 [SYNC] Stack trace: ${StackTrace.current}');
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
