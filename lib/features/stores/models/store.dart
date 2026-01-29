import 'package:cloud_firestore/cloud_firestore.dart';

class Store {
  final String id;
  final String name;
  final String address;
  final String managerName;
  final DateTime createdAt;
  final bool isActive;
  final bool isWarehouse;
  final bool isConsignment;

  Store({
    required this.id,
    required this.name,
    required this.address,
    required this.managerName,
    required this.createdAt,
    required this.isActive,
    required this.isWarehouse,
    required this.isConsignment,
  });

  factory Store.fromFirestore(Map<String, dynamic> data, String id) {
    final createdAtRaw = data['createdAt'];
    DateTime createdAt = DateTime.now();
    if (createdAtRaw is Timestamp) {
      createdAt = createdAtRaw.toDate();
    } else if (createdAtRaw is DateTime) {
      createdAt = createdAtRaw;
    } else if (createdAtRaw is int) {
      createdAt = DateTime.fromMillisecondsSinceEpoch(createdAtRaw);
    } else if (createdAtRaw is String) {
      final parsed = DateTime.tryParse(createdAtRaw);
      if (parsed != null) createdAt = parsed;
    }

    return Store(
      id: id,
      name: (data['name'] ?? '').toString(),
      address: (data['address'] ?? '').toString(),
      managerName: (data['managerName'] ?? '').toString(),
      createdAt: createdAt,
      isActive: data['isActive'] != false,
      isWarehouse: data['isWarehouse'] == true,
      isConsignment: data['isConsignment'] == true,
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'name': name,
      'address': address,
      'managerName': managerName,
      'createdAt': FieldValue.serverTimestamp(),
      'isActive': isActive,
      'isWarehouse': isWarehouse,
      'isConsignment': isConsignment,
    };
  }

  Store copyWith({
    String? id,
    String? name,
    String? address,
    String? managerName,
    DateTime? createdAt,
    bool? isActive,
    bool? isWarehouse,
    bool? isConsignment,
  }) {
    return Store(
      id: id ?? this.id,
      name: name ?? this.name,
      address: address ?? this.address,
      managerName: managerName ?? this.managerName,
      createdAt: createdAt ?? this.createdAt,
      isActive: isActive ?? this.isActive,
      isWarehouse: isWarehouse ?? this.isWarehouse,
      isConsignment: isConsignment ?? this.isConsignment,
    );
  }
}
