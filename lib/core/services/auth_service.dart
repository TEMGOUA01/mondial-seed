import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import '../../core/storage/hive_safe_wrapper.dart';
import '../constants/user_roles.dart';
import '../constants/permission_keys.dart';

/// Service d'authentification Firebase
/// Gère la connexion et récupération des données utilisateur Firestore
class AuthService {
  final FirebaseAuth _firebaseAuth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  static bool _looksLikeUuid(String input) {
    final s = input.trim();
    final uuid = RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
    );
    return uuid.hasMatch(s);
  }

  String? _extractLegacyStoreId(Map<String, dynamic> data) {
    final candidates = <String>[
      'legacyId',
      'legacyStoreId',
      'uuid',
      'storeUuid',
      'storeUUID',
      'externalId',
      'externalStoreId',
      'oldId',
    ];
    for (final key in candidates) {
      final v = SafeCast.toStringValue(data[key])?.trim();
      if (v != null && v.isNotEmpty && _looksLikeUuid(v)) {
        return v;
      }
    }
    return null;
  }

  Future<String> _resolveStoreIdToUuid(String storeIdOrAlias) async {
    final raw = storeIdOrAlias.trim();
    if (raw.isEmpty) return raw;
    if (_looksLikeUuid(raw)) return raw;

    try {
      final byId = await _firestore.collection('stores').doc(raw).get();
      if (byId.exists) {
        final data = byId.data();
        final legacy = data == null ? null : _extractLegacyStoreId(data);
        return legacy ?? byId.id;
      }
    } catch (_) {
      // ignore
    }

    try {
      final bySlug = await _firestore
          .collection('stores')
          .where('slug', isEqualTo: raw)
          .limit(1)
          .get();
      if (bySlug.docs.isNotEmpty) {
        return bySlug.docs.first.id;
      }
    } catch (_) {
      // ignore
    }

    try {
      final byName = await _firestore
          .collection('stores')
          .where('name', isEqualTo: raw)
          .limit(1)
          .get();
      if (byName.docs.isNotEmpty) {
        return byName.docs.first.id;
      }
    } catch (_) {
      // ignore
    }

    try {
      final snap = await _firestore.collection('stores').limit(100).get();
      final q = raw.toLowerCase();
      for (final doc in snap.docs) {
        final data = doc.data();
        final name = SafeCast.toStringValue(data['name'])?.trim().toLowerCase();
        final slug = SafeCast.toStringValue(data['slug'])?.trim().toLowerCase();
        final id = doc.id.trim().toLowerCase();
        if (id == q || name == q || slug == q) {
          return doc.id;
        }
      }
    } catch (_) {
      // ignore
    }

    return raw;
  }

  /// Authentification avec email/mot de passe
  Future<UserCredential> signInWithEmailAndPassword(String email, String password) async {
    return await _firebaseAuth.signInWithEmailAndPassword(
      email: email,
      password: password,
    );
  }

  static bool _isValidRole(String role) {
    final normalized = role.toLowerCase().trim();
    return UserRole.values.any((r) => r.name.toLowerCase() == normalized);
  }

  /// Valide si un storeId est correct (format basique)
  static bool _isValidStoreId(String storeId) {
    return storeId.isNotEmpty && storeId.length >= 2 && storeId.length <= 50;
  }

  /// Récupère les données utilisateur depuis Firestore
  /// Retourne une Map string-dynamic avec uid, name, role, storeId
  /// Lance une exception si les données sont invalides
  Future<Map<String, dynamic>?> getUserData(String uid) async {
    try {
      final currentUid = _firebaseAuth.currentUser?.uid;
      final effectiveUid = (currentUid != null && currentUid.isNotEmpty)
          ? currentUid
          : uid;

      if (currentUid != null && currentUid.isNotEmpty && currentUid != uid) {
        debugPrint(
          '⚠️ AuthService.getUserData: uid param != FirebaseAuth.currentUser.uid (param=$uid, current=$currentUid). Utilisation de currentUid.',
        );
      }

      debugPrint('🔐 AuthService.getUserData: fetch users/$effectiveUid');

      final doc = await _firestore.collection('users').doc(effectiveUid).get();
      if (doc.exists) {
        final data = doc.data()!;
        final name = SafeCast.toStringValue(data['name']);
        final role = SafeCast.toStringValue(data['role']);
        final storeId = SafeCast.toStringValue(data['storeId']);
        final permissions = PermissionKeys.normalize(data['permissions']);

        debugPrint(
          '👤 AuthService.getUserData: doc trouvé (uid=${doc.id}) role=$role storeIdRaw=$storeId',
        );

        // Validation stricte des données
        if (name == null || name.trim().isEmpty) {
          throw Exception('Nom d\'utilisateur manquant ou invalide');
        }

        if (role == null || !_isValidRole(role)) {
          throw Exception(
            'Rôle utilisateur invalide: $role. Rôles autorisés: ${UserRole.values.map((e) => e.name).join(", ")}',
          );
        }

        if (storeId == null || !_isValidStoreId(storeId)) {
          throw Exception('StoreId invalide: $storeId');
        }

        final resolvedStoreId = await _resolveStoreIdToUuid(storeId);
        if (resolvedStoreId.isEmpty || !_isValidStoreId(resolvedStoreId)) {
          throw Exception('StoreId non résolu en UUID: $storeId');
        }

        debugPrint(
          '🏬 AuthService.getUserData: storeId résolu => $resolvedStoreId',
        );

        return {
          'uid': doc.id,
          'name': name.trim(),
          'role': role.toLowerCase().trim(),
          // IMPORTANT: storeId "brut" (alias) tel qu'il existe dans Firestore users/{uid}
          // Sert au fallback Hive quand l'UI lit des clés suffixées par storeId.
          'rawStoreId': storeId.trim(),
          'storeId': resolvedStoreId.trim(),
          'permissions': permissions.isEmpty
              ? PermissionKeys.fromRole(role)
              : permissions,
        };
      }
      return null;
    } on FirebaseException catch (e) {
      debugPrint(
        '❌ AuthService.getUserData: FirebaseException code=${e.code} message=${e.message}',
      );
      throw Exception(
        'Erreur Firestore lors de la récupération des données utilisateur: ${e.code} ${e.message}',
      );
    } catch (e) {
      debugPrint('❌ AuthService.getUserData: Exception: $e');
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
