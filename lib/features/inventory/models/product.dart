import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:hive/hive.dart';

part 'product.g.dart';

@HiveType(typeId: 3)
class Product {
  @HiveField(0)
  final String id;

  @HiveField(1)
  final String name;

  @HiveField(2)
  final String category;

  @HiveField(3)
  final double price;

  @HiveField(8)
  final double costPrice;

  @HiveField(4)
  final int quantity; // Changement de 'stock' à 'quantity'

  @HiveField(5)
  final String storeId;

  @HiveField(6)
  final DateTime? expirationDate;

  @HiveField(7)
  final String sku;

  @HiveField(9)
  final DateTime? updatedAt;

  Product({
    required this.id,
    required this.name,
    required this.category,
    required this.price,
    required this.costPrice,
    required this.quantity, // Changement de 'stock' à 'quantity'
    required this.storeId,
    this.expirationDate,
    required this.sku,
    this.updatedAt,
  });

  /// Validation des catégories autorisées
  static const List<String> _validCategories = [
    'Semences', 'Légumes', 'Fruits', 'Engrais', 'Outils', 'Matériel', 'Autres'
  ];


  static bool _isValidCategory(String category) {
    return _validCategories.contains(category);
  }

  factory Product.fromFirestore(Map<String, dynamic> data, String id) {
    try {
      // Validation et nettoyage du nom
      final rawName = data['name'];
      if (rawName == null) {
        throw ArgumentError('Le nom du produit est obligatoire');
      }
      final name = rawName.toString().trim();
      if (name.isEmpty) {
        throw ArgumentError('Le nom du produit ne peut pas être vide');
      }

      // Validation de la catégorie
      final rawCategory = data['category'];
      if (rawCategory == null) {
        throw ArgumentError('La catégorie du produit est obligatoire');
      }
      final category = rawCategory.toString().trim();
      if (!_isValidCategory(category)) {
        // Si la catégorie n'est pas valide, on la met à "Autres"
        // Mais on garde une trace pour debug
      }

      // Validation du storeId (compat legacy)
      // Certains anciens produits utilisaient d'autres clés (store, store_id, magasinId, etc.).
      final storeId =
          (data['storeId'] ?? data['store'] ?? data['store_id'] ?? data['magasinId'])
                  ?.toString()
                  .trim() ??
              '';
      if (storeId.isEmpty) {
        throw ArgumentError('Le storeId est obligatoire');
      }

      // Gestion sécurisée des nombres avec validation
      final rawPrice = data['price'];
      final price = rawPrice is num ? rawPrice.toDouble() : 0.0;
      if (price < 0) {
        throw ArgumentError('Le prix ne peut pas être négatif: $price');
      }

      final rawCostPrice = data['costPrice'];
      final costPrice = rawCostPrice is num ? rawCostPrice.toDouble() : 0.0;
      if (costPrice < 0) {
        throw ArgumentError('Le prix d\'achat ne peut pas être négatif: $costPrice');
      }

      final rawQuantity = data['quantity'] ?? data['stock'] ?? data['qty'];
      final quantity = rawQuantity is num ? rawQuantity.toInt() : 0;
      if (quantity < 0) {
        throw ArgumentError('La quantité ne peut pas être négative: $quantity');
      }

      // Gestion sécurisée de la date d'expiration
      DateTime? expirationDate;
      if (data['expirationDate'] != null) {
        if (data['expirationDate'] is Timestamp) {
          expirationDate = (data['expirationDate'] as Timestamp).toDate();
          // Validation: la date ne doit pas être dans le passé
          if (expirationDate.isBefore(DateTime.now())) {
            // On garde la date mais on peut logger un avertissement
          }
        }
      }

      DateTime? updatedAt;
      if (data['updatedAt'] is Timestamp) {
        updatedAt = (data['updatedAt'] as Timestamp).toDate();
      }

      return Product(
        id: id,
        name: name,
        category: _isValidCategory(category) ? category : 'Autres',
        price: price,
        costPrice: costPrice,
        quantity: quantity,
        storeId: storeId,
        expirationDate: expirationDate,
        sku: data['sku']?.toString().trim() ?? '',
        updatedAt: updatedAt,
      );
    } catch (e) {
      // En cas d'erreur, retourner un produit par défaut avec l'erreur
    return Product(
      id: id,
        name: 'Erreur de chargement: ${e.toString()}',
        category: 'Erreur',
        price: 0.0,
        costPrice: 0.0,
        quantity: 0,
        storeId: '',
        sku: '',
    );
    }
  }

  Map<String, dynamic> toFirestore() {
    return {
      'name': name,
      'category': category,
      'price': price, // Utilisation du nom de champ 'price' de Firestore
      'costPrice': costPrice,
      'quantity': quantity, // Utilisation du nom de champ 'quantity' de Firestore
      'storeId': storeId,
      'expirationDate': expirationDate != null ? Timestamp.fromDate(expirationDate!) : null,
      'sku': sku,
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }

  Product copyWith({
    String? id,
    String? name,
    String? category,
    double? price,
    double? costPrice,
    int? quantity,
    String? storeId,
    DateTime? expirationDate,
    String? sku,
    DateTime? updatedAt,
  }) {
    return Product(
      id: id ?? this.id,
      name: name ?? this.name,
      category: category ?? this.category,
      price: price ?? this.price,
      costPrice: costPrice ?? this.costPrice,
      quantity: quantity ?? this.quantity,
      storeId: storeId ?? this.storeId,
      expirationDate: expirationDate ?? this.expirationDate,
      sku: sku ?? this.sku,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}