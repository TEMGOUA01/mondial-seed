import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'firebase_options.dart';
import 'core/hive/hive_adapters.dart';
import 'core/services/session_service.dart';
import 'core/services/sync_service.dart';
import 'features/reports/services/reports_service.dart';
import 'features/sales/models/pending_sale.dart';
import 'features/inventory/models/product.dart';
import 'features/orders/models/order_hive_model.dart';
import 'features/invoices/models/invoice_hive_model.dart';
import 'features/sales/hive/sales_hive_bootstrap.dart';
import 'features/inventory/hive/inventory_hive_bootstrap.dart';
import 'features/orders/hive/orders_hive_bootstrap.dart';
import 'features/invoices/hive/invoices_hive_bootstrap.dart';
import 'app.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize Firebase (optionnel pour Local First)
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
    FirebaseFirestore.instance.settings = const Settings(
      persistenceEnabled: true,
      cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
    );
  } catch (e) {
    debugPrint('Firebase non disponible, mode Local uniquement');
  }

  // Initialize Hive - POINT CENTRAL LOCAL FIRST
  await Hive.initFlutter();

  // Enregistrement des adapters
  HiveAdapters.register();
  SalesHiveBootstrap.registerAdapters();
  InventoryHiveBootstrap.registerAdapters();
  OrdersHiveBootstrap.registerAdapters();
  InvoicesHiveBootstrap.registerAdapters();

  // OUVERTURE DES BOXES : On les garde ouvertes tout le temps
  await Hive.openBox<Product>('local_products');
  await Hive.openBox<OrderHiveModel>('orders_pending');
  await Hive.openBox<PendingSale>('pending_sales');
  await Hive.openBox<InvoiceHiveModel>('invoices_box');
  await Hive.openBox('dashboard_data');

  runApp(
    MultiProvider(
      providers: [
        Provider<SessionService>(create: (_) => SessionService()),
        Provider<SyncService>(create: (_) => SyncService()),
        Provider<ReportsService>(create: (context) => ReportsService(context.read<SessionService>())),
        // Les autres services seront créés selon les besoins
      ],
      child: const MyApp(),
    ),
  );
}
