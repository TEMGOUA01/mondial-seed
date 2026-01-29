import 'user_roles.dart';

class PermissionKeys {
  // NOUVELLES PERMISSIONS ERP (cibles)
  static const String canCreateProduct = 'canCreateProduct';
  static const String canViewMargins = 'canViewMargins';
  static const String canBill = 'canBill';
  static const String canViewGlobalStock = 'canViewGlobalStock';
  static const String canManagePermissions = 'canManagePermissions';

  // EXISTANTES (déjà utilisées dans l'app)
  static const String canTransfer = 'canTransfer';
  static const String canReceive = 'canReceive';
  static const String viewMargins = 'viewMargins'; // legacy -> alias de canViewMargins
  static const String manageStores = 'manageStores';

  static const List<String> all = [
    canCreateProduct,
    canViewMargins,
    canBill,
    canViewGlobalStock,
    canManagePermissions,
    canTransfer,
    canReceive,
    viewMargins,
    manageStores,
  ];

  static Map<String, bool> empty() {
    return {for (final k in all) k: false};
  }

  static Map<String, bool> fromRole(String role) {
    final normalized = role.toLowerCase().trim();
    final parsedRole = UserRole.values.firstWhere(
      (r) => r.name.toLowerCase() == normalized,
      orElse: () => UserRole.commercial,
    );

    switch (parsedRole) {
      case UserRole.boss:
        return {
          canCreateProduct: true,
          canViewMargins: true,
          canBill: true,
          canViewGlobalStock: true,
          canManagePermissions: true,
          canTransfer: true,
          canReceive: true,
          viewMargins: true,
          manageStores: true,
        };
      case UserRole.warehouse:
        return {
          canCreateProduct: false,
          canViewMargins: false,
          canBill: false,
          canViewGlobalStock: true,
          canManagePermissions: false,
          canTransfer: true,
          canReceive: true,
          viewMargins: false,
          manageStores: false,
        };
      case UserRole.accountant:
        return {
          canCreateProduct: true,
          canViewMargins: true,
          canBill: false,
          canViewGlobalStock: true,
          canManagePermissions: true,
          canTransfer: false,
          canReceive: false,
          viewMargins: true,
          manageStores: false,
        };
      case UserRole.secretary:
        return {
          canCreateProduct: false,
          canViewMargins: false,
          canBill: false,
          canViewGlobalStock: true,
          canManagePermissions: false,
          canTransfer: false,
          canReceive: false,
          viewMargins: false,
          manageStores: false,
        };
      case UserRole.manager:
        return {
          canCreateProduct: true,
          canViewMargins: false,
          canBill: true,
          canViewGlobalStock: false,
          canManagePermissions: false,
          canTransfer: true,
          canReceive: true,
          viewMargins: false,
          manageStores: false,
        };
      case UserRole.commercial:
        return {
          canCreateProduct: false,
          canViewMargins: false,
          canBill: true,
          canViewGlobalStock: true,
          canManagePermissions: false,
          canTransfer: false,
          canReceive: false,
          viewMargins: false,
          manageStores: false,
        };
    }
  }

  static Map<String, bool> normalize(dynamic raw) {
    if (raw is Map) {
      if (raw.isEmpty) {
        return <String, bool>{};
      }
      final result = empty();
      for (final entry in raw.entries) {
        final key = entry.key.toString();
        if (result.containsKey(key)) {
          result[key] = entry.value == true;
        }
      }

      // Alias rétrocompatibles: viewMargins <-> canViewMargins
      if (result[canViewMargins] != true && result[viewMargins] == true) {
        result[canViewMargins] = true;
      }
      if (result[viewMargins] != true && result[canViewMargins] == true) {
        result[viewMargins] = true;
      }

      return result;
    }
    return <String, bool>{};
  }
}
