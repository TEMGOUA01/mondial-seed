import 'package:cloud_firestore/cloud_firestore.dart';

enum StockTransferStatus {
  pending,
  completed,
  cancelled,
}

class StockTransfer {
  final String id;
  final String sku;
  final int quantity;

  final String fromStoreId;
  final String toStoreId;

  final String fromProductId;
  final String toProductId;

  final String createdBy;
  final DateTime createdAt;

  final StockTransferStatus status;
  final String? confirmedBy;
  final DateTime? confirmedAt;

  StockTransfer({
    required this.id,
    required this.sku,
    required this.quantity,
    required this.fromStoreId,
    required this.toStoreId,
    required this.fromProductId,
    required this.toProductId,
    required this.createdBy,
    required this.createdAt,
    required this.status,
    this.confirmedBy,
    this.confirmedAt,
  });

  factory StockTransfer.fromFirestore(Map<String, dynamic> data, String id) {
    final statusStr = (data['status'] ?? '').toString();
    final status = StockTransferStatus.values.firstWhere(
      (e) => e.name == statusStr,
      orElse: () => StockTransferStatus.pending,
    );

    DateTime createdAt = DateTime.now();
    final ca = data['createdAt'];
    if (ca is Timestamp) createdAt = ca.toDate();

    DateTime? confirmedAt;
    final coa = data['confirmedAt'];
    if (coa is Timestamp) confirmedAt = coa.toDate();

    return StockTransfer(
      id: id,
      sku: (data['sku'] ?? '').toString(),
      quantity: (data['quantity'] is num)
          ? (data['quantity'] as num).toInt()
          : int.tryParse('${data['quantity']}') ?? 0,
      fromStoreId: (data['fromStoreId'] ?? '').toString(),
      toStoreId: (data['toStoreId'] ?? '').toString(),
      fromProductId: (data['fromProductId'] ?? '').toString(),
      toProductId: (data['toProductId'] ?? '').toString(),
      createdBy: (data['createdBy'] ?? '').toString(),
      createdAt: createdAt,
      status: status,
      confirmedBy: data['confirmedBy']?.toString(),
      confirmedAt: confirmedAt,
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'sku': sku,
      'quantity': quantity,
      'fromStoreId': fromStoreId,
      'toStoreId': toStoreId,
      'fromProductId': fromProductId,
      'toProductId': toProductId,
      'createdBy': createdBy,
      'createdAt': FieldValue.serverTimestamp(),
      'status': status.name,
      'confirmedBy': confirmedBy,
      'confirmedAt': confirmedAt != null ? Timestamp.fromDate(confirmedAt!) : null,
    };
  }
}
