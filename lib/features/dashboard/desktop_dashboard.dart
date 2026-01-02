import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/stat_card.dart';
import '../../core/widgets/custom_card.dart';
import '../../features/inventory/inventory_screen.dart';
import '../../features/orders/orders_screen.dart';
import '../../features/invoices/screens/invoices_screen.dart';
import '../../features/sales/pos_wrapper.dart';
import '../../features/auth/account_screen.dart';
import '../../features/deliveries/deliveries_screen.dart';
import '../../features/reports/reports_screen.dart';
import '../../core/services/session_service.dart';
import '../../core/services/connectivity_service.dart';
import '../../features/dashboard/repositories/dashboard_local_repository.dart';
import '../../core/routes/app_routes.dart';
import '../../features/debug/services/debug_access_helper.dart';

/// Wrapper pour DesktopDashboard qui attend l'initialisation du repository
class DesktopDashboardWrapper extends StatefulWidget {
  const DesktopDashboardWrapper({super.key});

  @override
  State<DesktopDashboardWrapper> createState() => _DesktopDashboardWrapperState();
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

  @override
  void initState() {
    super.initState();
    _debugHelper.setupKeyboardShortcuts(context, _navigateToDebug);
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

  List<Widget> _getViews(BuildContext context) {
    return [
      _buildHomeContent(context),
      const InventoryScreen(),
      const PosWrapper(),
      const OrdersScreen(),
      const InvoicesScreen(),
      const DeliveriesScreen(),
      const ReportsScreen(),
      const AccountScreen(),
    ];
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
                  child: IndexedStack(
                    index: _selectedIndex,
                    children: _getViews(context),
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
    final List<({IconData icon, String label, int index, bool isRoute})> menuItems = [
      (icon: FontAwesomeIcons.house, label: 'Accueil', index: 0, isRoute: false),
      (icon: FontAwesomeIcons.box, label: 'Inventaire', index: 1, isRoute: false), // Affiché dans l'onglet
      (icon: FontAwesomeIcons.cashRegister, label: 'POS', index: 2, isRoute: false), // Intégré dans le dashboard
      (icon: FontAwesomeIcons.cartShopping, label: 'Commandes', index: 3, isRoute: false),
      (icon: FontAwesomeIcons.receipt, label: 'Factures', index: 4, isRoute: false),
      (icon: FontAwesomeIcons.truck, label: 'Livraisons', index: 5, isRoute: false),
      (icon: FontAwesomeIcons.chartLine, label: 'Rapports', index: 6, isRoute: false),
      (icon: FontAwesomeIcons.user, label: 'Compte', index: 7, isRoute: false),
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
                      fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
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
                    // Naviguer vers les écrans séparés
                    if (item.isRoute) {
                      switch (item.index) {
                        case 1:
                          Navigator.of(context).pushNamed(AppRoutes.inventory);
                          break;
                        // case 5 (Livraisons) et case 6 (Rapports) : maintenant gérés comme des onglets normaux
                      }
                    } else if (item.index != 0 && !item.isRoute) {
                       ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Navigation vers ${item.label} (Fonctionnalité à venir)')),
                        );
                    }
                  },
                );
              },
            ),
          ),

          // Footer
          Container(
            padding: const EdgeInsets.all(AppTheme.spacingL),
            child: Text(
              'v1.0.0',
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
        border: Border(
          bottom: BorderSide(color: Colors.grey.shade200),
        ),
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
                  border: Border.all(
                    color: Colors.white,
                    width: 2,
                  ),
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
            child: const Icon(
              Icons.person,
              color: Colors.white,
            ),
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
          minHeight: MediaQuery.of(context).size.height - 200, // Éviter l'overflow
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

                    // Statistics Cards - LECTURE UNIQUEMENT DEPUIS HIVE
                    // DashboardLocalRepository est la SEULE source de vérité
                    return Row(
            children: [
                        Expanded(
                          child: _buildStockValueCard(context, storeId), // Depuis Hive uniquement
              ),
              const SizedBox(width: AppTheme.spacingL),
                        Expanded(
                          child: _buildTodaySalesCard(context, storeId), // Depuis Hive uniquement
              ),
              const SizedBox(width: AppTheme.spacingL),
                        Expanded(
                          child: _buildCriticalProductsCard(context, storeId), // Depuis Hive uniquement
              ),
            ],
                    );
                  },
          ),

          const SizedBox(height: AppTheme.spacingXL),

          // Charts placeholder
          Row(
            children: [
              Expanded(
                child: CustomCard(
                  child: Container(
                    height: 300,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade100,
                      borderRadius: AppTheme.largeRadius,
                    ),
                    child: const Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.bar_chart,
                            size: 48,
                            color: Colors.grey,
                          ),
                          SizedBox(height: AppTheme.spacingM),
                          Text(
                            'Graphiques à venir',
                            style: TextStyle(color: Colors.grey),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: AppTheme.spacingXL),

          // Recent Orders
          Text(
            'Dernières commandes',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: AppTheme.spacingL),

          _buildRecentOrdersList(),
        ],
        ),
      ),
    );
  }

  Widget _buildRecentOrdersList() {
    final recentOrders = [
      {
        'number': 'CMD-2024-001',
        'customer': 'Jean Dupont',
        'amount': '125 000 CFA',
        'status': 'Confirmée',
        'date': '2024-12-20',
      },
      {
        'number': 'CMD-2024-002',
        'customer': 'Marie Konan',
        'amount': '89 000 CFA',
        'status': 'En cours',
        'date': '2024-12-19',
      },
      {
        'number': 'CMD-2024-003',
        'customer': 'Paul Kouassi',
        'amount': '245 000 CFA',
        'status': 'Livrée',
        'date': '2024-12-18',
      },
    ];

    return CustomCard(
      child: ListView.separated(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: recentOrders.length,
        separatorBuilder: (context, index) => const Divider(),
        itemBuilder: (context, index) {
          final order = recentOrders[index];
          return ListTile(
            leading: CircleAvatar(
              backgroundColor: AppTheme.emeraldGreen.withAlpha(25),
              child: Text(
                order['number']!.split('-').last,
                style: TextStyle(
                  color: AppTheme.emeraldGreen,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            title: Text(order['customer']!),
            subtitle: Text('${order['number']} • ${order['date']}'),
            trailing: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  order['amount']!,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: AppTheme.emeraldGreen,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: _getStatusColor(order['status']!).withAlpha(25),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    order['status']!,
                    style: TextStyle(
                      color: _getStatusColor(order['status']!),
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'Confirmée':
        return Colors.blue;
      case 'En cours':
        return Colors.orange;
      case 'Livrée':
        return Colors.green;
      default:
        return Colors.grey;
    }
  }

  Widget _buildStockValueCard(BuildContext context, String storeId) {
    // Hive est la SEULE source de vérité - pas de calcul direct
    final dashboardRepo = Provider.of<DashboardLocalRepository>(context, listen: false);

    return StreamBuilder<double>(
      stream: dashboardRepo.watchStockValue(storeId),
      builder: (context, snapshot) {
        final value = snapshot.data ?? 0.0;
        final formattedValue = '${value.toStringAsFixed(0)} CFA';

        return StatCard(
          title: 'Valeur du stock',
          value: snapshot.connectionState == ConnectionState.waiting ? '...' : formattedValue,
          icon: FontAwesomeIcons.dollarSign,
          iconColor: AppTheme.emeraldGreen,
        );
      },
    );
  }

  Widget _buildTodaySalesCard(BuildContext context, String storeId) {
    // Hive est la SEULE source de vérité - pas de calcul direct
    final dashboardRepo = Provider.of<DashboardLocalRepository>(context, listen: false);

    return StreamBuilder<double>(
      stream: dashboardRepo.watchTodaySales(storeId),
      builder: (context, snapshot) {
        final todaySalesTotal = snapshot.data ?? 0.0;
        final formattedValue = '${todaySalesTotal.toStringAsFixed(0)} CFA';

        return StatCard(
          title: 'Ventes du jour',
          value: snapshot.connectionState == ConnectionState.waiting ? '...' : formattedValue,
          icon: FontAwesomeIcons.chartLine,
          iconColor: AppTheme.goldenAccent,
        );
      },
    );
  }

  Widget _buildCriticalProductsCard(BuildContext context, String storeId) {
    // Hive est la SEULE source de vérité - pas de calcul direct
    final dashboardRepo = context.read<DashboardLocalRepository>();

    return StreamBuilder<int>(
      stream: dashboardRepo.watchCriticalProductsCount(storeId),
      builder: (context, snapshot) {
        final count = snapshot.data ?? 0;
        final value = count.toString();

        return StatCard(
          title: 'Alertes stock',
          value: snapshot.connectionState == ConnectionState.waiting ? '...' : value,
          icon: FontAwesomeIcons.triangleExclamation,
          iconColor: count > 0 ? Colors.red : Colors.orange,
        );
      },
    );
  }
