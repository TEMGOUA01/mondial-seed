import 'package:cloud_firestore/cloud_firestore.dart';

/// Modèle représentant une livraison
class DeliveryModel {
  final String id;
  final String orderId; // ID de la commande associée
  final String storeId;
  final String customerName;
  final String customerPhone;
  final String deliveryAddress;
  final double totalAmount;
  final String status; // 'pending', 'in_transit', 'delivered', 'cancelled'
  final DateTime createdAt;
  final DateTime? scheduledDate; // Date prévue de livraison
  final DateTime? deliveredAt; // Date de livraison effective
  final String? deliveryNotes;
  final String? assignedDriver;

  // Champs préparatoires pour le mode offline (futur)
  final bool isOffline;

  DeliveryModel({
    required this.id,
    required this.orderId,
    required this.storeId,
    required this.customerName,
    required this.customerPhone,
    required this.deliveryAddress,
    required this.totalAmount,
    required this.status,
    required this.createdAt,
    this.scheduledDate,
    this.deliveredAt,
    this.deliveryNotes,
    this.assignedDriver,
    this.isOffline = false,
  });

  /// Créer une instance depuis Firestore
  factory DeliveryModel.fromFirestore(DocumentSnapshot doc) {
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

    return DeliveryModel(
      id: doc.id,
      orderId: data['orderId'] ?? '',
      storeId: data['storeId'] ?? '',
      customerName: data['customerName'] ?? '',
      customerPhone: data['customerPhone'] ?? '',
      deliveryAddress: data['deliveryAddress'] ?? '',
      totalAmount: (data['totalAmount'] as num?)?.toDouble() ?? 0.0,
      status: data['status'] ?? 'pending',
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      scheduledDate: (data['scheduledDate'] as Timestamp?)?.toDate(),
      deliveredAt: (data['deliveredAt'] as Timestamp?)?.toDate(),
      deliveryNotes: data['deliveryNotes'],
      assignedDriver: data['assignedDriver'],
      isOffline: false, // Les livraisons Firestore sont synchronisées
    );
  }

  /// Convertir pour Firestore
  Map<String, dynamic> toFirestore() {
    return {
      'orderId': orderId,
      'storeId': storeId,
      'customerName': customerName,
      'customerPhone': customerPhone,
      'deliveryAddress': deliveryAddress,
      'totalAmount': totalAmount,
      'status': status,
      'createdAt': FieldValue.serverTimestamp(),
      'scheduledDate': scheduledDate,
      'deliveredAt': deliveredAt,
      'deliveryNotes': deliveryNotes,
      'assignedDriver': assignedDriver,
    };
  }

  /// Copie avec modifications
  DeliveryModel copyWith({
    String? id,
    String? orderId,
    String? storeId,
    String? customerName,
    String? customerPhone,
    String? deliveryAddress,
    double? totalAmount,
    String? status,
    DateTime? createdAt,
    DateTime? scheduledDate,
    DateTime? deliveredAt,
    String? deliveryNotes,
    String? assignedDriver,
    bool? isOffline,
  }) {
    return DeliveryModel(
      id: id ?? this.id,
      orderId: orderId ?? this.orderId,
      storeId: storeId ?? this.storeId,
      customerName: customerName ?? this.customerName,
      customerPhone: customerPhone ?? this.customerPhone,
      deliveryAddress: deliveryAddress ?? this.deliveryAddress,
      totalAmount: totalAmount ?? this.totalAmount,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      scheduledDate: scheduledDate ?? this.scheduledDate,
      deliveredAt: deliveredAt ?? this.deliveredAt,
      deliveryNotes: deliveryNotes ?? this.deliveryNotes,
      assignedDriver: assignedDriver ?? this.assignedDriver,
      isOffline: isOffline ?? this.isOffline,
    );
  }

  /// Obtenir la couleur du statut
  static String getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'pending':
        return 'orange';
      case 'in_transit':
        return 'blue';
      case 'delivered':
        return 'green';
      case 'cancelled':
        return 'red';
      default:
        return 'grey';
    }
  }

  /// Obtenir le libellé du statut en français
  static String getStatusLabel(String status) {
    switch (status.toLowerCase()) {
      case 'pending':
        return 'En attente';
      case 'in_transit':
        return 'En cours';
      case 'delivered':
        return 'Livrée';
      case 'cancelled':
        return 'Annulée';
      default:
        return 'Inconnu';
    }
  }
}
