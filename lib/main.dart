import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'firebase_options.dart';

// Tes imports de modèles
import 'features/inventory/models/product.dart';
import 'features/sales/models/pending_sale.dart';
import 'features/orders/models/order_hive_model.dart';
import 'features/invoices/models/invoice_hive_model.dart';
import 'features/inventory/models/stock_movement_adapter.dart';
import 'features/inventory/models/stock_movement.dart';

// COUCHE DE SÉCURITÉ HIVE - ANTI-CRASH
import 'core/storage/hive_safe_wrapper.dart';

// Enregistrement central des adapters Hive
import 'core/hive/hive_adapters.dart';

// REPOSITORIES — initialiser après ouverture des boxes
import 'core/storage/hive_repositories.dart';

// Ton application principale AVEC providers
import 'app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 0. Initialisation des formats de date français (évite LocaleDataException)
  await initializeDateFormatting('fr_FR', null);

  // 1. Initialisation Firebase
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  // 2. Initialisation Hive
  await Hive.initFlutter();

  // 2.a Enregistrer tous les adapters AVANT d'ouvrir les boxes
  HiveAdapters.register();

  // 3. OUVERTURE SÉCURISÉE DES BOXES - types explicites
  await HiveSafe.openBox<Product>('local_products');
  await HiveSafe.openBox<PendingSale>('pending_sales');
  await HiveSafe.openBox<OrderHiveModel>('orders_pending');
  await HiveSafe.openBox<InvoiceHiveModel>('invoices');
  // Ouvrir settings et current_user typés pour éviter les erreurs de cast
  await HiveSafe.openBox<Map<String, dynamic>>('settings');
  await HiveSafe.openBox<Map<String, dynamic>>('current_user');

  // Boxes supplémentaires repérées dans les logs — les ouvrir typées Map pour sécurité
  await HiveSafe.openBox<Map<String, dynamic>>('reports_box');
  await HiveSafe.openBox<Map<String, dynamic>>('dashboard_data');
  await HiveSafe.openBox<Map<String, dynamic>>('daily_sales');
  await HiveSafe.openBox<Map<String, dynamic>>('session');

  // CRITIQUE : ouvrir dashboard_box en tant que Map<String, dynamic>
  await HiveSafe.openBox<Map<String, dynamic>>('dashboard_box');

  // Ouvrir box stock_movements si on veut stocker objets Hive
  await HiveSafe.openBox<StockMovement>('stock_movements');

  debugPrint('✅ HiveSafe: Toutes les boxes ouvertes de manière sécurisée');

  // 3.b Initialiser les repositories qui réutilisent les boxes ouvertes
  try {
    final reposReady = await HiveRepositoryProvider.initializeAll();
    if (reposReady) {
      debugPrint('✅ HiveRepositoryProvider: Tous les repositories initialisés');
    } else {
      debugPrint(
        '⚠️ HiveRepositoryProvider: Certaines initialisations ont échoué',
      );
    }
  } catch (e, s) {
    debugPrint(
      '❌ HiveRepositoryProvider: Erreur initialisation repositories: $e',
    );
    debugPrint('$s');
  }

  // 4. Lancement de l'application
  runApp(const MyApp());
}
