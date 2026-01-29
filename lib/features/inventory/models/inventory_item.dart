import 'package:cloud_firestore/cloud_firestore.dart';

class InventoryItem {
  final String id;
  final String productId;
  final String storeId;
  final int quantity;
  final DateTime? updatedAt;

  const InventoryItem({
    required this.id,
    required this.productId,
    required this.storeId,
    required this.quantity,
    this.updatedAt,
  });

  InventoryItem copyWith({
    String? id,
    String? productId,
    String? storeId,
    int? quantity,
    DateTime? updatedAt,
  }) {
    return InventoryItem(
      id: id ?? this.id,
      productId: productId ?? this.productId,
      storeId: storeId ?? this.storeId,
      quantity: quantity ?? this.quantity,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  factory InventoryItem.fromFirestore(Map<String, dynamic> data, String id) {
    final productId = data['productId']?.toString().trim() ?? '';
    final storeId = data['storeId']?.toString().trim() ?? '';

    final rawQty = data['quantity'];
    final quantity = rawQty is num ? rawQty.toInt() : 0;

    DateTime? updatedAt;
    final rawUpdatedAt = data['updatedAt'];
    if (rawUpdatedAt is Timestamp) {
      updatedAt = rawUpdatedAt.toDate();
    }

    return InventoryItem(
      id: id,
      productId: productId,
      storeId: storeId,
      quantity: quantity,
      updatedAt: updatedAt,
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'productId': productId,
      'storeId': storeId,
      'quantity': quantity,
      'updatedAt': updatedAt != null ? Timestamp.fromDate(updatedAt!) : null,
    };
  }

  static String makeId({required String productId, required String storeId}) {
    return '${productId.trim()}__${storeId.trim()}';
  }
}
