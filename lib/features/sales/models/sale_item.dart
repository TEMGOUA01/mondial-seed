import 'package:cloud_firestore/cloud_firestore.dart';

class SaleItem {
  final String id;
  final String saleId;
  final String productId;
  final String productName;
  final String productCategory;
  final String commercialId;
  final DateTime createdAt;
  final int quantity;
  final double unitPrice;
  final double costPrice;
  final double totalPrice;
  final String storeId;

  SaleItem({
    required this.id,
    required this.saleId,
    required this.productId,
    required this.productName,
    required this.productCategory,
    required this.commercialId,
    required this.createdAt,
    required this.quantity,
    required this.unitPrice,
    required this.costPrice,
    required this.totalPrice,
    required this.storeId,
  });

  factory SaleItem.fromFirestore(Map<String, dynamic> data, String id) {
    final rawCreatedAt = data['createdAt'];
    DateTime createdAt = DateTime.now();
    if (rawCreatedAt is DateTime) {
      createdAt = rawCreatedAt;
    }
    if (rawCreatedAt is Timestamp) {
      createdAt = rawCreatedAt.toDate();
    }
    if (rawCreatedAt is Map && rawCreatedAt['seconds'] is num) {
      // fallback Timestamp-like map
      createdAt = DateTime.fromMillisecondsSinceEpoch(
        ((rawCreatedAt['seconds'] as num).toInt()) * 1000,
      );
    }

    return SaleItem(
      id: id,
      saleId: data['saleId'] ?? '',
      productId: data['productId'] ?? '',
      productName: data['productName'] ?? '',
      productCategory: data['productCategory'] ?? '',
      commercialId: data['commercialId'] ?? '',
      createdAt: createdAt,
      quantity: data['quantity'] as int? ?? 0,
      unitPrice: (data['unitPrice'] as num?)?.toDouble() ?? 0.0,
      costPrice: (data['costPrice'] as num?)?.toDouble() ?? 0.0,
      totalPrice: (data['totalPrice'] as num?)?.toDouble() ?? 0.0,
      storeId: data['storeId'] ?? '',
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'saleId': saleId,
      'productId': productId,
      'productName': productName,
      'productCategory': productCategory,
      'commercialId': commercialId,
      'createdAt': Timestamp.fromDate(createdAt),
      'quantity': quantity,
      'unitPrice': unitPrice,
      'costPrice': costPrice,
      'totalPrice': totalPrice,
      'storeId': storeId,
    };
  }
}
