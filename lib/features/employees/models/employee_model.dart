import 'package:cloud_firestore/cloud_firestore.dart';
import '../../../core/utils/safe_cast.dart';

class EmployeeModel {
  final String id;
  final String name;
  final String email;
  final String role;
  final String storeId;
  final Map<String, bool> permissions;
  final bool isActive;
  final DateTime createdAt;

  EmployeeModel({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    required this.storeId,
    required this.permissions,
    required this.isActive,
    required this.createdAt,
  });

  /// Créer un employé depuis les données Firestore
  factory EmployeeModel.fromFirestore(String id, Map<String, dynamic> data) {
    final rawPerms = data['permissions'];
    final Map<String, bool> permissions;
    if (rawPerms is Map) {
      permissions = rawPerms.map(
        (key, value) => MapEntry(key.toString(), value == true),
      );
    } else {
      permissions = const <String, bool>{};
    }

    return EmployeeModel(
      id: id,
      name: SafeCast.toStringDefault(data['name'], ''),
      email: SafeCast.toStringDefault(data['email'], ''),
      role: SafeCast.toStringDefault(data['role'], ''),
      storeId: SafeCast.toStringDefault(data['storeId'], ''),
      permissions: permissions,
      isActive: SafeCast.toBoolDefault(data['isActive'], true),
      createdAt: data['createdAt'] is Timestamp
          ? (data['createdAt'] as Timestamp).toDate()
          : DateTime.now(),
    );
  }

  /// Convertir l'employé en données Firestore
  Map<String, dynamic> toFirestore() {
    return {
      'name': name,
      'email': email,
      'role': role,
      'storeId': storeId,
      'permissions': permissions,
      'isActive': isActive,
      'createdAt': createdAt,
    };
  }

  /// Créer une copie de l'employé avec des modifications
  EmployeeModel copyWith({
    String? id,
    String? name,
    String? email,
    String? role,
    String? storeId,
    Map<String, bool>? permissions,
    bool? isActive,
    DateTime? createdAt,
  }) {
    return EmployeeModel(
      id: id ?? this.id,
      name: name ?? this.name,
      email: email ?? this.email,
      role: role ?? this.role,
      storeId: storeId ?? this.storeId,
      permissions: permissions ?? this.permissions,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
