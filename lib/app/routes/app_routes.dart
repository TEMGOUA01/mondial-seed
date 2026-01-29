import 'package:flutter/material.dart';
import '../../features/auth/login_screen.dart';
import '../../features/auth/auth_gate.dart';
import '../../features/inventory/inventory_screen.dart'; // Import de InventoryScreen
import '../../features/orders/orders_screen.dart'; // Import de OrdersScreen
import '../../features/deliveries/deliveries_screen.dart'; // Import de DeliveriesScreen
import '../../features/invoices/screens/invoices_screen.dart';
import '../../features/reports/reports_screen.dart'; // Import de ReportsScreen
import '../../features/reports/margin_report_screen.dart';
import '../../features/debts/ui/debts_screen.dart';
import '../../features/employees/ui/employees_list_screen.dart'; // Import de EmployeesListScreen
import '../../features/employees/ui/create_employee_screen.dart'; // Import de CreateEmployeeScreen
import '../../features/employees/ui/employee_permissions_screen.dart';
import '../../features/debug/screens/debug_hive_screen.dart'; // Import de DebugHiveScreen
import '../../features/stores/ui/manage_stores_screen.dart';
import '../../features/inventory/screens/load_stock_screen.dart';
import '../../features/transfers/ui/transfers_screen.dart';
import '../../features/consignment/ui/consignment_regularization_screen.dart';

class AppRoutes {
  static const String authGate = '/';
  static const String login = '/login';
  static const String inventory = '/inventory'; // Route pour l'inventaire
  static const String orders = '/orders'; // Route pour les commandes
  static const String invoices = '/invoices'; // Route pour les factures
  static const String deliveries = '/deliveries'; // Route pour les livraisons
  static const String reports = '/reports'; // Route pour les rapports
  static const String marginReports = '/reports/margins';
  static const String debts = '/debts';
  static const String employees = '/employees'; // Route pour la liste des employés
  static const String createEmployee = '/employees/create'; // Route pour créer un employé
  static const String employeePermissions = '/employees/permissions';
  static const String debugHive = '/debug/hive'; // Route pour le debug Hive
  static const String manageStores = '/stores/manage';
  static const String transfers = '/transfers';
  static const String loadStock = '/inventory/load-stock';
  static const String consignmentRegularization = '/consignment/regularization';

  /// Génère une route avec ACCÈS AUX PROVIDERS
  /// IMPORTANT: Utilise Builder pour préserver le contexte des providers
  static Route<dynamic> generateRoute(RouteSettings settings) {
    return MaterialPageRoute(
      builder: (context) => _buildRouteWithProviders(context, settings),
      settings: settings,
    );
  }

  /// Construit la route en préservant l'accès aux providers
  static Widget _buildRouteWithProviders(BuildContext context, RouteSettings settings) {
    switch (settings.name) {
      case authGate:
        return const AuthGate();
      case login:
        // ✅ LoginScreen a maintenant accès aux providers !
        return const LoginScreen();
      case inventory:
        return const InventoryScreen();
      case orders:
        return const OrdersScreen();
      case invoices:
        return const InvoicesScreen();
      case deliveries:
        return const DeliveriesScreen();
      case reports:
        return const ReportsScreen();
      case marginReports:
        return const MarginReportScreen();
      case debts:
        return const DebtsScreen();
      case employees:
        return const EmployeesListScreen();
      case createEmployee:
        return const CreateEmployeeScreen();
      case employeePermissions:
        return const EmployeePermissionsScreen();
      case debugHive:
        return const DebugHiveScreen();
      case manageStores:
        return const ManageStoresScreen();
      case transfers:
        return const TransfersScreen();
      case loadStock:
        return const LoadStockScreen();
      case consignmentRegularization:
        return const ConsignmentRegularizationScreen();
      default:
        return Scaffold(
          body: Center(child: Text('Route "${settings.name}" non trouvée')),
        );
    }
  }
}
