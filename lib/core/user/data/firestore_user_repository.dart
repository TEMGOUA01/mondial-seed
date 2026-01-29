import 'package:cloud_firestore/cloud_firestore.dart';
import '../domain/user_repository.dart';

class FirestoreUserRepository implements UserRepository {
  final FirebaseFirestore _firestore;

  FirestoreUserRepository({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  @override
  Future<void> createUserProfile({
    required String uid,
    required String name,
    required String email,
    required String role,
    required String storeId,
    required Map<String, bool> permissions,
  }) async {
    try {
      await _firestore.collection('users').doc(uid).set({
        'name': name,
        'email': email,
        'role': role,
        'storeId': storeId,
        'permissions': permissions,
        'createdAt': FieldValue.serverTimestamp(),
        'isActive': true,
      });
    } catch (e) {
      throw Exception('Erreur lors de la création du profil utilisateur: $e');
    }
  }
}
