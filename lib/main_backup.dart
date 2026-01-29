import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart'; // Import ajouté
import 'package:firebase_core/firebase_core.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:provider/provider.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'firebase_options.dart';
import 'core/hive/hive_adapters.dart';
import 'core/storage/hive_safe_wrapper.dart'; // Import ajouté pour HiveSafe
import 'core/services/auth_service.dart';
import 'core/services/session_service.dart';
import 'core/services/connectivity_service.dart';

// Imports des modèles pour les types génériques
import 'features/sales/models/pending_sale.dart';
import 'features/inventory/models/product.dart';
import 'features/orders/models/order_hive_model.dart';
import 'features/invoices/models/invoice_hive_model.dart';

import 'features/sales/hive/sales_hive_bootstrap.dart';
import 'features/inventory/hive/inventory_hive_bootstrap.dart';
import 'features/orders/hive/orders_hive_bootstrap.dart';
import 'features/invoices/hive/invoices_hive_bootstrap.dart';

import 'features/inventory/services/product_service.dart';
import 'features/sales/services/pos_service.dart';
import 'features/inventory/services/inventory_service.dart';
import 'features/sales/services/hybrid_sale_service.dart';
import 'features/sales/services/sync_service.dart';
import 'features/orders/services/order_service.dart';
import 'features/invoices/services/invoice_service.dart';
import 'core/storage/hive_repositories.dart'; // Import ajouté
import 'features/inventory/services/stock_movement_engine.dart'; // Import ajouté
import 'features/deliveries/services/delivery_service.dart'; // Import ajouté
import 'features/dashboard/repositories/dashboard_local_repository.dart'; // Repository dashboard
import 'app.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize date formatting for French locale
  await initializeDateFormatting('fr_FR', null);

  // Initialize Firebase with error handling
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    debugPrint('✅ Firebase initialized successfully');

    // Configure Firestore settings immediately after Firebase init
    FirebaseFirestore.instance.settings = const Settings(
      persistenceEnabled: true,
      cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
    );
    debugPrint('✅ Firestore settings configured');
  } catch (e) {
    debugPrint('⚠️ Firebase initialization failed: $e');
    debugPrint('⚠️ App will continue without Firebase services');
  }

  // Initialize Hive
  await Hive.initFlutter();
  HiveAdapters.register();
  SalesHiveBootstrap.registerAdapters();
  InventoryHiveBootstrap.registerAdapters();
  OrdersHiveBootstrap.registerAdapters();
  InvoicesHiveBootstrap.registerAdapters();

  // Ouvrir les boxes avec HiveSafe pour compatibilité avec l'ancien système
  await HiveSafe.openBox<Product>('local_products');
  await HiveSafe.openBox<PendingSale>('pending_sales');
  await HiveSafe.openBox<OrderHiveModel>('orders_pending');
  await HiveSafe.openBox<InvoiceHiveModel>('invoices');
  await HiveSafe.openBox<Map<String, dynamic>>('settings');
  await HiveSafe.openBox<Map<String, dynamic>>('current_user');
  await HiveSafe.openBox<Map<String, dynamic>>('reports_box');
  await HiveSafe.openBox<Map<String, dynamic>>('dashboard_data');
  await HiveSafe.openBox<Map<String, dynamic>>('daily_sales');
  await HiveSafe.openBox<Map<String, dynamic>>('session');
  await HiveSafe.openBox<Map<String, dynamic>>('dashboard_box');

  // Initialiser tous les repositories Hive via le provider sécurisé
  await HiveRepositoryProvider.initializeAll();

  // Le repository du dashboard s'initialise automatiquement via son singleton

  late ProductService productService;
  late StockMovementEngine stockMovementEngine;

  // Initialiser les services
  final connectivityService = ConnectivityService();
  final sessionService = SessionService();
  await sessionService.init();
  final authService = AuthService();

  // Gérer la dépendance circulaire
  productService = ProductService(
    dashboardRepository: DashboardRepositoryProvider.instance,
    connectivityService: connectivityService,
    sessionService: sessionService,
  );
  stockMovementEngine = StockMovementEngine(FirebaseFirestore.instance);

  final ordersRepository = HiveRepositoryProvider.orders;
  final invoicesRepository = HiveRepositoryProvider.invoices;
  final inventoryService = InventoryService(
    firestore: FirebaseFirestore.instance,
    inventoryRepo: HiveRepositoryProvider.inventory,
    productsRepo: HiveRepositoryProvider.products,
  );
  final orderService = OrderService(
    sessionService,
    connectivityService,
    ordersRepository,
  );
  final invoiceService = InvoiceService(
    sessionService,
    connectivityService,
    invoicesRepository,
  );
  final hybridSaleService = HybridSaleService(
    connectivityService,
    sessionService,
    DashboardRepositoryProvider.instance,
  );
  final deliveryService = DeliveryService(sessionService, connectivityService);
  final pendingSalesRepository = HiveRepositoryProvider.pendingSales;

  final syncService = SyncService(
    pendingSalesRepository,
    stockMovementEngine,
    productService,
  );

  // Utiliser le repository dashboard singleton (déjà initialisé plus haut)

  debugPrint('🚀 Application initialisée avec système offline avancé');

  runApp(
    MultiProvider(
      providers: [
        Provider<AuthService>.value(value: authService),
        Provider<SessionService>.value(value: sessionService),
        ChangeNotifierProvider<ConnectivityService>.value(
          value: connectivityService,
        ),
        Provider<ProductService>.value(value: productService),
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
                _,
                connectivityService,
                sessionService,
                orderService,
                invoiceService,
                stockMovementEngine,
                productService,
                posService,
              ) => posService!
                ..setDependencies(
                  connectivityService,
                  sessionService,
                  invoiceService,
                  stockMovementEngine,
                  productService,
                  inventoryService,
                ),
        ),
        Provider<OrderService>.value(value: orderService),
        Provider<InvoiceService>.value(value: invoiceService),
        Provider<HybridSaleService>.value(value: hybridSaleService),
        Provider<DeliveryService>.value(value: deliveryService),
        ChangeNotifierProvider<SyncService>.value(value: syncService),
        // Le dashboard utilise maintenant DashboardLocalRepository comme source unique de vérité
        // Plus besoin du StreamProvider pour les ventes
      ],
      child: const MyApp(),
    ),
  );
}
