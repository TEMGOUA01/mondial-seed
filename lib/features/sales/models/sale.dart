import 'package:cloud_firestore/cloud_firestore.dart';

class Sale {
  final String id;
  final String storeId;
  final String createdBy;
  final DateTime createdAt;
  final double totalAmount;
  final int itemCount;
  final List<String> itemIds; // IDs des sale_items
  final String? orderId; // ID de la commande associée

  Sale({
    required this.id,
    required this.storeId,
    required this.createdBy,
    required this.createdAt,
    required this.totalAmount,
    required this.itemCount,
    required this.itemIds,
    this.orderId,
  });

  factory Sale.fromFirestore(Map<String, dynamic> data, String id) {
    return Sale(
      id: id,
      storeId: data['storeId'] ?? '',
      createdBy: data['createdBy'] ?? '',
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      totalAmount: (data['totalAmount'] as num?)?.toDouble() ?? 0.0,
      itemCount: data['itemCount'] as int? ?? 0,
      itemIds: List<String>.from(data['itemIds'] ?? []),
      orderId: data['orderId'],
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'storeId': storeId,
      'createdBy': createdBy,
      'createdAt': createdAt,
      'totalAmount': totalAmount,
      'itemCount': itemCount,
      'itemIds': itemIds,
      if (orderId != null) 'orderId': orderId,
    };
  }
}
