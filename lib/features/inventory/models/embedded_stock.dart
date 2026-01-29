import 'package:hive/hive.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

part 'embedded_stock.g.dart';

/// Modèle pour le stock embarqué (chargé dans le véhicule/pour tournée)
@HiveType(typeId: 8) // TypeId unique
class EmbeddedStock {
  @HiveField(0)
  final String id;

  @HiveField(1)
  final String productId;

  @HiveField(2)
  final String productName;

  @HiveField(3)
  final String storeId;

  @HiveField(4)
  final String userId; // Vendeur qui a chargé le stock

  @HiveField(5)
  final int loadedQty; // Quantité chargée initialement

  @HiveField(6)
  final int currentQty; // Quantité restante (diminue avec les ventes)

  @HiveField(7)
  final int returnedQty; // Quantité ramenée à la clôture

  @HiveField(8)
  final DateTime loadedAt; // Date de chargement

  @HiveField(9)
  final DateTime? unloadedAt; // Date de déchargement/clôture

  @HiveField(10)
  final bool isActive; // True tant que la tournée n'est pas clôturée

  @HiveField(11)
  final String? notes;

  EmbeddedStock({
    required this.id,
    required this.productId,
    required this.productName,
    required this.storeId,
    required this.userId,
    required this.loadedQty,
    required this.currentQty,
    required this.returnedQty,
    required this.loadedAt,
    this.unloadedAt,
    this.isActive = true,
    this.notes,
  });

  /// Quantité vendue = chargé - restant
  int get soldQty => loadedQty - currentQty;

  /// Quantité perdue/volée = restant - ramené
  int get lostQty => currentQty - returnedQty;

  EmbeddedStock copyWith({
    String? id,
    String? productId,
    String? productName,
    String? storeId,
    String? userId,
    int? loadedQty,
    int? currentQty,
    int? returnedQty,
    DateTime? loadedAt,
    DateTime? unloadedAt,
    bool? isActive,
    String? notes,
  }) {
    return EmbeddedStock(
      id: id ?? this.id,
      productId: productId ?? this.productId,
      productName: productName ?? this.productName,
      storeId: storeId ?? this.storeId,
      userId: userId ?? this.userId,
      loadedQty: loadedQty ?? this.loadedQty,
      currentQty: currentQty ?? this.currentQty,
      returnedQty: returnedQty ?? this.returnedQty,
      loadedAt: loadedAt ?? this.loadedAt,
      unloadedAt: unloadedAt ?? this.unloadedAt,
      isActive: isActive ?? this.isActive,
      notes: notes ?? this.notes,
    );
  }

  /// Convertisseur sécurisé de timestamp
  static DateTime? _convertTimestamp(dynamic timestamp) {
    if (timestamp == null) return null;
    if (timestamp is Timestamp) {
      return timestamp.toDate();
    }
    if (timestamp is DateTime) {
      return timestamp;
    }
    if (timestamp is String) {
      try {
        return DateTime.parse(timestamp);
      } catch (e) {
        return null;
      }
    }
    if (timestamp is int) {
      try {
        return DateTime.fromMillisecondsSinceEpoch(timestamp);
      } catch (e) {
        return null;
      }
    }
    return null;
  }

  Map<String, dynamic> toFirestore() {
    return {
      'id': id,
      'productId': productId,
      'productName': productName,
      'storeId': storeId,
      'userId': userId,
      'loadedQty': loadedQty,
      'currentQty': currentQty,
      'returnedQty': returnedQty,
      'loadedAt': loadedAt,
      'unloadedAt': unloadedAt,
      'isActive': isActive,
      'notes': notes,
    };
  }

  factory EmbeddedStock.fromFirestore(Map<String, dynamic> data, String id) {
    return EmbeddedStock(
      id: id,
      productId: data['productId'] ?? '',
      productName: data['productName'] ?? '',
      storeId: data['storeId'] ?? '',
      userId: data['userId'] ?? '',
      loadedQty: data['loadedQty'] ?? 0,
      currentQty: data['currentQty'] ?? 0,
      returnedQty: data['returnedQty'] ?? 0,
      loadedAt: _convertTimestamp(data['loadedAt']) ?? DateTime.now(),
      unloadedAt: _convertTimestamp(data['unloadedAt']),
      isActive: data['isActive'] ?? true,
      notes: data['notes'],
    );
  }
}
