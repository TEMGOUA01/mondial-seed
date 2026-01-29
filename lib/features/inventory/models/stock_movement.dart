import 'package:cloud_firestore/cloud_firestore.dart';

enum StockMovementType {
  entry,
  exit,
  adjustment,
  transfer,
  consignmentOut,
}

class StockMovement {
  final String id;
  final String productId;
  final String storeId;
  final StockMovementType type;
  final int quantity;
  final int previousQuantity;
  final int newQuantity;
  final String createdBy;
  final DateTime createdAt;
  final String? comment;

  StockMovement({
    required this.id,
    required this.productId,
    required this.storeId,
    required this.type,
    required this.quantity,
    required this.previousQuantity,
    required this.newQuantity,
    required this.createdBy,
    required this.createdAt,
    this.comment,
  });

  /// Robust factory: accepte Map dynamic-dynamic, gère createdAt absent ou non‑Timestamp
  factory StockMovement.fromFirestore(dynamic rawData, String id) {
    final Map<String, dynamic> data;
    if (rawData == null) {
      data = <String, dynamic>{};
    } else if (rawData is Map<String, dynamic>) {
      data = rawData;
    } else if (rawData is Map) {
      data = Map<String, dynamic>.fromEntries(
        rawData.entries.map((e) => MapEntry(e.key.toString(), e.value)),
      );
    } else {
      data = <String, dynamic>{};
    }

    // Type parsing safe
    final String typeStr = (data['type'] ?? '').toString();
    final StockMovementType type = StockMovementType.values.firstWhere(
      (e) => e.toString().split('.').last == typeStr,
      orElse: () => StockMovementType.adjustment,
    );

    // createdAt support: Timestamp, String, int (msSinceEpoch), DateTime
    DateTime createdAt = DateTime.now();
    final dynamic ca = data['createdAt'];
    try {
      if (ca is Timestamp) {
        createdAt = ca.toDate();
      } else if (ca is DateTime) {
        createdAt = ca;
      } else if (ca is int) {
        createdAt = DateTime.fromMillisecondsSinceEpoch(ca);
      } else if (ca is String) {
        final parsed = DateTime.tryParse(ca);
        if (parsed != null) createdAt = parsed;
      }
    } catch (_) {
      // fallback to now
    }

    return StockMovement(
      id: id,
      productId: data['productId']?.toString() ?? '',
      storeId: data['storeId']?.toString() ?? '',
      type: type,
      quantity: (data['quantity'] is int) ? data['quantity'] as int : int.tryParse('${data['quantity']}') ?? 0,
      previousQuantity: (data['previousQuantity'] is int) ? data['previousQuantity'] as int : int.tryParse('${data['previousQuantity']}') ?? 0,
      newQuantity: (data['newQuantity'] is int) ? data['newQuantity'] as int : int.tryParse('${data['newQuantity']}') ?? 0,
      createdBy: data['createdBy']?.toString() ?? '',
      createdAt: createdAt,
      comment: data['comment'] as String?,
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'productId': productId,
      'storeId': storeId,
      'type': type.toString().split('.').last,
      'quantity': quantity,
      'previousQuantity': previousQuantity,
      'newQuantity': newQuantity,
      'createdBy': createdBy,
      'createdAt': FieldValue.serverTimestamp(),
      'comment': comment,
    };
  }
}

