class AppUser {
  final String uid;
  final String name;
  final String role;
  final String storeId;

  AppUser({
    required this.uid,
    required this.name,
    required this.role,
    required this.storeId,
  });

  factory AppUser.fromFirestore(String uid, Map<String, dynamic> data) {
    return AppUser(
      uid: uid,
      name: data['name'],
      role: data['role'],
      storeId: data['storeId'],
    );
  }
}
