import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'core/theme/app_theme.dart';
import 'app/routes/app_routes.dart';
import 'core/storage/hive_safe_wrapper.dart';

// Imports des services
import 'core/services/session_service.dart';
import 'core/services/auth_service.dart';
import 'core/services/connectivity_service.dart';
import 'core/services/print_service.dart';
import 'core/services/synchronization_service.dart';
import 'core/storage/hive_repositories.dart';
import 'core/storage/firestore_repositories.dart';
import 'features/reports/services/reports_service.dart';
import 'features/inventory/services/product_service.dart';
import 'features/inventory/services/embedded_stock_service.dart';
import 'features/inventory/services/inventory_service.dart';
import 'features/inventory/services/stock_movement_engine.dart';
import 'features/dashboard/repositories/dashboard_local_repository.dart';
import 'features/stores/services/store_service.dart';
import 'features/sales/services/pos_service.dart';
import 'features/orders/services/order_service.dart';
import 'features/invoices/services/invoice_service.dart';
import 'features/deliveries/services/delivery_service.dart';
import 'features/debts/services/debt_service.dart';
import 'features/reports/services/margin_report_service.dart';
import 'features/sales/services/hybrid_sale_service.dart';

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    debugPrint('🏗️ MyApp: Construction du MultiProvider...');
    return MultiProvider(
      providers: [
        // ===== INFRASTRUCTURE & CORE SERVICES =====
        Provider<AuthService>(create: (_) => AuthService()),
        Provider<SessionService>(create: (_) => SessionService()),
        ChangeNotifierProvider<ConnectivityService>(
          create: (_) => ConnectivityService(),
        ),
        Provider<PrintService>(create: (_) => PrintService()),
        Provider<StockMovementEngine>(
          create: (_) => StockMovementEngine(FirebaseFirestore.instance),
        ),

        // ===== REPOSITORIES =====
        // HIVE
        Provider<ProductsRepository>.value(value: HiveRepositoryProvider.products),
        Provider<InventoryRepository>.value(value: HiveRepositoryProvider.inventory),
        Provider<OrdersRepository>.value(value: HiveRepositoryProvider.orders),
        Provider<InvoicesRepository>.value(value: HiveRepositoryProvider.invoices),
        Provider<EmbeddedStockRepository>.value(value: HiveRepositoryProvider.embeddedStock),
        Provider<StoresRepository>.value(value: HiveRepositoryProvider.stores),
        Provider<PendingSalesRepository>.value(value: HiveRepositoryProvider.pendingSales),
        Provider<GenericRepository>.value(value: HiveRepositoryProvider.settings),
        Provider<DashboardLocalRepository>(
          create: (context) {
            final box = HiveSafe.box<dynamic>('dashboard_box') ?? (throw Exception('Box "dashboard_box" non initialisée.'));
            final repo = DashboardLocalRepository.withBox(box);
            DashboardRepositoryProvider.setInstance(repo);
            return repo;
          },
        ),
        // FIRESTORE
        Provider<ProductsFirestoreRepository>.value(value: FirestoreRepositoryProvider.products),
        Provider<OrdersFirestoreRepository>.value(value: FirestoreRepositoryProvider.orders),
        Provider<InvoicesFirestoreRepository>.value(value: FirestoreRepositoryProvider.invoices),
        Provider<StoresFirestoreRepository>.value(value: FirestoreRepositoryProvider.stores),

        // ===== BUSINESS LOGIC SERVICES =====

        // NOUVEAU SERVICE DE SYNCHRONISATION CENTRALISÉ
        Provider<SynchronizationService>(
          create: (context) => SynchronizationService(
            firestore: FirebaseFirestore.instance,
            // Firestore Repos
            productsFirestore: context.read<ProductsFirestoreRepository>(),
            ordersFirestore: context.read<OrdersFirestoreRepository>(),
            invoicesFirestore: context.read<InvoicesFirestoreRepository>(),
            storesFirestore: context.read<StoresFirestoreRepository>(),
            // Hive Repos
            productsHive: context.read<ProductsRepository>(),
            ordersHive: context.read<OrdersRepository>(),
            invoicesHive: context.read<InvoicesRepository>(),
            storesHive: context.read<StoresRepository>(),
            settingsHive: context.read<GenericRepository>(),
            pendingSalesHive: context.read<PendingSalesRepository>(),
            // Core Services
            connectivity: context.read<ConnectivityService>(),
            session: context.read<SessionService>(),
            stockMovementEngine: context.read<StockMovementEngine>(),
          ),
          lazy: false, // Initialiser immédiatement pour écouter les changements de connectivité
        ),

        ProxyProvider<StoresRepository, StoreService>(
          update: (context, storesRepo, previous) => StoreService(storesRepo),
        ),
        ProxyProvider<SessionService, ReportsService>(
          update: (context, sessionService, previous) => ReportsService(sessionService),
        ),
        ProxyProvider3<DashboardLocalRepository, ConnectivityService, SessionService, ProductService>(
          update: (context, dashboardRepo, connectivity, session, previous) =>
              ProductService(
                dashboardRepository: dashboardRepo,
                connectivityService: connectivity,
                sessionService: session,
              ),
        ),
        ProxyProvider2<ConnectivityService, SessionService, HybridSaleService>(
          update: (context, connectivity, session, previous) => HybridSaleService(
            connectivity,
            session,
            context.read<DashboardLocalRepository>(),
          ),
        ),
        ProxyProvider2<InventoryRepository, ProductsRepository, InventoryService>(
          update: (context, inventoryRepo, productsRepo, previous) =>
              InventoryService(
                firestore: FirebaseFirestore.instance,
                inventoryRepo: inventoryRepo,
                productsRepo: productsRepo,
              ),
        ),
        ProxyProvider2<SessionService, ConnectivityService, OrderService>(
          update: (context, session, connectivity, previous) => OrderService(
            session,
            connectivity,
            HiveRepositoryProvider.orders,
          ),
        ),
        ProxyProvider2<SessionService, ConnectivityService, InvoiceService>(
          update: (context, session, connectivity, previous) => InvoiceService(
            session,
            connectivity,
            HiveRepositoryProvider.invoices,
          ),
        ),
        ProxyProvider4<SessionService, ConnectivityService, EmbeddedStockRepository, ProductsRepository, EmbeddedStockService>(
          update: (context, session, connectivity, embeddedStockRepo, productsRepo, previous) =>
              EmbeddedStockService(session, connectivity, embeddedStockRepo, productsRepo),
        ),
        ProxyProvider2<SessionService, ConnectivityService, DeliveryService>(
          update: (context, session, connectivity, previous) =>
              DeliveryService(session, connectivity),
        ),
        ProxyProvider3<ConnectivityService, SessionService, StockMovementEngine, DebtService>(
          update: (context, connectivity, session, stockEngine, previous) {
            final service = previous ?? DebtService(connectivityService: connectivity, sessionService: session, stockMovementEngine: stockEngine);
            service.initialize();
            return service;
          },
        ),
         Provider<MarginReportService>(
          create: (context) => MarginReportService(
            FirebaseFirestore.instance,
            context.read<SessionService>(),
          ),
        ),

        // PosService (UI Logic)
        ChangeNotifierProxyProvider<ConnectivityService, PosService>(
          create: (_) => PosService(),
          update: (context, connectivity, previous) {
            final posService = previous ?? PosService();
            posService.setDependencies(
              connectivity,
              context.read<SessionService>(),
              context.read<InvoiceService>(),
              context.read<StockMovementEngine>(),
              context.read<ProductService>(),
              context.read<InventoryService>(),
            );
            posService.setEmbeddedStockService(context.read<EmbeddedStockService>());
            posService.setDebtService(context.read<DebtService>());
            return posService;
          },
        ),
      ],
      child: const _MyAppMaterial(),
    );
  }
}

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
