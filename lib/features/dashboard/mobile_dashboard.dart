import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/custom_card.dart';
import '../../core/services/session_service.dart';
import '../../core/services/connectivity_service.dart';
import '../../features/dashboard/repositories/dashboard_local_repository.dart';
import '../../features/auth/account_screen.dart'; // Import du SessionService
import '../../features/inventory/inventory_screen.dart'; // Import de InventoryScreen
import '../../features/debug/services/debug_access_helper.dart';
import '../../core/routes/app_routes.dart';

class MobileDashboard extends StatefulWidget {
  const MobileDashboard({super.key});

  @override
  State<MobileDashboard> createState() => _MobileDashboardState();
}

class _MobileDashboardState extends State<MobileDashboard> {
  int _selectedIndex = 0; // Pour la navigation BottomNavigationBar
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

  // Gère le contenu principal en fonction de l'index sélectionné
  Widget _buildBodyContent() {
    switch (_selectedIndex) {
      case 0:
        return _buildHomeContent();
      case 1:
        return const InventoryScreen(); // InventoryScreen gère maintenant les données utilisateur depuis Hive
      case 2:
        // TODO: OrdersScreen
        return const Center(child: Text('Écran Commandes (À venir)'));
      case 3:
        return const AccountScreen();
      default:
        return _buildHomeContent();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Consumer<SessionService>(
          builder: (context, sessionService, child) {
            final userData = sessionService.getCurrentUser();
            final userRole = userData?['role']?.toLowerCase() ?? '';

            String title;
            switch (userRole) {
              case 'patronne':
                title = 'Espace Patronne';
                break;
              case 'comptable':
                title = 'Espace Comptable';
                break;
              case 'caissiere':
                title = 'Espace Caissière';
                break;
              case 'stock':
                title = 'Espace Stock';
                break;
              default:
                title = 'Mondial Seed';
            }
            return _debugHelper.wrapWithSecretGesture(
              context: context,
              snackBarMessage: '🐛 Debug Hive activé',
              onDebugActivated: _navigateToDebug,
              child: Text(title),
            );
          },
        ),
        backgroundColor: AppTheme.emeraldGreen,
        foregroundColor: Colors.white,
        actions: [
          Consumer<ConnectivityService>(
            builder: (context, connectivityService, child) {
              final isOnline = connectivityService.isOnline;
              return Container(
                margin: const EdgeInsets.only(right: 8),
                child: Tooltip(
                  message: isOnline ? 'Connecté' : 'Hors ligne',
                  child: Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isOnline ? Colors.white : Colors.red,
                      border: Border.all(
                        color: isOnline ? AppTheme.emeraldGreen : Colors.red,
                        width: 2,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.notifications),
            onPressed: () {},
            tooltip: 'Notifications',
          ),
        ],
      ),
      body: _buildBodyContent(), // Le contenu est géré ici
      bottomNavigationBar: _buildBottomNavigationBar(),
      floatingActionButton: FloatingActionButton(
        heroTag: 'fab_mobile_dashboard',
        onPressed: () {
          // TODO: Implement barcode scanning (pass storeId if needed)
        },
        backgroundColor: AppTheme.goldenAccent,
        child: const FaIcon(FontAwesomeIcons.barcode, color: Colors.black),
        tooltip: 'Scanner un produit',
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
    );
  }

  Widget _buildHomeContent() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppTheme.spacingL),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Statistics Cards - LECTURE UNIQUEMENT DEPUIS HIVE
          // DashboardLocalRepository est la SEULE source de vérité
          Consumer<SessionService>(
            builder: (context, sessionService, child) {
              final storeId = sessionService.currentUserStoreId;
              if (storeId == null) {
                return const Center(child: Text('Magasin non trouvé'));
              }

              return Column(
                children: [
                  _buildStockValueCard(context, storeId), // Depuis Hive uniquement
                  const SizedBox(height: AppTheme.spacingL),
                  _buildTodaySalesCard(storeId), // Depuis Hive uniquement
                  const SizedBox(height: AppTheme.spacingL),
                  _buildCriticalProductsCard(context, storeId), // Depuis Hive uniquement
                ],
              );
            },
          ),

          const SizedBox(height: AppTheme.spacingXL),

          // Quick Actions Grid
          _buildQuickActionsGrid(),

          const SizedBox(height: AppTheme.spacingXL),

          // Recent Products
          Text(
            'Produits récents',
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: AppTheme.spacingL),
          _buildRecentProductsList(),
        ],
      ),
    );
  }

  Widget _buildQuickActionsGrid() {
    final actions = [
      {
        'icon': FontAwesomeIcons.box,
        'label': 'Inventaire',
        'color': AppTheme.emeraldGreen,
      },
      {
        'icon': FontAwesomeIcons.cartShopping,
        'label': 'Commandes',
        'color': AppTheme.richPurple,
      },
      {
        'icon': FontAwesomeIcons.truck,
        'label': 'Livraisons',
        'color': AppTheme.goldenAccent,
      },
      {
        'icon': FontAwesomeIcons.chartLine,
        'label': 'Rapports',
        'color': Colors.teal,
      },
    ];

    return GridView.count(
      crossAxisCount: 2,
      crossAxisSpacing: AppTheme.spacingL,
      mainAxisSpacing: AppTheme.spacingL,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      children: actions.map((action) {
        return CustomCard(
          onTap: () {
            // TODO: Navigate to respective screens
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Navigation vers ${action['label']}')),
            );
          },
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              FaIcon(
                action['icon'] as IconData,
                color: action['color'] as Color,
                size: 32,
              ),
              const SizedBox(height: AppTheme.spacingM),
              Text(
                action['label'] as String,
                style: const TextStyle(
                  fontWeight: FontWeight.w500,
                  fontSize: 14,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _buildRecentProductsList() {
    final recentProducts = [
      {
        'name': 'Semences de maïs hybride',
        'category': 'Semences',
        'stock': 45,
        'price': '18 900 CFA',
      },
      {
        'name': 'Engrais NPK 15-15-15',
        'category': 'Engrais',
        'stock': 12,
        'price': '35 500 CFA',
      },
      {
        'name': 'Pesticides bio',
        'category': 'Pesticides',
        'stock': 3,
        'price': '28 000 CFA',
      },
    ];

    return Column(
      children: recentProducts.map((product) {
        final isLowStock = (product['stock'] as int) <= 15;

        return Container(
          margin: const EdgeInsets.only(bottom: AppTheme.spacingM),
          decoration: AppTheme.glassDecoration,
          child: ListTile(
            leading: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: isLowStock
                    ? Colors.orange.withOpacity(0.2)
                    : AppTheme.emeraldGreen.withOpacity(0.2),
                shape: BoxShape.circle,
              ),
              child: Icon(
                isLowStock
                    ? FontAwesomeIcons.exclamationTriangle
                    : FontAwesomeIcons.seedling,
                color: isLowStock ? Colors.orange : AppTheme.emeraldGreen,
                size: 20,
              ),
            ),
            title: Text(
              product['name'] as String,
              style: const TextStyle(fontWeight: FontWeight.w500),
            ),
            subtitle: Text(
              '${product['category']} • Stock: ${product['stock']}',
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
            trailing: Text(
              product['price'] as String,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: AppTheme.emeraldGreen,
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildBottomNavigationBar() {
    return BottomAppBar(
      color: AppTheme.richPurple,
      shape: const CircularNotchedRectangle(),
      notchMargin: 8,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _buildNavItem(
            icon: FontAwesomeIcons.house,
            label: 'Accueil',
            index: 0,
          ),
          _buildNavItem(icon: FontAwesomeIcons.box, label: 'Stock', index: 1),
          const SizedBox(width: 40), // Space for FAB
          _buildNavItem(
            icon: FontAwesomeIcons.cartShopping,
            label: 'Commandes',
            index: 2,
          ),
          _buildNavItem(icon: FontAwesomeIcons.user, label: 'Profil', index: 3),
        ],
      ),
    );
  }

  Widget _buildNavItem({
    required IconData icon,
    required String label,
    required int index,
  }) {
    final isSelected = _selectedIndex == index;

    return InkWell(
      onTap: () {
        setState(() {
          _selectedIndex = index;
        });
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FaIcon(
            icon,
            color: isSelected ? Colors.white : Colors.white70,
            size: 20,
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              color: isSelected ? Colors.white : Colors.white70,
              fontSize: 10,
              fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStockValueCard(BuildContext context, String storeId) {
    // Hive est la SEULE source de vérité - pas de calcul direct
    final dashboardRepo = context.read<DashboardLocalRepository>();

    return StreamBuilder<double>(
      stream: dashboardRepo.watchStockValue(storeId),
      builder: (context, snapshot) {
        final value = snapshot.data ?? 0.0;
        final formattedValue = '${value.toStringAsFixed(0)} CFA';

        return CustomCard(
          child: ListTile(
            leading: FaIcon(
              FontAwesomeIcons.dollarSign,
              color: AppTheme.emeraldGreen,
              size: 24,
            ),
            title: const Text('Valeur du stock'),
            subtitle: snapshot.connectionState == ConnectionState.waiting
                ? const Text('Chargement...')
                : Text(
                    formattedValue,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.emeraldGreen,
                    ),
                  ),
          ),
        );
      },
    );
  }

  Widget _buildTodaySalesCard(String storeId) {
    // Hive est la SEULE source de vérité - pas de calcul direct
    final dashboardRepo = context.read<DashboardLocalRepository>();

    return StreamBuilder<double>(
      stream: dashboardRepo.watchTodaySales(storeId),
      builder: (context, snapshot) {
        final todaySalesTotal = snapshot.data ?? 0.0;
        final formattedValue = '${todaySalesTotal.toStringAsFixed(0)} CFA';

        return CustomCard(
          child: ListTile(
            leading: FaIcon(
              FontAwesomeIcons.chartLine,
              color: AppTheme.goldenAccent,
              size: 24,
            ),
            title: const Text('Ventes du jour'),
            subtitle: snapshot.connectionState == ConnectionState.waiting
                ? const Text('Chargement...')
                : Text(
                    formattedValue,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.goldenAccent,
                    ),
                  ),
          ),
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

        return CustomCard(
          child: ListTile(
            leading: FaIcon(
              FontAwesomeIcons.exclamationTriangle,
              color: count > 0 ? Colors.red : Colors.orange,
              size: 24,
            ),
            title: const Text('Alertes stock'),
            subtitle: snapshot.connectionState == ConnectionState.waiting
                ? const Text('Chargement...')
                : Text(
                    value,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: count > 0 ? Colors.red : Colors.orange,
                    ),
                  ),
          ),
        );
      },
    );
  }
}
