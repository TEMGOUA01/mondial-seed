import 'package:cloud_firestore/cloud_firestore.dart';

class OrderModel {
  final String id; // Peut être localId ou firestoreId selon le contexte
  final String? localId; // ID unique généré localement (UUID)
  final String? firestoreId; // ID Firestore une fois synchronisé
  final String type;
  final String storeId;
  final double totalAmount;
  final String status;
  final DateTime createdAt;

  // Statut de synchronisation avec Firestore
  final bool isSynced; // false = créé localement, true = synchronisé

  OrderModel({
    required this.id,
    this.localId,
    this.firestoreId,
    required this.type,
    required this.storeId,
    required this.totalAmount,
    required this.status,
    required this.createdAt,
    this.isSynced = true, // Par défaut true pour compatibilité
  });

  // Créer depuis Firestore
  factory OrderModel.fromFirestore(DocumentSnapshot doc) {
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

    return OrderModel(
      id: doc.id,
      firestoreId: doc.id,
      localId: data['localId'], // Peut être null si pas défini
      type: data['type'] ?? 'sale',
      storeId: data['storeId'] ?? '',
      totalAmount: (data['totalAmount'] as num?)?.toDouble() ?? 0.0,
      status: data['status'] ?? 'pending',
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      isSynced: true, // Les données Firestore sont synchronisées
    );
  }

  // Convertir pour Firestore
  Map<String, dynamic> toFirestore() {
    return {
      'localId': localId,
      'type': type,
      'storeId': storeId,
      'totalAmount': totalAmount,
      'status': status,
      'createdAt': FieldValue.serverTimestamp(),
      'isSynced': isSynced,
    };
  }

  // Copie avec modifications
  OrderModel copyWith({
    String? id,
    String? localId,
    String? firestoreId,
    String? type,
    String? storeId,
    double? totalAmount,
    String? status,
    DateTime? createdAt,
    bool? isSynced,
  }) {
    return OrderModel(
      id: id ?? this.id,
      localId: localId ?? this.localId,
      firestoreId: firestoreId ?? this.firestoreId,
      type: type ?? this.type,
      storeId: storeId ?? this.storeId,
      totalAmount: totalAmount ?? this.totalAmount,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      isSynced: isSynced ?? this.isSynced,
    );
  }

  // Alias pour compatibilité avec l'ancien code
  bool get synced => isSynced;
}
