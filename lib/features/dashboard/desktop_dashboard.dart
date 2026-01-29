import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:intl/intl.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fl_chart/fl_chart.dart';
import '../../core/storage/hive_safe_wrapper.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/stat_card.dart';
import '../../core/widgets/custom_card.dart';
import '../../features/sales/pos_wrapper.dart';
import '../../features/auth/account_screen.dart';
import '../../core/services/session_service.dart';
import '../../core/services/connectivity_service.dart';
import '../../core/constants/permission_keys.dart';
import '../../features/dashboard/repositories/dashboard_local_repository.dart';
import '../../app/routes/app_routes.dart';
import '../../features/debug/services/debug_access_helper.dart';
import '../../features/inventory/models/product.dart';
import '../../features/sales/models/pending_sale.dart';
import '../../features/invoices/models/invoice_hive_model.dart';
import '../../features/orders/models/order_hive_model.dart';
import '../../features/inventory/services/product_service.dart';
import '../../features/sales/services/hybrid_sale_service.dart';
import '../../features/inventory/screens/load_stock_screen.dart';
import '../../features/stores/ui/manage_stores_screen.dart';
import '../../features/stores/services/store_service.dart';
import '../../features/stores/models/store.dart';

const bool _verboseLogs = false;

/// Wrapper pour DesktopDashboard qui attend l'initialisation du repository
class DesktopDashboardWrapper extends StatefulWidget {
  const DesktopDashboardWrapper({super.key});

  @override
  State<DesktopDashboardWrapper> createState() =>
      _DesktopDashboardWrapperState();
}

Widget _buildMonthlySalesChartMulti({
  required Map<String, Map<int, double>> seriesByStoreId,
  required List<Store> stores,
}) {
  final now = DateTime.now();
  final daysInMonth = DateTime(now.year, now.month + 1, 0).day;

  final palette = <Color>[
    AppTheme.emeraldGreen,
    AppTheme.goldenAccent,
    Colors.blue,
    Colors.purple,
    Colors.teal,
    Colors.orange,
    Colors.pink,
    Colors.indigo,
  ];

  final lineBars = <LineChartBarData>[];
  double maxValue = 0.0;

  for (int i = 0; i < stores.length; i++) {
    final store = stores[i];
    final data = seriesByStoreId[store.id] ?? const <int, double>{};
    final color = palette[i % palette.length];

    final spots = <FlSpot>[];
    for (int day = 1; day <= daysInMonth; day++) {
      final value = data[day] ?? 0.0;
      if (value > maxValue) maxValue = value;
      spots.add(FlSpot(day.toDouble(), value));
    }

    lineBars.add(
      LineChartBarData(
        spots: spots,
        isCurved: true,
        color: color,
        barWidth: 3,
        isStrokeCapRound: true,
        dotData: const FlDotData(show: false),
        belowBarData: BarAreaData(
          show: true,
          color: color.withValues(alpha: 0.08),
        ),
      ),
    );
  }

  final maxY = maxValue > 0 ? maxValue * 1.1 : 100000.0;

  return CustomCard(
    child: Container(
      height: 360,
      padding: const EdgeInsets.all(AppTheme.spacingM),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Ventes du mois de ${DateFormat('MMMM yyyy', 'fr').format(now)}',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: AppTheme.spacingM),
          Expanded(
            child: LineChart(
              LineChartData(
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: true,
                  horizontalInterval: maxValue > 0 ? maxValue / 5 : 10000,
                  verticalInterval: 5,
                  getDrawingHorizontalLine: (value) {
                    return FlLine(
                      color: Colors.grey.withValues(alpha: 0.2),
                      strokeWidth: 1,
                    );
                  },
                  getDrawingVerticalLine: (value) {
                    return FlLine(
                      color: Colors.grey.withValues(alpha: 0.2),
                      strokeWidth: 1,
                    );
                  },
                ),
                titlesData: FlTitlesData(
                  show: true,
                  rightTitles: AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  topTitles: AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 30,
                      interval: 5,
                      getTitlesWidget: (value, meta) {
                        if (value.toInt() % 5 == 0 ||
                            value.toInt() == daysInMonth) {
                          return Text(
                            value.toInt().toString(),
                            style: const TextStyle(fontSize: 12),
                          );
                        }
                        return const SizedBox.shrink();
                      },
                    ),
                  ),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      interval: maxValue > 0 ? maxValue / 5 : 10000,
                      reservedSize: 50,
                      getTitlesWidget: (value, meta) {
                        if (value == 0) return const Text('0');

                        String formatted;
                        if (value >= 1000000) {
                          formatted =
                              '${(value / 1000000).toStringAsFixed(1)}M';
                        } else if (value >= 1000) {
                          formatted = '${(value / 1000).toStringAsFixed(0)}k';
                        } else {
                          formatted = value.toStringAsFixed(0);
                        }

                        return Text(
                          formatted,
                          style: const TextStyle(fontSize: 12),
                        );
                      },
                    ),
                  ),
                ),
                borderData: FlBorderData(
                  show: true,
                  border: Border.all(color: Colors.grey.withValues(alpha: 0.3)),
                ),
                minX: 1,
                maxX: daysInMonth.toDouble(),
                minY: 0,
                maxY: maxY,
                lineBarsData: lineBars,
                lineTouchData: LineTouchData(
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipItems: (touchedSpots) {
                      return touchedSpots.map((spot) {
                        final currencyFormat = NumberFormat.currency(
                          locale: 'fr_FR',
                          symbol: 'CFA',
                          decimalDigits: 0,
                        );
                        return LineTooltipItem(
                          'Jour ${spot.x.toInt()} : ${currencyFormat.format(spot.y)}',
                          const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        );
                      }).toList();
                    },
                  ),
                  handleBuiltInTouches: true,
                ),
              ),
            ),
          ),
          const SizedBox(height: AppTheme.spacingM),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: List.generate(stores.length, (i) {
              final store = stores[i];
              final color = palette[i % palette.length];
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    store.name,
                    style: const TextStyle(fontSize: 12),
                  ),
                ],
              );
            }),
          ),
        ],
      ),
    ),
  );
}

class _DesktopDashboardWrapperState extends State<DesktopDashboardWrapper> {
  bool _isInitialized = false;

  @override
  void initState() {
    super.initState();
    // L'initialisation se fait maintenant via didChangeDependencies
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Vérifier que les providers sont disponibles
    try {
      Provider.of<DashboardLocalRepository>(context, listen: false);
      if (!_isInitialized) {
        setState(() {
          _isInitialized = true;
        });
      }
    } catch (e) {
      debugPrint('❌ DesktopDashboardWrapper: Providers pas encore prêts: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_isInitialized) {
      return const Scaffold(
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text('Initialisation du tableau de bord...'),
            ],
          ),
        ),
      );
    }

    return const DesktopDashboard();
  }
}

class DesktopDashboard extends StatefulWidget {
  const DesktopDashboard({super.key});

  @override
  State<DesktopDashboard> createState() => _DesktopDashboardState();
}

class _DesktopDashboardState extends State<DesktopDashboard> {
  int _selectedIndex = 0;
  final DebugAccessHelper _debugHelper = DebugAccessHelper.instance;

  bool _dashboardBootstrapped = false;
  String? _bootstrappedStoreId;

  final GlobalKey<NavigatorState> _contentNavigatorKey =
      GlobalKey<NavigatorState>();

  static const String _routeHome = '/desktop/home';
  static const String _routePos = '/desktop/pos';
  static const String _routeAccount = '/desktop/account';
  static const String _routeLoadStock = '/desktop/load-stock';
  static const String _routeManageStores = '/desktop/manage-stores';

  // Mapping stable entre index UI et vue (sidebar)
  static const int _idxHome = 0;
  static const int _idxInventory = 1;
  static const int _idxPos = 2;
  static const int _idxOrders = 3;
  static const int _idxInvoices = 4;
  static const int _idxDeliveries = 5;
  static const int _idxReports = 6;
  static const int _idxAccount = 7;
  static const int _idxEmployees = 8;
  static const int _idxLoadStock = 9;
  static const int _idxManageStores = 10;

  @override
  void initState() {
    super.initState();
    _debugHelper.setupKeyboardShortcuts(context, _navigateToDebug);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    // Local-first:
    // 1) UI lit depuis Hive (DashboardLocalRepository)
    // 2) On déclenche ensuite un recalcul/refresh qui écrit dans dashboard_box
    if (!mounted) return;

    final storeId = context.read<SessionService>().currentUserStoreId;
    if (storeId == null || storeId.isEmpty) {
      // Le storeId peut arriver après le 1er build: on attend sans "verrouiller".
      return;
    }

    if (_bootstrappedStoreId == storeId && _dashboardBootstrapped) return;

    _dashboardBootstrapped = false;
    _bootstrappedStoreId = storeId;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_bootstrapDashboard(storeId));
    });
  }

  Future<void> _bootstrapDashboard(String storeId) async {
    if (_dashboardBootstrapped) return;
    _dashboardBootstrapped = true;

    try {
      if (storeId.isEmpty) return;
      final productService = context.read<ProductService>();

      unawaited(() async {
        try {
          await context.read<StoreService>().syncStoresOnce();
        } catch (_) {
          // ignore
        }
      }());

      // Démarre le flux des ventes du jour (écrit automatiquement dans dashboard_box)
      context.read<HybridSaleService>().getTodaySalesTotal();

      // Sync produits en arrière-plan, puis recalcul stock + alertes depuis Hive
      unawaited(() async {
        await productService.syncProductsOnce(storeId);
        await productService.updateDashboardMetrics(storeId);
      }());
    } catch (_) {
      // ignore
    }
  }

  @override
  void dispose() {
    _debugHelper.disposeKeyboardShortcuts();
    super.dispose();
  }

  void _navigateToDebug() {
    if (!kDebugMode) return;
    Navigator.of(context).pushNamed(AppRoutes.debugHive);
  }

  Route<dynamic> _onGenerateContentRoute(RouteSettings settings) {
    final session = context.read<SessionService>();
    final canBill = session.canBill;

    switch (settings.name) {
      case _routeHome:
        return MaterialPageRoute(
          settings: settings,
          builder: (_) => _buildHomeContent(context),
        );
      case _routePos:
        return MaterialPageRoute(
          settings: settings,
          builder: (_) => canBill
              ? const PosWrapper()
              : const Center(child: Text('Accès refusé: permission requise.')),
        );
      case _routeAccount:
        return MaterialPageRoute(
          settings: settings,
          builder: (_) => const AccountScreen(),
        );
      case _routeLoadStock:
        return MaterialPageRoute(
          settings: settings,
          builder: (_) => const LoadStockScreen(),
        );
      case _routeManageStores:
        return MaterialPageRoute(
          settings: settings,
          builder: (_) => const ManageStoresScreen(),
        );
      default:
        return AppRoutes.generateRoute(settings);
    }
  }

  void _navigateContentTo(String routeName) {
    _contentNavigatorKey.currentState?.pushNamedAndRemoveUntil(
      routeName,
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Row(
        children: [
          // Sidebar
          _buildSidebar(context),

          // Main content
          Expanded(
            child: Column(
              children: [
                // Header
                _buildHeader(context),

                // Content
                Expanded(
                  child: Navigator(
                    key: _contentNavigatorKey,
                    initialRoute: _routeHome,
                    onGenerateRoute: _onGenerateContentRoute,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSidebar(BuildContext context) {
    final session = context.read<SessionService>();
    final canBill = session.hasPermission(PermissionKeys.canBill);
    final canViewReports = session.hasPermission(PermissionKeys.canViewGlobalStock);
    final canManagePeople =
        session.hasPermission(PermissionKeys.canManagePermissions);
    final canManageStores = session.canManageStores;

    final List<({IconData icon, String label, int index, String routeName})>
    menuItems = [
      (
        icon: FontAwesomeIcons.house,
        label: 'Accueil',
        index: _idxHome,
        routeName: _routeHome,
      ),
      (
        icon: FontAwesomeIcons.box,
        label: 'Inventaire',
        index: _idxInventory,
        routeName: AppRoutes.inventory,
      ), // Affiché dans l'onglet
      if (canBill)
        (
          icon: FontAwesomeIcons.cashRegister,
          label: 'POS',
          index: _idxPos,
          routeName: _routePos,
        ), // Intégré dans le dashboard
      (
        icon: FontAwesomeIcons.cartShopping,
        label: 'Commandes',
        index: _idxOrders,
        routeName: AppRoutes.orders,
      ),
      (
        icon: FontAwesomeIcons.receipt,
        label: 'Factures',
        index: _idxInvoices,
        routeName: AppRoutes.invoices,
      ),
      (
        icon: FontAwesomeIcons.truck,
        label: 'Livraisons',
        index: _idxDeliveries,
        routeName: AppRoutes.deliveries,
      ),
      if (canBill)
        (
          icon: FontAwesomeIcons.truckFast,
          label: 'Stock Embarqué',
          index: _idxLoadStock,
          routeName: _routeLoadStock,
        ),
      if (canViewReports)
        (
          icon: FontAwesomeIcons.chartLine,
          label: 'Rapports',
          index: _idxReports,
          routeName: AppRoutes.reports,
        ),
      if (canManageStores)
        (
          icon: Icons.store,
          label: 'Magasins',
          index: _idxManageStores,
          routeName: _routeManageStores,
        ),
      (
        icon: FontAwesomeIcons.user,
        label: 'Compte',
        index: _idxAccount,
        routeName: _routeAccount,
      ),
      if (canManagePeople)
        (
          icon: Icons.people,
          label: 'Employés',
          index: _idxEmployees,
          routeName: AppRoutes.employees,
        ),
    ];

    return Container(
      width: 280,
      color: AppTheme.richPurple,
      child: Column(
        children: [
          // Logo
          Container(
            padding: const EdgeInsets.all(AppTheme.spacingXL),
            child: Column(
              children: [
                Image.asset(
                  'assets/images/LOGO.png',
                  width: 48,
                  height: 48,
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stackTrace) {
                    // Fallback vers l'icône par défaut si l'image n'existe pas
                    return const Icon(
                      Icons.store,
                      size: 48,
                      color: Colors.white,
                    );
                  },
                ),
                const SizedBox(height: AppTheme.spacingM),
                Text(
                  'Mondial Seed',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),

          const Divider(color: Colors.white24),

          // Menu items
          Expanded(
            child: ListView.builder(
              itemCount: menuItems.length,
              itemBuilder: (context, index) {
                final item = menuItems[index];
                final isSelected = _selectedIndex == item.index;

                return ListTile(
                  leading: FaIcon(
                    item.icon,
                    color: isSelected ? AppTheme.goldenAccent : Colors.white70,
                    size: 20,
                  ),
                  title: Text(
                    item.label,
                    style: TextStyle(
                      color: isSelected ? Colors.white : Colors.white70,
                      fontWeight: isSelected
                          ? FontWeight.w600
                          : FontWeight.normal,
                    ),
                  ),
                  selected: isSelected,
                  selectedTileColor: AppTheme.richPurpleLight.withAlpha(51),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.only(
                      topRight: Radius.circular(AppTheme.spacingM),
                      bottomRight: Radius.circular(AppTheme.spacingM),
                    ),
                  ),
                  onTap: () {
                    setState(() {
                      _selectedIndex = item.index;
                    });
                    _navigateContentTo(item.routeName);
                  },
                );
              },
            ),
          ),

          // Footer
          Container(
            padding: const EdgeInsets.all(AppTheme.spacingL),
            child: Text(
              'v1.0.1',
              style: TextStyle(
                color: Colors.white.withAlpha(153),
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    // Déterminer le titre selon le rôle depuis SessionService (Hive)
    final sessionService = context.read<SessionService>();
    final userData = sessionService.getCurrentUser();

    String headerTitle;
    final userRole = userData?['role']?.toLowerCase() ?? '';

    switch (userRole) {
      case 'patronne':
        headerTitle = 'Espace Patronne';
        break;
      case 'comptable':
        headerTitle = 'Espace Comptable';
        break;
      case 'caissiere':
        headerTitle = 'Espace Caissière';
        break;
      case 'stock':
        headerTitle = 'Espace Stock';
        break;
      default:
        headerTitle = 'Espace Utilisateur';
    }

    return Container(
      padding: const EdgeInsets.all(AppTheme.spacingL),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
      ),
      child: Row(
        children: [
          Expanded(
            child: _debugHelper.wrapWithSecretGesture(
              context: context,
              snackBarMessage: '🐛 Debug Hive activé',
              onDebugActivated: _navigateToDebug,
              child: Text(
                headerTitle,
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppTheme.richPurple,
                ),
              ),
            ),
          ),
          // Voyant de connexion
          Consumer<ConnectivityService>(
            builder: (context, connectivityService, child) {
              final isOnline = connectivityService.isOnline;
              return Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isOnline ? AppTheme.emeraldGreen : Colors.red,
                  border: Border.all(color: Colors.white, width: 2),
                ),
              );
            },
          ),
          const SizedBox(width: AppTheme.spacingM),
          IconButton(
            icon: const Icon(Icons.notifications_outlined),
            onPressed: () {},
          ),
          const SizedBox(width: AppTheme.spacingM),
          CircleAvatar(
            backgroundColor: AppTheme.emeraldGreen,
            child: const Icon(Icons.person, color: Colors.white),
          ),
        ],
      ),
    );
  }
}

Widget _buildHomeContent(BuildContext context) {
  return SingleChildScrollView(
    padding: const EdgeInsets.all(AppTheme.spacingL),
    child: ConstrainedBox(
      constraints: BoxConstraints(
        minHeight: MediaQuery.of(context).size.height - 200,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Statistics Cards
          Consumer<SessionService>(
            builder: (context, sessionService, child) {
              final storeId = sessionService.currentUserStoreId;
              if (storeId == null) {
                return const Center(child: Text('Magasin non trouvé'));
              }

              // Local-first: les cartes lisent UNIQUEMENT dashboard_box (Hive)
              final dashboardRepo = context.read<DashboardLocalRepository>();
              final fallbackStoreId = sessionService.currentUserRawStoreId;

              // Banner si Hive est vide + Firebase renvoie 0 / mismatch storeId
              final settingsBox = Hive.box<dynamic>('settings');
              final productsBox = Hive.box<Product>('local_products');

              final syncRootRaw = settingsBox.get('sync');
              final Map<String, dynamic> syncMap = <String, dynamic>{};
              if (syncRootRaw != null) {
                final asMap = SafeCast.toMap(syncRootRaw);
                if (asMap != null) {
                  syncMap.addAll(asMap);
                }
              }

              final rawResult = syncMap['products_last_result_$storeId'];
              final Map<String, dynamic>? lastResult = rawResult is Map
                  ? rawResult.map((k, v) => MapEntry(k.toString(), v))
                  : null;

              final firebaseDocsRaw = lastResult?['firebaseDocs'];
              final int? firebaseDocs =
                  firebaseDocsRaw is int ? firebaseDocsRaw : null;

              final matchedDocsRaw = lastResult?['matchedDocs'];
              final int? matchedDocs =
                  matchedDocsRaw is int ? matchedDocsRaw : null;
              final showFirebaseEmptyBanner =
                  productsBox.isEmpty && lastResult != null && (firebaseDocs == 0 || matchedDocs == 0);
              final firebaseEmptyText = (firebaseDocs == 0)
                  ? 'Aucun produit trouvé sur Firebase pour ce magasin.'
                  : 'Produits Firebase trouvés, mais aucun ne correspond à storeId="$storeId".';

              return Column(
                children: [
                  if (showFirebaseEmptyBanner)
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: AppTheme.spacingL),
                      padding: const EdgeInsets.all(AppTheme.spacingM),
                      decoration: BoxDecoration(
                        color: Colors.orange.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.orange.withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.warning_amber_rounded, color: Colors.orange),
                          const SizedBox(width: AppTheme.spacingM),
                          Expanded(
                            child: Text(
                              '$firebaseEmptyText\nVérifie Firestore > products > champ storeId.',
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                    ),
                  Row(
                    children: [
                      Expanded(
                        child: sessionService.canViewGlobalStock
                            ? _BossStatCard<double>(
                                storeService: context.read<StoreService>(),
                                valueListenable: Hive.box<dynamic>('dashboard_box').listenable(),
                                computeByStoreId: (sid) => dashboardRepo.readStockValueWithFallback(
                                  storeId: sid,
                                  fallbackStoreId: sid == storeId
                                      ? fallbackStoreId
                                      : (fallbackStoreId != null && sid == fallbackStoreId)
                                          ? storeId
                                          : null,
                                ),
                                title: 'Valeur du stock',
                                icon: FontAwesomeIcons.dollarSign,
                                iconColor: AppTheme.emeraldGreen,
                                formatValue: (v) => '${v.toStringAsFixed(0)} CFA',
                              )
                            : StreamBuilder<double>(
                                stream: dashboardRepo.watchStockValueWithFallback(
                                  storeId: storeId,
                                  fallbackStoreId: fallbackStoreId,
                                ),
                                builder: (context, snapshot) {
                                  final value = snapshot.data ?? 0.0;
                                  return _buildStockValueCard(value);
                                },
                              ),
                      ),
                      const SizedBox(width: AppTheme.spacingL),
                      Expanded(
                        child: sessionService.canViewGlobalStock
                            ? _BossStatCard<double>(
                                storeService: context.read<StoreService>(),
                                valueListenable: Hive.box<dynamic>('dashboard_box').listenable(),
                                computeByStoreId: (sid) => dashboardRepo.readTodaySalesWithFallback(
                                  storeId: sid,
                                  fallbackStoreId: sid == storeId
                                      ? fallbackStoreId
                                      : (fallbackStoreId != null && sid == fallbackStoreId)
                                          ? storeId
                                          : null,
                                ),
                                title: 'Ventes du jour',
                                icon: FontAwesomeIcons.chartLine,
                                iconColor: AppTheme.goldenAccent,
                                formatValue: (v) => '${v.toStringAsFixed(0)} CFA',
                              )
                            : StreamBuilder<double>(
                                stream: dashboardRepo.watchTodaySalesWithFallback(
                                  storeId: storeId,
                                  fallbackStoreId: fallbackStoreId,
                                ),
                                builder: (context, snapshot) {
                                  final value = snapshot.data ?? 0.0;
                                  return _buildTodaySalesCard(value);
                                },
                              ),
                      ),
                      const SizedBox(width: AppTheme.spacingL),
                      Expanded(
                        child: sessionService.canViewGlobalStock
                            ? _BossStatCard<int>(
                                storeService: context.read<StoreService>(),
                                valueListenable: Hive.box<dynamic>('dashboard_box').listenable(),
                                computeByStoreId: (sid) => dashboardRepo.readCriticalProductsCountWithFallback(
                                  storeId: sid,
                                  fallbackStoreId: sid == storeId
                                      ? fallbackStoreId
                                      : (fallbackStoreId != null && sid == fallbackStoreId)
                                          ? storeId
                                          : null,
                                ),
                                title: 'Alertes stock',
                                icon: FontAwesomeIcons.triangleExclamation,
                                iconColor: Colors.orange,
                                formatValue: (v) => '$v produit(s)',
                              )
                            : StreamBuilder<int>(
                                stream: dashboardRepo.watchCriticalProductsCountWithFallback(
                                  storeId: storeId,
                                  fallbackStoreId: fallbackStoreId,
                                ),
                                builder: (context, snapshot) {
                                  final value = snapshot.data ?? 0;
                                  return _buildCriticalProductsCard(value);
                                },
                              ),
                      ),
                    ],
                  ),

                  const SizedBox(height: AppTheme.spacingXL),

                  // Le graphique mensuel reste calculé depuis Hive sources (pas Firebase)
                  ValueListenableBuilder(
                    valueListenable: Hive.box<PendingSale>('pending_sales').listenable(),
                    builder: (context, Box<PendingSale> salesBox, _) {
                      return ValueListenableBuilder(
                        valueListenable: Hive.box<InvoiceHiveModel>('invoices').listenable(),
                        builder: (context, Box<InvoiceHiveModel> invoicesBox, _) {
                          return ValueListenableBuilder(
                            valueListenable: Hive.box<OrderHiveModel>('orders_pending').listenable(),
                            builder: (context, Box<OrderHiveModel> ordersBox, _) {
                              if (!sessionService.canViewGlobalStock) {
                                final monthlyData = _calculateMonthlySalesData(
                                  salesBox,
                                  invoicesBox,
                                  ordersBox,
                                  storeId,
                                );
                                return _buildMonthlySalesChart(monthlyData);
                              }

                              return StreamBuilder<List<Store>>(
                                stream: context
                                    .read<StoreService>()
                                    .watchStores(activeOnly: true),
                                builder: (context, storesSnap) {
                                  final stores = storesSnap.data ?? const <Store>[];
                                  final seriesByStoreId = <String, Map<int, double>>{};

                                  for (final s in stores) {
                                    seriesByStoreId[s.id] = _calculateMonthlySalesData(
                                      salesBox,
                                      invoicesBox,
                                      ordersBox,
                                      s.id,
                                    );
                                  }

                                  return _buildMonthlySalesChartMulti(
                                    seriesByStoreId: seriesByStoreId,
                                    stores: stores,
                                  );
                                },
                              );
                            },
                          );
                        },
                      );
                    },
                  ),
                ],
              );
            },
          ),

          const SizedBox(height: AppTheme.spacingXL),

          // DERNIÈRES ACTIVITÉS (VENTES + FACTURES)
          Consumer<SessionService>(
            builder: (context, sessionService, child) {
              final currentStoreId = sessionService.currentUserStoreId;
              if (currentStoreId == null) {
                return const Text('Magasin non trouvé');
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // BANNER D'ALERTE POUR STOCKS NÉGATIFS
                  _buildStockAlertBanner(currentStoreId),

                  // BOUTON DE SYNCHRONISATION
                  _buildSyncButton(context),

                  const SizedBox(height: AppTheme.spacingXL),

                  Text(
                    'Dernières activités',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: AppTheme.spacingL),
                  _buildRecentActivitiesList(currentStoreId),
                ],
              );
            },
          ),
        ],
      ),
    ),
  );
}

/// BANNER D'ALERTE POUR STOCKS NÉGATIFS
Widget _buildStockAlertBanner(String storeId) {
  return ValueListenableBuilder(
    valueListenable: Hive.box<Product>('local_products').listenable(),
    builder: (context, Box<Product> productsBox, _) {
      final negativeStockProducts = productsBox.values
          .where(
            (product) => product.storeId == storeId && product.quantity < 0,
          )
          .toList();

      if (negativeStockProducts.isEmpty) {
        return const SizedBox.shrink();
      }

      final negativeProductsText = negativeStockProducts
          .take(3) // Afficher max 3 produits pour éviter l'overflow
          .map((p) => '${p.name} (${p.quantity})')
          .join(', ');

      return Container(
        margin: const EdgeInsets.only(bottom: AppTheme.spacingL),
        padding: const EdgeInsets.all(AppTheme.spacingM),
        decoration: BoxDecoration(
          color: Colors.red.withValues(alpha: 0.1),
          border: Border.all(color: Colors.red.withValues(alpha: 0.3)),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.warning, color: Colors.red),
            const SizedBox(width: AppTheme.spacingM),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '🚨 ERREUR DE STOCK CRITIQUE',
                    style: const TextStyle(
                      color: Colors.red,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${negativeStockProducts.length} produit(s) avec stock négatif: $negativeProductsText${negativeStockProducts.length > 3 ? '...' : ''}',
                    style: const TextStyle(
                      color: Colors.red,
                      fontWeight: FontWeight.w500,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Action requise: Vérifiez l\'inventaire et corrigez les écarts.',
                    style: TextStyle(
                      color: Colors.red.withValues(alpha: 0.8),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}

/// BOUTON DE VÉRIFICATION DE COHÉRENCE AVEC LE CLOUD
Widget _buildSyncButton(BuildContext context) {
  return Container(
    margin: const EdgeInsets.only(bottom: AppTheme.spacingL),
    child: OutlinedButton.icon(
      onPressed: () => _syncDashboardStatsToFirebase(context),
      icon: const Icon(Icons.cloud_sync, color: Colors.blue),
      label: const Text('Vérifier la cohérence Cloud'),
      style: OutlinedButton.styleFrom(
        side: const BorderSide(color: Colors.blue),
        foregroundColor: Colors.blue,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      ),
    ),
  );
}

/// LISTE DES DERNIÈRES ACTIVITÉS (FACTURES)
Widget _buildRecentActivitiesList(String storeId) {
  return ValueListenableBuilder(
    valueListenable: Hive.box<InvoiceHiveModel>('invoices').listenable(),
    builder: (context, Box<InvoiceHiveModel> invoicesBox, _) {
      // Récupérer les 5 dernières factures pour ce storeId
      final recentInvoices =
          invoicesBox.values
              .where((invoice) => invoice.storeId == storeId)
              .toList()
            ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

      // Prendre seulement les 5 dernières
      final lastFiveInvoices = recentInvoices.take(5).toList();

      if (lastFiveInvoices.isEmpty) {
        return CustomCard(
          child: SizedBox(
            height: 200,
            child: const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.receipt_long, size: 48, color: Colors.grey),
                  SizedBox(height: 16),
                  Text(
                    'Aucune activité récente',
                    style: TextStyle(color: Colors.grey),
                  ),
                ],
              ),
            ),
          ),
        );
      }

      return CustomCard(
        child: Column(
          children: lastFiveInvoices.map((invoice) {
            final currencyFormat = NumberFormat.currency(
              locale: 'fr_FR',
              symbol: 'CFA',
              decimalDigits: 0,
            );

            // Icône selon le statut de synchronisation
            final syncIcon = invoice.synced ? '☁️' : '📥';

            return ListTile(
              leading: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: invoice.status == 'paid'
                      ? AppTheme.emeraldGreen.withValues(alpha: 0.1)
                      : Colors.orange.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Center(
                  child: Text(syncIcon, style: const TextStyle(fontSize: 16)),
                ),
              ),
              title: Text(
                'Facture #${invoice.invoiceId.substring(0, 8)}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    DateFormat(
                      'dd/MM/yyyy HH:mm',
                      'fr',
                    ).format(invoice.createdAt),
                    style: TextStyle(color: Colors.grey[600], fontSize: 12),
                  ),
                  Text(
                    'Statut: ${invoice.status == 'paid' ? 'Payée' : 'En attente'}',
                    style: TextStyle(
                      color: invoice.status == 'paid'
                          ? AppTheme.emeraldGreen
                          : Colors.orange,
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
              trailing: Text(
                currencyFormat.format(invoice.totalAmount),
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: invoice.status == 'paid'
                      ? AppTheme.emeraldGreen
                      : Colors.orange,
                ),
              ),
            );
          }).toList(),
        ),
      );
    },
  );
}

/// CALCULS DIRECTS DEPUIS HIVE - SANS REPOSITORY INTERMÉDIAIRE

/// CALCULE LES VENTES PAR JOUR DU MOIS EN COURS
/// Inclut les commandes (orders_pending), ventes (pending_sales) et factures (invoices)
/// Retourne une Map jour-montant pour le graphique linéaire
Map<int, double> _calculateMonthlySalesData(
  Box<PendingSale> salesBox,
  Box<InvoiceHiveModel> invoicesBox,
  Box<OrderHiveModel> ordersBox,
  String storeId,
) {
  if (_verboseLogs) {
    debugPrint(
      '🔄 [DASHBOARD] Début calcul données mensuelles pour storeId: $storeId',
    );
  }

  final now = DateTime.now();
  final currentMonth = DateTime(now.year, now.month);
  final nextMonth = DateTime(now.year, now.month + 1);

  if (_verboseLogs) {
    debugPrint(
      '📅 [DASHBOARD] Période: ${currentMonth.toIso8601String()} à ${nextMonth.toIso8601String()}',
    );
  }

  // Compter le nombre total de données disponibles
  final totalOrders = ordersBox.values
      .where((o) => o.storeId == storeId)
      .length;
  final totalSales = salesBox.values.where((s) => s.storeId == storeId).length;
  final totalInvoices = invoicesBox.values
      .where((i) => i.storeId == storeId)
      .length;

  if (_verboseLogs) {
    debugPrint(
      '📊 [DASHBOARD] Données disponibles: $totalOrders commandes, $totalSales ventes, $totalInvoices factures',
    );
  }

  // Initialiser tous les jours du mois à 0
  final Map<int, double> dailySales = {};
  final daysInMonth = DateTime(now.year, now.month + 1, 0).day;

  for (int day = 1; day <= daysInMonth; day++) {
    dailySales[day] = 0.0;
  }

  // Ajouter les ventes depuis PENDING_SALES (ventes en attente du mois)
  for (final sale in salesBox.values) {
    if (sale.storeId == storeId &&
        sale.createdAt.isAfter(currentMonth) &&
        sale.createdAt.isBefore(nextMonth)) {
      final day = sale.createdAt.day;
      dailySales[day] = (dailySales[day] ?? 0.0) + sale.totalAmount;
    }
  }

  // Ajouter les ventes depuis INVOICES (ventes confirmées du mois)
  for (final invoice in invoicesBox.values) {
    if (invoice.storeId == storeId &&
        invoice.status == 'paid' &&
        invoice.createdAt.isAfter(currentMonth) &&
        invoice.createdAt.isBefore(nextMonth)) {
      final day = invoice.createdAt.day;
      dailySales[day] = (dailySales[day] ?? 0.0) + invoice.totalAmount;
    }
  }

  // 3. AJOUTER LES COMMANDES DEPUIS ORDERS_PENDING (113 commandes à traiter)
  int ordersProcessed = 0;
  int ordersRejected = 0;

  if (_verboseLogs) {
    debugPrint(
      '🔍 [DASHBOARD] Traitement de ${ordersBox.values.length} commandes totales dans la box',
    );
  }

  for (final order in ordersBox.values) {
    // Vérifier si la commande appartient au bon magasin
    if (order.storeId != storeId) {
      ordersRejected++;
      if (_verboseLogs && ordersRejected <= 5) {
        debugPrint(
          '🚫 Commande rejetée: ID ${order.orderId} - StoreId ${order.storeId} != $storeId - Raison: MAUVAIS_MAGASIN',
        );
      }
      continue;
    }

    // Normalisation des dates pour éviter les problèmes de fuseau horaire
    final orderDate = DateTime.utc(
      order.createdAt.year,
      order.createdAt.month,
      order.createdAt.day,
    );
    final monthStart = DateTime.utc(currentMonth.year, currentMonth.month, 1);
    final monthEnd = DateTime.utc(nextMonth.year, nextMonth.month, 1);

    // Vérifier si la commande est dans le mois en cours (inclusif)
    if (orderDate.isAtSameMomentAs(monthStart) ||
        orderDate.isAfter(monthStart) && orderDate.isBefore(monthEnd)) {
      final day = order.createdAt.day;
      dailySales[day] = (dailySales[day] ?? 0.0) + order.totalAmount;
      ordersProcessed++;

      // Log pour vérifier le traitement des commandes (5 premières seulement)
      if (_verboseLogs && ordersProcessed <= 5) {
        debugPrint(
          '✅ Graphique: Commande ${order.orderId} ajoutée ${order.totalAmount} CFA au jour $day (Date: ${order.createdAt})',
        );
      }
    } else {
      ordersRejected++;
      if (_verboseLogs && ordersRejected <= 5) {
        debugPrint(
          '🚫 Commande rejetée: ID ${order.orderId} - Date: ${order.createdAt} - Raison: HORS_MOIS (orderDate: $orderDate, monthStart: $monthStart, monthEnd: $monthEnd)',
        );
      }
    }
  }

  final monthlyTotalSales = dailySales.values.fold(0.0, (a, b) => a + b);
  if (_verboseLogs) {
    debugPrint(
      '📊 [DASHBOARD] Données mensuelles calculées - ${dailySales.length} jours',
    );
    debugPrint(
      '📊 [DASHBOARD] ${salesBox.values.where((s) => s.storeId == storeId).length} ventes en attente',
    );
    debugPrint(
      '📊 [DASHBOARD] ${invoicesBox.values.where((i) => i.storeId == storeId && i.status == 'paid').length} factures payées',
    );
    debugPrint(
      '📊 [DASHBOARD] $ordersProcessed commandes traitées, $ordersRejected rejetées sur $totalOrders total pour $storeId',
    );
    debugPrint(
      '📊 [DASHBOARD] Total mensuel: ${monthlyTotalSales.toStringAsFixed(0)} CFA',
    );
  }

  // Log détaillé des rejets pour diagnostiquer le problème
  if (_verboseLogs && ordersRejected > 0) {
    debugPrint('🚨 [DASHBOARD] ALERTE: $ordersRejected commandes rejetées!');
    debugPrint(
      '💡 [DASHBOARD] Raisons possibles: mauvais storeId, dates hors période, données corrompues',
    );
  }

  if (_verboseLogs && ordersProcessed < 50) {
    debugPrint(
      '⚠️ [DASHBOARD] AVERTISSEMENT: Seulement $ordersProcessed commandes traitées (attendu: ~113)',
    );
  }

  return dailySales;
}

double _calculateStockValue(Box<Product> productsBox, String storeId) {
  double totalValue = 0.0;
  for (final product in productsBox.values) {
    if (product.storeId == storeId && product.quantity > 0) {
      // UNIQUEMENT les quantités positives pour éviter les valeurs négatives
      totalValue += product.quantity * product.price;
    }
  }
  return totalValue;
}

int _calculateCriticalProducts(Box<Product> productsBox, String storeId) {
  int criticalCount = 0;
  final now = DateTime.now();
  final limit = now.add(const Duration(days: 30));
  for (final product in productsBox.values) {
    if (product.storeId != storeId) continue;
    final isLowStock = product.quantity < 20;
    final exp = product.expirationDate;
    final isExpiringSoon = exp != null && exp.isBefore(limit);
    if (isLowStock || isExpiringSoon) {
      criticalCount++;
    }
  }
  return criticalCount;
}

/// CALCULE LES VENTES DU JOUR : FACTURES + COMMANDES
/// Inclut les ventes locales (pending_sales) et synchronisées (invoices + orders)
double _calculateTodaySales(
  Box<PendingSale> salesBox,
  Box<InvoiceHiveModel> invoicesBox,
  Box<OrderHiveModel> ordersBox,
  String storeId,
) {
  double totalSales = 0.0;
  final today = DateTime.now();
  final todayString = DateFormat('yyyy-MM-dd').format(today);

  // VENTES EN ATTENTE (PENDING_SALES) DU JOUR
  for (final sale in salesBox.values) {
    if (sale.storeId == storeId) {
      final saleDateString = DateFormat('yyyy-MM-dd').format(sale.createdAt);
      if (saleDateString == todayString) {
        totalSales += sale.totalAmount;
      }
    }
  }

  // FACTURES PAYÉES DU JOUR
  for (final invoice in invoicesBox.values) {
    if (invoice.storeId == storeId && invoice.status == 'paid') {
      final invoiceDateString = DateFormat(
        'yyyy-MM-dd',
      ).format(invoice.createdAt);
      if (invoiceDateString == todayString) {
        totalSales += invoice.totalAmount;
      }
    }
  }

  // COMMANDES DU JOUR (toutes, synchronisées ou non)
  for (final order in ordersBox.values) {
    if (order.storeId == storeId) {
      final orderDateString = DateFormat('yyyy-MM-dd').format(order.createdAt);
      if (orderDateString == todayString) {
        totalSales += order.totalAmount;
        if (!order.synced) {
          if (_verboseLogs) {
            debugPrint(
              '📋 Dashboard: Commande non sync ${order.orderId} incluse: ${order.totalAmount} CFA',
            );
          }
        }
      }
    }
  }

  if (_verboseLogs) {
    debugPrint('📊 Dashboard: Ventes du jour calculées: $totalSales CFA');
    debugPrint(
      '  - ${salesBox.values.where((s) => s.storeId == storeId && DateFormat('yyyy-MM-dd').format(s.createdAt) == todayString).length} ventes en attente',
    );
    debugPrint(
      '  - ${invoicesBox.values.where((i) => i.storeId == storeId && i.status == 'paid' && DateFormat('yyyy-MM-dd').format(i.createdAt) == todayString).length} factures payées',
    );
    debugPrint(
      '  - ${ordersBox.values.where((o) => o.storeId == storeId && DateFormat('yyyy-MM-dd').format(o.createdAt) == todayString).length} commandes',
    );
  }

  return totalSales;
}

/// SYNCHRONISATION VERS FIREBASE POUR VÉRIFICATION
Future<void> _syncDashboardStatsToFirebase(BuildContext context) async {
  try {
    final sessionService = Provider.of<SessionService>(context, listen: false);
    final storeId = sessionService.currentUserStoreId;
    final rawStoreId = sessionService.currentUserRawStoreId;

    if (storeId == null) return;

    // IMPORTANT: Ne pas utiliser BuildContext après un await.
    final productService = Provider.of<ProductService>(context, listen: false);
    final hybridSaleService =
        Provider.of<HybridSaleService>(context, listen: false);
    final dashboardRepo = Provider.of<DashboardLocalRepository>(
      context,
      listen: false,
    );

    // Déclencher un recalcul via les services (offline-first, écrit dans Hive)
    try {
      await productService.updateDashboardMetrics(storeId);
    } catch (_) {
      // ignore
    }
    try {
      await hybridSaleService.refreshTodaySalesOnce();
    } catch (_) {
      // ignore
    }

    final productsBox = Hive.box<Product>('local_products');
    final salesBox = Hive.box<PendingSale>('pending_sales');
    final invoicesBox = Hive.box<InvoiceHiveModel>('invoices');
    final ordersBox = Hive.box<OrderHiveModel>('orders_pending');

    // Calculer les statistiques actuelles
    final stockValue = _calculateStockValue(productsBox, storeId);
    final todaySales = _calculateTodaySales(
      salesBox,
      invoicesBox,
      ordersBox,
      storeId,
    );
    final criticalProducts = _calculateCriticalProducts(productsBox, storeId);

    // IMPORTANT: l'UI lit uniquement Hive. On met donc à jour dashboard_box ici.
    await dashboardRepo.saveStockValue(storeId, stockValue);
    await dashboardRepo.saveTodaySales(storeId, todaySales);
    await dashboardRepo.saveCriticalProductsCount(storeId, criticalProducts);
    await dashboardRepo.saveLastSyncTime(storeId);

    final raw = (rawStoreId ?? '').trim();
    if (raw.isNotEmpty && raw != storeId) {
      await dashboardRepo.saveStockValue(raw, stockValue);
      await dashboardRepo.saveTodaySales(raw, todaySales);
      await dashboardRepo.saveCriticalProductsCount(raw, criticalProducts);
      await dashboardRepo.saveLastSyncTime(raw);
    }

    // Envoyer vers Firestore pour vérification
    await FirebaseFirestore.instance
        .collection('dashboard_stats')
        .doc(storeId)
        .set({
          'stockValue': stockValue,
          'todaySales': todaySales,
          'criticalProducts': criticalProducts,
          'lastSync': FieldValue.serverTimestamp(),
          'totalProducts': productsBox.values
              .where((p) => p.storeId == storeId)
              .length,
          'totalInvoices': invoicesBox.values
              .where((i) => i.storeId == storeId)
              .length,
        }, SetOptions(merge: true));

    if (raw.isNotEmpty && raw != storeId) {
      await FirebaseFirestore.instance
          .collection('dashboard_stats')
          .doc(raw)
          .set({
            'stockValue': stockValue,
            'todaySales': todaySales,
            'criticalProducts': criticalProducts,
            'lastSync': FieldValue.serverTimestamp(),
            'totalProducts': productsBox.values
                .where((p) => p.storeId == storeId)
                .length,
            'totalInvoices': invoicesBox.values
                .where((i) => i.storeId == storeId)
                .length,
          }, SetOptions(merge: true));
    }

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Stats du dashboard mises à jour.')),
      );
    }

    if (_verboseLogs) {
      debugPrint(
        '✅ Dashboard: Stats synchronisées vers Firebase - Stock: ${stockValue.toStringAsFixed(0)} CFA, Ventes: ${todaySales.toStringAsFixed(0)} CFA, Alertes: $criticalProducts',
      );
    }
  } catch (e) {
    debugPrint('❌ Dashboard: Erreur synchronisation Firebase: $e');
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur cohérence Cloud: $e')),
      );
    }
  }
}

Widget _buildStockValueCard(double stockValue) {
  final formattedValue = '${stockValue.toStringAsFixed(0)} CFA';

  return StatCard(
    title: 'Valeur du stock',
    value: formattedValue,
    icon: FontAwesomeIcons.dollarSign,
    iconColor: AppTheme.emeraldGreen,
  );
}

Widget _buildTodaySalesCard(double todaySales) {
  final formattedValue = '${todaySales.toStringAsFixed(0)} CFA';

  return StatCard(
    title: 'Ventes du jour',
    value: formattedValue,
    icon: FontAwesomeIcons.chartLine,
    iconColor: AppTheme.goldenAccent,
  );
}

Widget _buildCriticalProductsCard(int criticalCount) {
  return StatCard(
    title: 'Alertes stock',
    value: criticalCount.toString(),
    icon: Icons.warning,
    iconColor: Colors.red,
    backgroundColor: Colors.white,
  );
}

class _BossStatCard<T extends num> extends StatelessWidget {
  final StoreService storeService;
  final ValueListenable<Box<dynamic>> valueListenable;
  final T Function(String storeId) computeByStoreId;
  final String title;
  final IconData icon;
  final Color iconColor;
  final String Function(T value) formatValue;

  const _BossStatCard({
    required this.storeService,
    required this.valueListenable,
    required this.computeByStoreId,
    required this.title,
    required this.icon,
    required this.iconColor,
    required this.formatValue,
  });

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Store>>(
      stream: storeService.watchStores(activeOnly: true),
      builder: (context, storesSnap) {
        final stores = storesSnap.data ?? const <Store>[];

        if (stores.isEmpty) {
          return StatCard(
            title: title,
            value: formatValue((T == int) ? 0 as T : 0.0 as T),
            icon: icon,
            iconColor: iconColor,
          );
        }

        return ValueListenableBuilder<Box<dynamic>>(
          valueListenable: valueListenable,
          builder: (context, __, ___) {
            final byStoreId = <String, T>{};
            T total = (T == int) ? 0 as T : 0.0 as T;

            for (final s in stores) {
              final v = computeByStoreId(s.id);
              byStoreId[s.id] = v;
              if (T == int) {
                total = ((total as int) + (v as int)) as T;
              } else {
                total = ((total as double) + (v as double)) as T;
              }
            }

            return InkWell(
              onTap: () {
                _showBossBreakdownDialog<T>(
                  context: context,
                  title: title,
                  stores: stores,
                  byStoreId: byStoreId,
                  total: total,
                  formatValue: formatValue,
                );
              },
              borderRadius: BorderRadius.circular(16),
              child: StatCard(
                title: title,
                value: formatValue(total),
                icon: icon,
                iconColor: iconColor,
              ),
            );
          },
        );
      },
    );
  }
}

void _showBossBreakdownDialog<T extends num>({
  required BuildContext context,
  required String title,
  required List<Store> stores,
  required Map<String, T> byStoreId,
  required T total,
  required String Function(T value) formatValue,
}) {
  showDialog<void>(
    context: context,
    builder: (context) {
      return AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ...stores.map((s) {
                final v = byStoreId[s.id] ?? ((T == int) ? 0 as T : 0.0 as T);
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          s.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        formatValue(v),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                );
              }),
              const SizedBox(height: 12),
              const Divider(height: 1),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Total',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  Text(
                    formatValue(total),
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Fermer'),
          ),
        ],
      );
    },
  );
}

/// GRAPHIQUE LINÉAIRE DES VENTES MENSUELLES
Widget _buildMonthlySalesChart(Map<int, double> monthlyData) {
  final now = DateTime.now();
  final daysInMonth = DateTime(now.year, now.month + 1, 0).day;

  // Préparer les données pour le graphique
  final spots = <FlSpot>[];
  final maxValue = monthlyData.values.isEmpty
      ? 0.0
      : monthlyData.values.reduce((a, b) => a > b ? a : b);

  for (int day = 1; day <= daysInMonth; day++) {
    final value = monthlyData[day] ?? 0.0;
    spots.add(FlSpot(day.toDouble(), value));
  }

  return CustomCard(
    child: Container(
      height: 300,
      padding: const EdgeInsets.all(AppTheme.spacingM),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Ventes du mois de ${DateFormat('MMMM yyyy', 'fr').format(now)}',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: AppTheme.spacingM),
          Expanded(
            child: LineChart(
              LineChartData(
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: true,
                  horizontalInterval: maxValue > 0 ? maxValue / 5 : 10000,
                  verticalInterval: 5,
                  getDrawingHorizontalLine: (value) {
                    return FlLine(
                      color: Colors.grey.withValues(alpha: 0.2),
                      strokeWidth: 1,
                    );
                  },
                  getDrawingVerticalLine: (value) {
                    return FlLine(
                      color: Colors.grey.withValues(alpha: 0.2),
                      strokeWidth: 1,
                    );
                  },
                ),
                titlesData: FlTitlesData(
                  show: true,
                  rightTitles: AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  topTitles: AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 30,
                      interval: 5,
                      getTitlesWidget: (value, meta) {
                        if (value.toInt() % 5 == 0 ||
                            value.toInt() == daysInMonth) {
                          return Text(
                            value.toInt().toString(),
                            style: const TextStyle(fontSize: 12),
                          );
                        }
                        return const SizedBox.shrink();
                      },
                    ),
                  ),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      interval: maxValue > 0 ? maxValue / 5 : 10000,
                      getTitlesWidget: (value, meta) {
                        if (value == 0) return const Text('0');

                        // Formatage intelligent pour gros montants
                        String formatted;
                        if (value >= 1000000) {
                          // Millions: 1.5M
                          formatted =
                              '${(value / 1000000).toStringAsFixed(1)}M';
                        } else if (value >= 1000) {
                          // Milliers: 500k
                          formatted = '${(value / 1000).toStringAsFixed(0)}k';
                        } else {
                          // Montants normaux
                          formatted = value.toStringAsFixed(0);
                        }

                        return Text(
                          formatted,
                          style: const TextStyle(fontSize: 12),
                        );
                      },
                      reservedSize: 50, // Plus d'espace pour les labels
                    ),
                  ),
                ),
                borderData: FlBorderData(
                  show: true,
                  border: Border.all(color: Colors.grey.withValues(alpha: 0.3)),
                ),
                minX: 1,
                maxX: daysInMonth.toDouble(),
                minY: 0,
                maxY: maxValue > 0 ? maxValue * 1.1 : 100000,
                lineBarsData: [
                  LineChartBarData(
                    spots: spots,
                    isCurved: true,
                    color: AppTheme.emeraldGreen,
                    barWidth: 3,
                    isStrokeCapRound: true,
                    dotData: FlDotData(
                      show: true,
                      getDotPainter: (spot, percent, barData, index) {
                        return FlDotCirclePainter(
                          radius: 4,
                          color: AppTheme.emeraldGreen,
                          strokeWidth: 2,
                          strokeColor: Colors.white,
                        );
                      },
                    ),
                    belowBarData: BarAreaData(
                      show: true,
                      color: AppTheme.emeraldGreen.withValues(alpha: 0.1),
                      gradient: LinearGradient(
                        colors: [
                          AppTheme.emeraldGreen.withValues(alpha: 0.3),
                          AppTheme.emeraldGreen.withValues(alpha: 0.05),
                        ],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                    ),
                  ),
                ],
                lineTouchData: LineTouchData(
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipItems: (touchedSpots) {
                      return touchedSpots.map((spot) {
                        final currencyFormat = NumberFormat.currency(
                          locale: 'fr_FR',
                          symbol: 'CFA',
                          decimalDigits: 0,
                        );
                        return LineTooltipItem(
                          'Jour ${spot.x.toInt()} : ${currencyFormat.format(spot.y)}',
                          const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        );
                      }).toList();
                    },
                  ),
                  handleBuiltInTouches: true,
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
