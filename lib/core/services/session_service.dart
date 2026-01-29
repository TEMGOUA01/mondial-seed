import 'package:flutter/foundation.dart';
import '../../../core/storage/hive_safe_wrapper.dart';
import '../constants/permission_keys.dart';

/// Service de gestion de session utilisateur - VERSION SÉCURISÉE
/// Utilise le wrapper sécurisé au lieu d'accès direct à Hive
class SessionState {
  final Map<String, dynamic>? user;

  const SessionState({required this.user});

  bool get hasSession => user != null;
}

class SessionService {
  static const String _userKey = 'user';

  static const String _dashboardBoxName = 'dashboard_box';
  static String _todaySalesKey(String storeId) => 'today_sales_$storeId';
  static String _stockValueKey(String storeId) => 'stock_value_$storeId';
  static String _criticalProductsKey(String storeId) => 'critical_products_$storeId';
  static String _lastSyncKey(String storeId) => 'last_sync_$storeId';

  late final ValueNotifier<SessionState> session;

  SessionService() {
    session = ValueNotifier<SessionState>(SessionState(user: getCurrentUser()));
  }

  /// Initialise la session de manière sécurisée
  /// Plus besoin d'appel manuel à init() - fait automatiquement
  Future<void> init() async {
    // L'initialisation est faite automatiquement dans main.dart
    // Cette méthode est gardée pour compatibilité
  }

  /// Sauvegarde la session utilisateur de manière sécurisée
  Future<void> saveUserSession(Map<String, dynamic> userData) async {
    final previousStoreId =
        (SafeCast.toStringValue(getCurrentUser()?['storeId']) ?? '').trim();
    final previousRawStoreId =
        (SafeCast.toStringValue(getCurrentUser()?['rawStoreId']) ?? '').trim();

    final uid = SafeCast.toStringValue(userData['uid']) ?? '';
    final name = SafeCast.toStringValue(userData['name']) ?? '';
    final role = (SafeCast.toStringValue(userData['role']) ?? '').toLowerCase().trim();
    final storeId = SafeCast.toStringValue(userData['storeId']) ?? '';
    final rawStoreId = (SafeCast.toStringValue(userData['rawStoreId']) ?? '').trim();

    final normalizedPermissions = PermissionKeys.normalize(userData['permissions']);
    final permissions = role == 'boss'
        ? PermissionKeys.fromRole(role)
        : (normalizedPermissions.isEmpty
            ? PermissionKeys.fromRole(role)
            : normalizedPermissions);

    final normalizedUser = <String, dynamic>{
      'uid': uid,
      'name': name,
      'role': role,
      'storeId': storeId,
      // StoreId tel qu'il existe dans Firestore users/{uid} (alias possible)
      'rawStoreId': rawStoreId.isNotEmpty ? rawStoreId : previousRawStoreId,
      'permissions': permissions,
    };

    // IMPORTANT (dashboard offline-first):
    // Les clés Hive du dashboard sont suffixées par storeId.
    // Si le storeId évolue (ex: alias "yassa" -> UUID résolu), l'UI lira de nouvelles clés vides
    // et affichera 0. On migre donc une seule fois les valeurs existantes vers le nouveau storeId.
    await _migrateDashboardKeysIfNeeded(
      fromStoreId: previousStoreId,
      toStoreId: storeId.trim(),
    );

    final sessionBox = HiveSafe.box('current_user');
    if (sessionBox != null) {
      await sessionBox.putSafe(_userKey, normalizedUser);
    }

    session.value = SessionState(user: normalizedUser);
  }

  Future<void> _migrateDashboardKeysIfNeeded({
    required String fromStoreId,
    required String toStoreId,
  }) async {
    final fromId = fromStoreId.trim();
    final toId = toStoreId.trim();

    if (fromId.isEmpty || toId.isEmpty) return;
    if (fromId == toId) return;

    final dashboardBox = HiveSafe.box<dynamic>(_dashboardBoxName);
    if (dashboardBox == null) return;

    final mappings = <String, String>{
      _todaySalesKey(fromId): _todaySalesKey(toId),
      _stockValueKey(fromId): _stockValueKey(toId),
      _criticalProductsKey(fromId): _criticalProductsKey(toId),
      _lastSyncKey(fromId): _lastSyncKey(toId),
    };

    for (final entry in mappings.entries) {
      final fromKey = entry.key;
      final toKey = entry.value;

      // Ne pas écraser une valeur déjà présente pour le storeId résolu
      if (dashboardBox.containsKey(toKey)) continue;

      final value = dashboardBox.get(fromKey);
      if (value == null) continue;

      // Mettre à jour storeId dans la payload si c'est une Map
      if (value is Map) {
        final migrated = Map<String, dynamic>.fromEntries(
          value.entries.map(
            (e) => MapEntry(e.key.toString(), e.value),
          ),
        );
        migrated['storeId'] = toId;
        await dashboardBox.putSafe(toKey, migrated);
      } else {
        await dashboardBox.putSafe(toKey, value);
      }
    }
  }

  /// Récupère la session utilisateur depuis Hive de manière sécurisée
  Map<String, dynamic>? getCurrentUser() {
    try {
      final sessionBox = HiveSafe.box('current_user');
      // Utiliser getSafeMap pour une conversion sécurisée des Maps
      return sessionBox?.getSafeMap(_userKey);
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

    session.value = const SessionState(user: null);
  }

  /// Récupère l'UID de l'utilisateur connecté
  String? get currentUserId => SafeCast.toStringValue(getCurrentUser()?['uid']);

  /// Récupère le nom de l'utilisateur connecté
  String? get currentUserName =>
      SafeCast.toStringValue(getCurrentUser()?['name']);

  /// Récupère le rôle de l'utilisateur connecté
  String? get currentUserRole =>
      SafeCast.toStringValue(getCurrentUser()?['role']);

  /// Récupère le storeId de l'utilisateur connecté
  String? get currentUserStoreId =>
      SafeCast.toStringValue(getCurrentUser()?['storeId']);

  /// StoreId brut tel qu'il existe dans Firestore users/{uid} (alias possible)
  String? get currentUserRawStoreId =>
      SafeCast.toStringValue(getCurrentUser()?['rawStoreId']);

  Map<String, bool> get currentUserPermissions {
    final user = getCurrentUser();
    if (user == null) return PermissionKeys.empty();

    final role = (SafeCast.toStringValue(user['role']) ?? '').toLowerCase().trim();
    if (role == 'boss') {
      return PermissionKeys.fromRole(role);
    }

    final normalized = PermissionKeys.normalize(user['permissions']);
    if (normalized.isEmpty) {
      return PermissionKeys.fromRole(role);
    }
    return normalized;
  }

  bool hasPermission(String permissionKey) {
    return currentUserPermissions[permissionKey] == true;
  }

  bool get canCreateProduct => hasPermission(PermissionKeys.canCreateProduct);

  bool get canViewMargins => hasPermission(PermissionKeys.canViewMargins);

  bool get canBill => hasPermission(PermissionKeys.canBill);

  bool get canTransfer => hasPermission(PermissionKeys.canTransfer);

  bool get canReceive => hasPermission(PermissionKeys.canReceive);

  bool get canViewGlobalStock =>
      hasPermission(PermissionKeys.canViewGlobalStock);

  bool get canManagePermissions =>
      hasPermission(PermissionKeys.canManagePermissions);

  bool get canManageStores => hasPermission(PermissionKeys.manageStores);
}
