import 'package:flutter/foundation.dart';
import '../../../core/storage/hive_safe_wrapper.dart';

/// Service de gestion de session utilisateur - VERSION SÉCURISÉE
/// Utilise le wrapper sécurisé au lieu d'accès direct à Hive
class SessionService {
  static const String _userKey = 'user';

  /// Initialise la session de manière sécurisée
  /// Plus besoin d'appel manuel à init() - fait automatiquement
  Future<void> init() async {
    // L'initialisation est faite automatiquement dans main.dart
    // Cette méthode est gardée pour compatibilité
  }

  /// Sauvegarde la session utilisateur de manière sécurisée
  Future<void> saveUserSession(Map<String, dynamic> userData) async {
    final sessionBox = HiveSafe.box('current_user');
    if (sessionBox != null) {
      await sessionBox.putSafe(_userKey, userData);
    }
  }

  /// Récupère la session utilisateur depuis Hive de manière sécurisée
  Map<String, dynamic>? getCurrentUser() {
    try {
      final sessionBox = HiveSafe.box('current_user');
      return sessionBox?.getSafe(_userKey) as Map<String, dynamic>?;
    } catch (e) {
      debugPrint('Erreur récupération session: $e');
      return null;
    }
  }

  /// Vérifie si une session utilisateur existe de manière sécurisée
  bool hasSession() {
    try {
      final sessionBox = HiveSafe.box('current_user');
      return sessionBox?.containsKey(_userKey) ?? false;
    } catch (e) {
      return false;
    }
  }

  /// Supprime la session utilisateur (déconnexion) de manière sécurisée
  Future<void> clearSession() async {
    final sessionBox = HiveSafe.box('current_user');
    if (sessionBox != null) {
      await sessionBox.deleteSafe(_userKey);
    }
  }

  /// Récupère l'UID de l'utilisateur connecté
  String? get currentUserId => SafeCast.toStringValue(getCurrentUser()?['uid']);

  /// Récupère le nom de l'utilisateur connecté
  String? get currentUserName => SafeCast.toStringValue(getCurrentUser()?['name']);

  /// Récupère le rôle de l'utilisateur connecté
  String? get currentUserRole => SafeCast.toStringValue(getCurrentUser()?['role']);

  /// Récupère le storeId de l'utilisateur connecté
  String? get currentUserStoreId => SafeCast.toStringValue(getCurrentUser()?['storeId']);
}
