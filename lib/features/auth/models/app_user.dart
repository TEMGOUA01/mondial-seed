class AppUser {
  final String id;
  final String name;
  final String role;
  final String storeId;

  AppUser({
    required this.id,
    required this.name,
    required this.role,
    required this.storeId,
  });

  factory AppUser.fromFirestore(Map<String, dynamic> data, String uid) {
    return AppUser(
      id: uid,
      name: data['name'] ?? '',
      role: data['role'] ?? '',
      storeId: data['storeId'] ?? '',
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'name': name,
      'role': role,
      'storeId': storeId,
    };
  }
}
