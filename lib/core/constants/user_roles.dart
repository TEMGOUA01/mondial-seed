// Énumération des rôles utilisateur dans l'entreprise
enum UserRole {
  boss('Boss', 'Directeur/Propriétaire'),
  manager('Manager', 'Manager de magasin'),
  commercial('Commercial', 'Commercial/Vendeur'),
  secretary('Secrétaire', 'Secrétaire/Accueil'),
  accountant('Comptable', 'Comptable/Finance'),
  warehouse('Magasinier', 'Magasinier/Logistique');

  const UserRole(this.displayName, this.description);

  final String displayName;
  final String description;

  String get value => name;
}

// Permissions disponibles dans l'application
enum Permission {
  // Gestion des utilisateurs
  manageUsers,

  // Gestion des magasins
  manageStores,

  // Gestion des produits
  viewProducts,
  addProducts,
  editProducts,
  deleteProducts,

  // Gestion des commandes
  viewOrders,
  createOrders,
  editOrders,
  approveOrders,

  // Gestion des livraisons
  viewDeliveries,
  createDeliveries,
  editDeliveries,
  approveDeliveries,

  // Gestion des finances
  viewFinancialReports,
  managePricing,
  managePayments,

  // Gestion du stock
  viewStock,
  adjustStock,
  manageInventory,

  // Rapports et analyses
  viewReports,
  exportData,
}

// Permissions par défaut pour chaque rôle
class RolePermissions {
  static const Map<UserRole, List<Permission>> permissions = {
    UserRole.boss: [
      // Le boss a toutes les permissions
      Permission.manageUsers,
      Permission.manageStores,
      Permission.viewProducts,
      Permission.addProducts,
      Permission.editProducts,
      Permission.deleteProducts,
      Permission.viewOrders,
      Permission.createOrders,
      Permission.editOrders,
      Permission.approveOrders,
      Permission.viewDeliveries,
      Permission.createDeliveries,
      Permission.editDeliveries,
      Permission.approveDeliveries,
      Permission.viewFinancialReports,
      Permission.managePricing,
      Permission.managePayments,
      Permission.viewStock,
      Permission.adjustStock,
      Permission.manageInventory,
      Permission.viewReports,
      Permission.exportData,
    ],
    UserRole.commercial: [
      // Le commercial peut voir les produits, créer des commandes, voir les rapports de vente
      Permission.viewProducts,
      Permission.viewOrders,
      Permission.createOrders,
      Permission.editOrders,
      Permission.viewDeliveries,
      Permission.viewStock,
      Permission.viewReports,
    ],
    UserRole.secretary: [
      // La secrétaire gère l'accueil et certaines tâches administratives
      Permission.viewProducts,
      Permission.viewOrders,
      Permission.createOrders,
      Permission.viewDeliveries,
      Permission.createDeliveries,
      Permission.viewStock,
      Permission.viewReports,
    ],
    UserRole.accountant: [
      // Le comptable gère les finances et les rapports
      Permission.viewProducts,
      Permission.viewOrders,
      Permission.viewDeliveries,
      Permission.viewFinancialReports,
      Permission.managePricing,
      Permission.managePayments,
      Permission.viewStock,
      Permission.viewReports,
      Permission.exportData,
    ],
    UserRole.warehouse: [
      // Le magasinier gère le stock et l'inventaire
      Permission.viewProducts,
      Permission.addProducts,
      Permission.editProducts,
      Permission.viewStock,
      Permission.adjustStock,
      Permission.manageInventory,
      Permission.viewDeliveries,
      Permission.createDeliveries,
      Permission.editDeliveries,
    ],
  };

  // Vérifier si un rôle a une permission spécifique
  static bool hasPermission(UserRole role, Permission permission) {
    return permissions[role]?.contains(permission) ?? false;
  }

  // Obtenir toutes les permissions d'un rôle
  static List<Permission> getPermissions(UserRole role) {
    return permissions[role] ?? [];
  }
}
