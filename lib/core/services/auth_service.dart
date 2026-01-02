import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../core/storage/hive_safe_wrapper.dart';

/// Service d'authentification Firebase
/// Gère la connexion et récupération des données utilisateur Firestore
class AuthService {
  final FirebaseAuth _firebaseAuth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  /// Authentification avec email/mot de passe
  Future<UserCredential> signInWithEmailAndPassword(String email, String password) async {
    return await _firebaseAuth.signInWithEmailAndPassword(
      email: email,
      password: password,
    );
  }

  /// Liste des rôles autorisés
  static const List<String> _validRoles = ['patronne', 'comptable', 'caissiere', 'stock'];

  /// Valide si un rôle est autorisé
  static bool _isValidRole(String role) {
    return _validRoles.contains(role.toLowerCase());
  }

  /// Valide si un storeId est correct (format basique)
  static bool _isValidStoreId(String storeId) {
    return storeId.isNotEmpty && storeId.length >= 2 && storeId.length <= 50;
  }

  /// Récupère les données utilisateur depuis Firestore
  /// Retourne une Map<String, dynamic> avec uid, name, role, storeId
  /// Lance une exception si les données sont invalides
  Future<Map<String, dynamic>?> getUserData(String uid) async {
    try {
      final doc = await _firestore.collection('users').doc(uid).get();
      if (doc.exists) {
        final data = doc.data()!;
        final name = SafeCast.toStringValue(data['name']);
        final role = SafeCast.toStringValue(data['role']);
        final storeId = SafeCast.toStringValue(data['storeId']);

        // Validation stricte des données
        if (name == null || name.trim().isEmpty) {
          throw Exception('Nom d\'utilisateur manquant ou invalide');
        }

        if (role == null || !_isValidRole(role)) {
          throw Exception('Rôle utilisateur invalide: $role. Rôles autorisés: ${_validRoles.join(", ")}');
        }

        if (storeId == null || !_isValidStoreId(storeId)) {
          throw Exception('StoreId invalide: $storeId');
        }

        return {
          'uid': doc.id,
          'name': name.trim(),
          'role': role.toLowerCase(),
          'storeId': storeId.trim(),
        };
      }
      return null;
    } catch (e) {
      throw Exception('Erreur lors de la récupération des données utilisateur: $e');
    }
  }

  /// Déconnexion Firebase
  Future<void> signOut() async {
    await _firebaseAuth.signOut();
  }

  /// Vérifie si un utilisateur est connecté sur Firebase
  User? get currentUser => _firebaseAuth.currentUser;
}
