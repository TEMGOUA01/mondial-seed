import 'package:cloud_firestore/cloud_firestore.dart';

class InvoiceModel {
  final String id;
  final String orderId;
  final String storeId;
  final String? customerName;
  final double totalAmount;
  final String paymentMethod;
  final String status; // 'pending' | 'paid' | 'cancelled'
  final DateTime createdAt;
  final DateTime? paidAt;
  final bool synced; // Statut de synchronisation avec Firestore

  InvoiceModel({
    required this.id,
    required this.orderId,
    required this.storeId,
    this.customerName,
    required this.totalAmount,
    required this.paymentMethod,
    required this.status,
    required this.createdAt,
    this.paidAt,
    this.synced = true, // Par défaut synchronisé
  });

  /// Créer depuis Firestore
  factory InvoiceModel.fromFirestore(DocumentSnapshot doc) {
    // Conversion sûre des données Firestore
    final rawData = doc.data();
    final data = rawData is Map<String, dynamic>
        ? rawData
        : rawData is Map
            ? Map<String, dynamic>.fromEntries(
                rawData.entries.map((entry) => MapEntry(
                  entry.key.toString(),
                  entry.value,
                )),
              )
            : <String, dynamic>{};

    return InvoiceModel(
      id: doc.id,
      orderId: data['orderId'] ?? '',
      storeId: data['storeId'] ?? '',
      customerName: data['customerName'],
      totalAmount: (data['totalAmount'] as num?)?.toDouble() ?? 0.0,
      paymentMethod: data['paymentMethod'] ?? 'cash',
      status: data['status'] ?? 'unpaid',
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      paidAt: (data['paidAt'] as Timestamp?)?.toDate(),
      synced: true, // Les données Firestore sont synchronisées
    );
  }

  /// Convertir pour Firestore
  Map<String, dynamic> toFirestore() {
    return {
      'orderId': orderId,
      'storeId': storeId,
      'customerName': customerName,
      'totalAmount': totalAmount,
      'paymentMethod': paymentMethod,
      'status': status,
      'createdAt': FieldValue.serverTimestamp(),
      if (paidAt != null) 'paidAt': Timestamp.fromDate(paidAt!),
    };
  }

  /// Copie avec modifications
  InvoiceModel copyWith({
    String? id,
    String? orderId,
    String? storeId,
    String? customerName,
    double? totalAmount,
    String? paymentMethod,
    String? status,
    DateTime? createdAt,
    DateTime? paidAt,
    bool? synced,
  }) {
    return InvoiceModel(
      id: id ?? this.id,
      orderId: orderId ?? this.orderId,
      storeId: storeId ?? this.storeId,
      customerName: customerName ?? this.customerName,
      totalAmount: totalAmount ?? this.totalAmount,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      paidAt: paidAt ?? this.paidAt,
      synced: synced ?? this.synced,
    );
  }

  /// Marquer comme payée (depuis pending)
  InvoiceModel markAsPaid({required String paymentMethod}) {
    return copyWith(
      status: 'paid',
      paymentMethod: paymentMethod,
      paidAt: DateTime.now(),
    );
  }

  /// Marquer comme annulée
  InvoiceModel markAsCancelled() {
    return copyWith(
      status: 'cancelled',
      paidAt: null,
    );
  }

  /// Vérifier si la facture est en attente
  bool get isPending => status == 'pending';

  /// Vérifier si la facture est payée
  bool get isPaid => status == 'paid';

  /// Vérifier si la facture est annulée
  bool get isCancelled => status == 'cancelled';

  /// Vérifier si la facture affecte la comptabilité (seulement les payées)
  bool get affectsCashFlow => isPaid;
}
