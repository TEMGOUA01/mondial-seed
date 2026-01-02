import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:hive/hive.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'core/theme/app_theme.dart';
import 'core/routes/app_routes.dart';
import 'core/storage/hive_safe_wrapper.dart';

// Imports des services
import 'core/services/session_service.dart';
import 'core/services/auth_service.dart';
import 'core/services/sync_service.dart';
import 'core/services/connectivity_service.dart';
import 'core/storage/hive_repositories.dart'; // Import du provider de repositories
import 'features/reports/services/reports_service.dart';
import 'features/inventory/services/product_service.dart';
import 'features/inventory/services/stock_movement_engine.dart';
import 'features/dashboard/repositories/dashboard_local_repository.dart';
import 'features/sales/services/pos_service.dart';
import 'features/orders/services/order_service.dart';
import 'features/invoices/services/invoice_service.dart';
import 'features/deliveries/services/delivery_service.dart';

// Imports des modèles Hive
import 'features/inventory/models/product.dart';
import 'features/sales/models/pending_sale.dart';
import 'features/orders/models/order_hive_model.dart';
import 'features/invoices/models/invoice_hive_model.dart';

/// Application PRINCIPALE avec TOUS les providers
class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    debugPrint('🏗️ MyApp: Construction du MultiProvider...');
    return MultiProvider(
      providers: [
        // INFRASTRUCTURE
        Provider<AuthService>(create: (_) => AuthService()),
        Provider<SessionService>(create: (_) => SessionService()),
        Provider<SyncService>(create: (_) => SyncService()),

        ChangeNotifierProvider<ConnectivityService>(
          create: (_) => ConnectivityService(),
        ),

        // HIVE BOXES (types stricts)
        Provider<Box<Product>?>.value(
          value: HiveSafe.box<Product>('local_products'),
        ),
        Provider<Box<Map<String, dynamic>>?>.value(
          value: HiveSafe.box<Map<String, dynamic>>('dashboard_box'),
        ),

        // Ajout des boxes manquantes (orders / pending_sales / invoices)
        Provider<Box<PendingSale>?>.value(
          value: HiveSafe.box<PendingSale>('pending_sales'),
        ),
        Provider<Box<OrderHiveModel>?>.value(
          value: HiveSafe.box<OrderHiveModel>('orders_pending'),
        ),
        Provider<Box<InvoiceHiveModel>?>.value(
          value: HiveSafe.box<InvoiceHiveModel>('invoices'),
        ),

        // ENGINES
        Provider<StockMovementEngine>(
          create: (_) => StockMovementEngine(FirebaseFirestore.instance),
        ),

        // REPOSITORIES
        Provider<DashboardLocalRepository>(
          create: (context) {
            final dashboardBox = HiveSafe.box<Map<String, dynamic>>(
              'dashboard_box',
            );
            if (dashboardBox == null) {
              throw Exception(
                'Box "dashboard_box" non initialisée. Assurez-vous d\'ouvrir la box dans main() avant runApp.',
              );
            }
            final repo = DashboardLocalRepository.withBox(dashboardBox);
            DashboardRepositoryProvider.setInstance(repo);
            return repo;
          },
        ),

        // SERVICES
        ProxyProvider<SessionService, ReportsService>(
          update: (context, sessionService, previous) =>
              ReportsService(sessionService),
        ),

        ProxyProvider<DashboardLocalRepository, ProductService>(
          update: (context, dashboardRepo, previous) =>
              ProductService(dashboardRepository: dashboardRepo),
        ),

        // Injection mutuelle ProductService <-> StockMovementEngine
        ProxyProvider2<
          ProductService,
          StockMovementEngine,
          StockMovementEngine
        >(
          update: (context, productService, stockEngine, previous) {
            stockEngine.setProductService(productService);
            productService.setStockMovementEngine(stockEngine);
            return stockEngine;
          },
        ),

        // OrderService
        ProxyProvider2<SessionService, ConnectivityService, OrderService>(
          update: (context, session, connectivity, previous) {
            return OrderService(
              session,
              connectivity,
              HiveRepositoryProvider.orders,
            );
          },
        ),

        // InvoiceService
        ProxyProvider2<SessionService, ConnectivityService, InvoiceService>(
          update: (context, session, connectivity, previous) {
            return InvoiceService(
              session,
              connectivity,
              HiveRepositoryProvider.invoices,
            );
          },
        ),

        // DeliveryService
        ProxyProvider2<SessionService, ConnectivityService, DeliveryService>(
          update: (context, session, connectivity, previous) =>
              DeliveryService(session, connectivity),
        ),

        // PosService (ChangeNotifier) — create instance then inject dependencies
        ChangeNotifierProxyProvider6<
          ConnectivityService,
          SessionService,
          OrderService,
          InvoiceService,
          StockMovementEngine,
          ProductService,
          PosService
        >(
          create: (_) => PosService(),
          update:
              (
                context,
                connectivity,
                session,
                orderService,
                invoiceService,
                stockMovementEngine,
                productService,
                previous,
              ) {
                previous!.setDependencies(
                  connectivity,
                  session,
                  orderService,
                  invoiceService,
                  stockMovementEngine,
                  productService,
                );
            return previous;
          },
        ),
      ],
      child: const _MyAppMaterial(),
    );
  }
}

/// Widget interne pour le MaterialApp
class _MyAppMaterial extends StatelessWidget {
  const _MyAppMaterial();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Mondial Seed',
      theme: AppTheme.lightTheme,
      initialRoute: AppRoutes.authGate,
      onGenerateRoute: AppRoutes.generateRoute,
    );
  }
}
