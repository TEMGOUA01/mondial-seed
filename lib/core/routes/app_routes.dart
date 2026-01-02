import 'package:flutter/material.dart';
import '../../features/auth/login_screen.dart';
import '../../features/auth/auth_gate.dart';
import '../../features/inventory/inventory_screen.dart'; // Import de InventoryScreen
import '../../features/orders/orders_screen.dart'; // Import de OrdersScreen
import '../../features/deliveries/deliveries_screen.dart'; // Import de DeliveriesScreen
import '../../features/reports/reports_screen.dart'; // Import de ReportsScreen
import '../../features/debug/screens/debug_hive_screen.dart'; // Import de DebugHiveScreen

class AppRoutes {
  static const String authGate = '/';
  static const String login = '/login';
  static const String inventory = '/inventory'; // Route pour l'inventaire
  static const String orders = '/orders'; // Route pour les commandes
  static const String deliveries = '/deliveries'; // Route pour les livraisons
  static const String reports = '/reports'; // Route pour les rapports
  static const String debugHive = '/debug/hive'; // Route pour le debug Hive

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
      case deliveries:
        return const DeliveriesScreen();
      case reports:
        return const ReportsScreen();
      case debugHive:
        return const DebugHiveScreen();
      default:
        return Scaffold(
          body: Center(child: Text('Route "${settings.name}" non trouvée')),
        );
    }
  }
}
