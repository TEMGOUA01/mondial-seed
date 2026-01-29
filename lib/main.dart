import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'firebase_options.dart';

// Tes imports de modèles
import 'features/inventory/models/product.dart';
import 'features/inventory/models/embedded_stock.dart';
import 'features/sales/models/pending_sale.dart';
import 'features/orders/models/order_hive_model.dart';
import 'features/invoices/models/invoice_hive_model.dart';
import 'features/stores/models/store.dart';
import 'features/debts/models/debt.dart';

import 'features/sales/hive/sales_hive_bootstrap.dart';
import 'features/inventory/hive/inventory_hive_bootstrap.dart';
import 'features/orders/hive/orders_hive_bootstrap.dart';
import 'features/invoices/hive/invoices_hive_bootstrap.dart';
import 'features/stores/hive/stores_hive_bootstrap.dart';
import 'features/debts/hive/debts_hive_bootstrap.dart';

// COUCHE DE SÉCURITÉ HIVE - ANTI-CRASH
import 'core/storage/hive_safe_wrapper.dart';

// Enregistrement central des adapters Hive
import 'core/hive/hive_adapters.dart';

// REPOSITORIES — initialiser après ouverture des boxes
import 'core/storage/hive_repositories.dart';

import 'features/inventory/models/inventory_item.dart';

// Ton application principale AVEC providers
import 'app/app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final resetHive = const bool.fromEnvironment('RESET_HIVE', defaultValue: false);
  if (resetHive) {
    debugPrint("🧹 NETTOYAGE RADICAL EN COURS...");
    await Hive.deleteFromDisk();
  }

  debugPrint('🔧 Démarrage de l\'application - Initialisation des services');

  try {
    // 0. Initialisation des formats de date français (évite LocaleDataException)
    await initializeDateFormatting('fr_FR', null);

    // 1. Initialisation Firebase
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

    final opts = Firebase.app().options;
    debugPrint(
      '🔥 Firebase options: projectId=${opts.projectId} appId=${opts.appId} apiKey=${opts.apiKey} platform=${kIsWeb ? 'web' : defaultTargetPlatform.name}',
    );

    // 2. Initialisation Hive
    debugPrint('📦 Initialisation de Hive...');
    await Hive.initFlutter();
    debugPrint('✅ Hive initialisé avec succès');

    // 2.a Enregistrer tous les adapters AVANT d'ouvrir les boxes
    debugPrint('⚙️ Enregistrement des adapters Hive...');
    HiveAdapters.register();
    SalesHiveBootstrap.registerAdapters();
    InventoryHiveBootstrap.registerAdapters();
    OrdersHiveBootstrap.registerAdapters();
    InvoicesHiveBootstrap.registerAdapters();
    StoresHiveBootstrap.registerAdapters();
    DebtsHiveBootstrap.registerAdapters();
    debugPrint('✅ Adapters enregistrés');

    // 3. OUVERTURE SÉCURISÉE DES BOXES - types explicites
    debugPrint('📂 Ouverture des boxes Hive sécurisées...');
    await HiveSafe.openBox<Product>('local_products');
    debugPrint('📦 local_products box ouverte');
    await HiveSafe.openBox<InventoryItem>('inventory_items');
    debugPrint('📦 inventory_items box ouverte');
    await HiveSafe.openBox<PendingSale>('pending_sales');
    debugPrint('🛒 pending_sales box ouverte');
    await HiveSafe.openBox<OrderHiveModel>('orders_pending');
    debugPrint('📋 orders_pending box ouverte');
    await HiveSafe.openBox<InvoiceHiveModel>('invoices');
    debugPrint('📄 invoices box ouverte');
    await HiveSafe.openBox<dynamic>('invoice_items_cache');
    debugPrint('🧾 invoice_items_cache box ouverte');
    // Ouvrir settings et current_user typés pour éviter les erreurs de cast
    await HiveSafe.openBox<dynamic>('settings');
    debugPrint('⚙️ settings box ouverte');
    await HiveSafe.openBox<dynamic>('current_user');
    debugPrint('👤 current_user box ouverte');

    // Boxes supplémentaires repérées dans les logs — les ouvrir typées Map pour sécurité
    await HiveSafe.openBox<Map<String, dynamic>>('reports_box');
    debugPrint('📊 reports_box ouverte');
    await HiveSafe.openBox<Map<String, dynamic>>('dashboard_data');
    debugPrint('📈 dashboard_data box ouverte');
    await HiveSafe.openBox<Map<String, dynamic>>('daily_sales');
    debugPrint('💰 daily_sales box ouverte');
    await HiveSafe.openBox<Map<String, dynamic>>('session');
    debugPrint('🔑 session box ouverte');

    // CRITIQUE : ouvrir dashboard_box en tant que Map<String, dynamic>
    await HiveSafe.openBox<dynamic>('dashboard_box');
    debugPrint('📊 dashboard_box ouverte');

    // Ouvrir box stock_movements si on veut stocker objets Hive
    await HiveSafe.openBox<Map<String, dynamic>>('stock_movements');
    debugPrint('🔄 stock_movements box ouverte');

    // Ouvrir box embedded_stock pour le stock embarqué
    await HiveSafe.openBox<EmbeddedStock>('embedded_stock');
    debugPrint('🚚 embedded_stock box ouverte');

    // Ouvrir box stores pour la gestion multi-magasin
    await HiveSafe.openBox<Store>('stores');
    debugPrint('🏬 stores box ouverte');

    // Ouvrir box debts pour les dettes (POS)
    await HiveSafe.openBox<Debt>('debts');
    debugPrint('💳 debts box ouverte');

    debugPrint('✅ HiveSafe: Toutes les boxes ouvertes de manière sécurisée');

    // 3.b Initialiser les repositories qui réutilisent les boxes ouvertes
    final reposReady = await HiveRepositoryProvider.initializeAll();
    if (reposReady) {
      debugPrint('✅ HiveRepositoryProvider: Tous les repositories initialisés');
    } else {
      debugPrint('⚠️ HiveRepositoryProvider: Certaines initialisations ont échoué');
    }

    debugPrint('✅ Initialisation complète terminée');

    // 4. Lancement de l'application
    runApp(const MyApp());
  } catch (e, s) {
    debugPrint('❌ main(): Erreur fatale avant runApp(): $e');
    debugPrint('$s');

    runApp(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'Erreur au démarrage: $e',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
