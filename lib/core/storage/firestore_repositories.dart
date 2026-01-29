import 'package:cloud_firestore/cloud_firestore.dart';
import '../../../features/inventory/models/product.dart';
import '../../../features/orders/models/order_model.dart';
import '../../../features/invoices/models/invoice_model.dart';
import '../../../features/stores/models/store.dart';

/// Classe de base pour les repositories Firestore.
/// Contient l'instance de Firestore et des méthodes utilitaires.
abstract class FirestoreRepository {
  final FirebaseFirestore firestore;

  FirestoreRepository(this.firestore);
}

/// Repository pour la collection 'products' sur Firestore.
/// Encapsule toutes les requêtes liées aux produits.
class ProductsFirestoreRepository extends FirestoreRepository {
  late final CollectionReference<Product> _productsRef;

  ProductsFirestoreRepository(super.firestore) {
    _productsRef = firestore.collection('products').withConverter<Product>(
          fromFirestore: (snapshot, _) => Product.fromFirestore(snapshot.data()!, snapshot.id),
          toFirestore: (product, _) => product.toFirestore(),
        );
  }

  /// Récupère un seul produit par son ID.
  Future<Product?> getProduct(String id) async {
    final snapshot = await _productsRef.doc(id).get();
    return snapshot.data();
  }

  /// Récupère tous les produits de la collection.
  Future<List<Product>> getAllProducts() async {
    final snapshot = await _productsRef.get();
    return snapshot.docs.map((doc) => doc.data()).toList();
  }

    /// Récupère tous les produits pour un magasin spécifique.
  Future<List<Product>> getProductsByStore(String storeId) async {
    final snapshot = await _productsRef.where('storeId', isEqualTo: storeId).get();
    return snapshot.docs.map((doc) => doc.data()).toList();
  }

  /// Récupère les produits modifiés pour un magasin spécifique depuis une certaine date.
  /// Gère le fallback si l'index composite Firestore est manquant.
  Future<List<Product>> getProductsForSync(String storeId, {DateTime? lastSync}) async {
    Query<Product> query = _productsRef.where('storeId', isEqualTo: storeId);
    
    // Essayer la requête optimisée avec tri (nécessite un index)
    try {
      Query<Product> optimizedQuery;
      if (lastSync != null) {
        optimizedQuery = query
            .where('updatedAt', isGreaterThan: Timestamp.fromDate(lastSync))
            .orderBy('updatedAt');
      } else {
        optimizedQuery = query.orderBy('updatedAt');
      }
      final snapshot = await optimizedQuery.get();
      return snapshot.docs.map((doc) => doc.data()).toList();
    } on FirebaseException catch (e) {
      if (e.code == 'failed-precondition') {
        // Fallback: requête sans tri, filtrage côté client
        final snapshot = await query.get();
        if (lastSync == null) {
          return snapshot.docs.map((doc) => doc.data()).toList();
        } else {
          // Filtrage manuel si la date est fournie
          return snapshot.docs
              .map((doc) => doc.data())
              .where((product) =>
                  product.updatedAt != null && product.updatedAt!.isAfter(lastSync))
              .toList();
        }
      } else {
        rethrow;
      }
    }
  }

  /// Ajoute un nouveau produit à Firestore et retourne son ID.
  Future<String> addProduct(Product product) async {
    final docRef = await _productsRef.add(product);
    return docRef.id;
  }

  /// Met à jour un produit existant dans Firestore.
  Future<void> updateProduct(String id, Product product) async {
    await _productsRef.doc(id).set(product, SetOptions(merge: true));
  }

  /// Supprime un produit (non recommandé, préférer un flag 'isActive').
  Future<void> deleteProduct(String id) async {
    await _productsRef.doc(id).delete();
  }
}

/// Repository pour la collection 'orders' sur Firestore.
class OrdersFirestoreRepository extends FirestoreRepository {
  late final CollectionReference<OrderModel> _ordersRef;

  OrdersFirestoreRepository(super.firestore) {
    _ordersRef = firestore.collection('orders').withConverter<OrderModel>(
          fromFirestore: (snapshot, _) => OrderModel.fromFirestore(snapshot),
          toFirestore: (order, _) => order.toFirestore(),
        );
  }

  /// Récupère une seule commande par son ID.
  Future<OrderModel?> getOrder(String id) async {
    final snapshot = await _ordersRef.doc(id).get();
    return snapshot.data();
  }

  /// Récupère toutes les commandes pour un magasin.
  Future<List<OrderModel>> getOrdersByStore(String storeId) async {
    final snapshot = await _ordersRef.where('storeId', isEqualTo: storeId).get();
    return snapshot.docs.map((doc) => doc.data()).toList();
  }

  /// Ajoute une nouvelle commande et retourne son ID.
  Future<String> addOrder(OrderModel order) async {
    final docRef = await _ordersRef.add(order);
    return docRef.id;
  }

  /// Met à jour une commande existante.
  Future<void> updateOrder(String id, OrderModel order) async {
    await _ordersRef.doc(id).set(order, SetOptions(merge: true));
  }
}

/// Repository pour la collection 'invoices' sur Firestore.
class InvoicesFirestoreRepository extends FirestoreRepository {
  late final CollectionReference<InvoiceModel> _invoicesRef;

  InvoicesFirestoreRepository(super.firestore) {
    _invoicesRef = firestore.collection('invoices').withConverter<InvoiceModel>(
          fromFirestore: (snapshot, _) => InvoiceModel.fromFirestore(snapshot),
          toFirestore: (invoice, _) => invoice.toFirestore(),
        );
  }

  Future<InvoiceModel?> getInvoice(String id) async {
    final snapshot = await _invoicesRef.doc(id).get();
    return snapshot.data();
  }

  Future<List<InvoiceModel>> getInvoicesByStore(String storeId) async {
    final snapshot = await _invoicesRef.where('storeId', isEqualTo: storeId).get();
    return snapshot.docs.map((doc) => doc.data()).toList();
  }

  Future<String> addInvoice(InvoiceModel invoice) async {
    final docRef = await _invoicesRef.add(invoice);
    return docRef.id;
  }
}

/// Repository pour la collection 'stores' sur Firestore.
class StoresFirestoreRepository extends FirestoreRepository {
  late final CollectionReference<Store> _storesRef;

  StoresFirestoreRepository(super.firestore) {
    _storesRef = firestore.collection('stores').withConverter<Store>(
          fromFirestore: (snapshot, _) => Store.fromFirestore(snapshot.data()!, snapshot.id),
          toFirestore: (store, _) => store.toFirestore(),
        );
  }

  Future<Store?> getStore(String id) async {
    final snapshot = await _storesRef.doc(id).get();
    return snapshot.data();
  }

  Future<List<Store>> getAllStores() async {
    final snapshot = await _storesRef.get();
    return snapshot.docs.map((doc) => doc.data()).toList();
  }
}


/// Fournisseur pour les repositories Firestore.
///
/// Gère l'instanciation et l'accès aux différents repositories Firestore,
/// en suivant un modèle similaire au `HiveRepositoryProvider`.
class FirestoreRepositoryProvider {
  // Instance unique de FirebaseFirestore.
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // Instances uniques (singletons) pour chaque repository.
  static final ProductsFirestoreRepository _products = ProductsFirestoreRepository(_firestore);
  static final OrdersFirestoreRepository _orders = OrdersFirestoreRepository(_firestore);
  static final InvoicesFirestoreRepository _invoices = InvoicesFirestoreRepository(_firestore);
  static final StoresFirestoreRepository _stores = StoresFirestoreRepository(_firestore);

  // Getters publics pour accéder aux repositories.
  static ProductsFirestoreRepository get products => _products;
  static OrdersFirestoreRepository get orders => _orders;
  static InvoicesFirestoreRepository get invoices => _invoices;
  static StoresFirestoreRepository get stores => _stores;

  /// NOTE: Pas besoin de méthodes `initializeAll` ou `closeAll` pour Firestore,
  /// la gestion de la connexion est gérée automatiquement par le SDK Firebase.
}
