import '../domain/user.dart';

class UserFirestoreDto {
  final String uid;
  final String name;
  final String role;
  final String storeId;
  final Map<String, bool> permissions;

  UserFirestoreDto({
    required this.uid,
    required this.name,
    required this.role,
    required this.storeId,
    required this.permissions,
  });

  factory UserFirestoreDto.fromFirestore(String uid, Map<String, dynamic> data) {
    final rawPerms = data['permissions'];
    final Map<String, bool> permissions;
    if (rawPerms is Map) {
      permissions = rawPerms.map(
        (key, value) => MapEntry(key.toString(), value == true),
      );
    } else {
      permissions = const <String, bool>{};
    }

    return UserFirestoreDto(
      uid: uid,
      name: data['name'] as String? ?? '',
      role: data['role'] as String? ?? '',
      storeId: data['storeId'] as String? ?? '',
      permissions: permissions,
    );
  }

  User toDomain() {
    return User(
      uid: uid,
      name: name,
      role: role,
      storeId: storeId,
      permissions: permissions,
    );
  }
}
