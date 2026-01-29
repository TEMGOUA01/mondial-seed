class AppUser {
  final String id;
  final String name;
  final String role;
  final String storeId;
  final Map<String, bool> permissions;

  AppUser({
    required this.id,
    required this.name,
    required this.role,
    required this.storeId,
    required this.permissions,
  });

  factory AppUser.fromFirestore(Map<String, dynamic> data, String uid) {
    final permsRaw = data['permissions'];
    final Map<String, bool> perms;
    if (permsRaw is Map) {
      perms = permsRaw.map(
        (key, value) => MapEntry(key.toString(), value == true),
      );
    } else {
      perms = const <String, bool>{};
    }

    return AppUser(
      id: uid,
      name: data['name'] ?? '',
      role: data['role'] ?? '',
      storeId: data['storeId'] ?? '',
      permissions: perms,
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'name': name,
      'role': role,
      'storeId': storeId,
      'permissions': permissions,
    };
  }
}
