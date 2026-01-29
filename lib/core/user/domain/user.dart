import 'package:equatable/equatable.dart';

class User extends Equatable {
  final String uid;
  final String name;
  final String role;
  final String storeId;
  final Map<String, bool> permissions;

  const User({
    required this.uid,
    required this.name,
    required this.role,
    required this.storeId,
    required this.permissions,
  });

  @override
  List<Object?> get props => [uid, name, role, storeId, permissions];

  User copyWith({
    String? uid,
    String? name,
    String? role,
    String? storeId,
    Map<String, bool>? permissions,
  }) {
    return User(
      uid: uid ?? this.uid,
      name: name ?? this.name,
      role: role ?? this.role,
      storeId: storeId ?? this.storeId,
      permissions: permissions ?? this.permissions,
    );
  }
}
