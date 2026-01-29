abstract class UserRepository {
  /// Crée un profil utilisateur dans Firestore
  Future<void> createUserProfile({
    required String uid,
    required String name,
    required String email,
    required String role,
    required String storeId,
    required Map<String, bool> permissions,
  });
}
