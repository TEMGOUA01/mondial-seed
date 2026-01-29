import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:intl/intl.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fl_chart/fl_chart.dart';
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
import '../../features/inventory/models/product.dart';
import '../../features/sales/models/pending_sale.dart';
import '../../features/invoices/models/invoice_hive_model.dart';

/// Wrapper pour DesktopDashboard qui attend l'initialisation du repository
class DesktopDashboardWrapper extends StatefulWidget {
  const DesktopDashboardWrapper({super.key});

  @override
  State<DesktopDashboardWrapper> createState() =>
      _DesktopDashboardWrapperState();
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
  bool _statsSynced = false;

  @override
  void initState() {
    super.initState();
    _debugHelper.setupKeyboardShortcuts(context, _navigateToDebug);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    // Synchroniser les statistiques une seule fois au démarrage
    if (!_statsSynced && mounted) {
      _statsSynced = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _syncDashboardStatsToFirebase(context);
      });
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
    final List<({IconData icon, String label, int index, bool isRoute})>
    menuItems = [
      (
        icon: FontAwesomeIcons.house,
        label: 'Accueil',
        index: 0,
        isRoute: false,
      ),
      (
        icon: FontAwesomeIcons.box,
        label: 'Inventaire',
        index: 1,
        isRoute: false,
      ), // Affiché dans l'onglet
      (
        icon: FontAwesomeIcons.cashRegister,
        label: 'POS',
        index: 2,
        isRoute: false,
      ), // Intégré dans le dashboard
      (
        icon: FontAwesomeIcons.cartShopping,
        label: 'Commandes',
        index: 3,
        isRoute: false,
      ),
      (
        icon: FontAwesomeIcons.receipt,
        label: 'Factures',
        index: 4,
        isRoute: false,
      ),
      (
        icon: FontAwesomeIcons.truck,
        label: 'Livraisons',
        index: 5,
        isRoute: false,
      ),
      (
        icon: FontAwesomeIcons.chartLine,
        label: 'Rapports',
        index: 6,
        isRoute: false,
      ),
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
                        SnackBar(
                          content: Text(
                            'Navigation vers ${item.label} (Fonctionnalité à venir)',
                          ),
                        ),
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

              // Statistics Cards - CALCUL DIRECT DEPUIS LES BOX HIVE
              return ValueListenableBuilder(
                valueListenable: Hive.box<Product>(
                  'local_products',
                ).listenable(),
                builder: (context, Box<Product> productsBox, _) {
                  return ValueListenableBuilder(
                    valueListenable: Hive.box<PendingSale>(
                      'pending_sales',
                    ).listenable(),
                    builder: (context, Box<PendingSale> salesBox, _) {
                      return ValueListenableBuilder(
                        valueListenable: Hive.box<InvoiceHiveModel>(
                          'invoices',
                        ).listenable(),
                        builder:
                            (context, Box<InvoiceHiveModel> invoicesBox, _) {
                              // CALCULS DIRECTS DEPUIS HIVE
                              final stockValue = _calculateStockValue(
                                productsBox,
                                storeId,
                              );
                              final todaySales = _calculateTodaySales(
                                invoicesBox,
                                storeId,
                              );
                              final criticalProductsCount =
                                  _calculateCriticalProducts(
                                    productsBox,
                                    storeId,
                                  );
                              final monthlyData = _calculateMonthlySalesData(
                                salesBox,
                                invoicesBox,
                                storeId,
                              );

                              return Column(
                                children: [
                                  // Statistics Cards
                                  Row(
                                    children: [
                                      Expanded(
                                        child: _buildStockValueCard(stockValue),
                                      ),
                                      const SizedBox(width: AppTheme.spacingL),
                                      Expanded(
                                        child: _buildTodaySalesCard(todaySales),
                                      ),
                                      const SizedBox(width: AppTheme.spacingL),
                                      Expanded(
                                        child: _buildCriticalProductsCard(
                                          criticalProductsCount,
                                        ),
                                      ),
                                    ],
                                  ),

                                  const SizedBox(height: AppTheme.spacingXL),

                                  // Monthly Sales Chart
                                  _buildMonthlySalesChart(monthlyData),
                                ],
                              );
                            },
                      );
                    },
                  );
                },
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

      final firstNegativeProduct = negativeStockProducts.first;

      final negativeProductsText = negativeStockProducts
          .take(3) // Afficher max 3 produits pour éviter l'overflow
          .map((p) => '${p.name} (${p.quantity})')
          .join(', ');

      return Container(
        margin: const EdgeInsets.only(bottom: AppTheme.spacingL),
        padding: const EdgeInsets.all(AppTheme.spacingM),
        decoration: BoxDecoration(
          color: Colors.red.withOpacity(0.1),
          border: Border.all(color: Colors.red.withOpacity(0.3)),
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
                      color: Colors.red.withOpacity(0.8),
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
          child: Container(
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
            final syncTooltip = invoice.synced
                ? 'Synchronisé avec Firebase'
                : 'Stockage local uniquement';

            return ListTile(
              leading: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: invoice.status == 'paid'
                      ? AppTheme.emeraldGreen.withOpacity(0.1)
                      : Colors.orange.withOpacity(0.1),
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
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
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

/// CALCULS DIRECTS DEPUIS HIVE - SANS REPOSITORY INTERMÉDIAIRE

/// CALCULE LES VENTES PAR JOUR DU MOIS EN COURS
/// Retourne une Map<jour, montant> pour le graphique linéaire
Map<int, double> _calculateMonthlySalesData(
  Box<PendingSale> salesBox,
  Box<InvoiceHiveModel> invoicesBox,
  String storeId,
) {
  final now = DateTime.now();
  final currentMonth = DateTime(now.year, now.month);
  final nextMonth = DateTime(now.year, now.month + 1);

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

  debugPrint(
    '📊 Dashboard: Données mensuelles calculées - ${dailySales.length} jours, total: ${dailySales.values.fold(0.0, (a, b) => a + b).toStringAsFixed(0)} CFA',
  );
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
  for (final product in productsBox.values) {
    if (product.storeId == storeId &&
        (product.quantity <= 0 || product.quantity < 5)) {
      // Alertes pour stock négatif OU stock < 5
      criticalCount++;
    }
  }
  return criticalCount;
}

/// CALCULE LES VENTES DU JOUR UNIQUEMENT À PARTIR DES FACTURES PAYÉES
/// Les factures représentent les vraies ventes confirmées qui persistent
double _calculateTodaySales(Box<InvoiceHiveModel> invoicesBox, String storeId) {
  double totalSales = 0.0;
  final today = DateTime.now();
  final todayString = DateFormat('yyyy-MM-dd').format(today);

  // UNIQUEMENT LES FACTURES PAYÉES DU JOUR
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

  debugPrint(
    '📊 Dashboard: Ventes du jour calculées: $totalSales CFA (${invoicesBox.values.where((i) => i.storeId == storeId && i.status == 'paid').length} factures)',
  );
  return totalSales;
}

/// SYNCHRONISATION VERS FIREBASE POUR VÉRIFICATION
Future<void> _syncDashboardStatsToFirebase(BuildContext context) async {
  try {
    final sessionService = Provider.of<SessionService>(context, listen: false);
    final storeId = sessionService.currentUserStoreId;

    if (storeId == null) return;

    final productsBox = Hive.box<Product>('local_products');
    final invoicesBox = Hive.box<InvoiceHiveModel>('invoices');

    // Calculer les statistiques actuelles
    final stockValue = _calculateStockValue(productsBox, storeId);
    final todaySales = _calculateTodaySales(invoicesBox, storeId);
    final criticalProducts = _calculateCriticalProducts(productsBox, storeId);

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

    debugPrint(
      '✅ Dashboard: Stats synchronisées vers Firebase - Stock: ${stockValue.toStringAsFixed(0)} CFA, Ventes: ${todaySales.toStringAsFixed(0)} CFA, Alertes: $criticalProducts',
    );
  } catch (e) {
    debugPrint('❌ Dashboard: Erreur synchronisation Firebase: $e');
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
    icon: FontAwesomeIcons.triangleExclamation,
    iconColor: criticalCount > 0 ? Colors.red : Colors.orange,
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
                      color: Colors.grey.withOpacity(0.2),
                      strokeWidth: 1,
                    );
                  },
                  getDrawingVerticalLine: (value) {
                    return FlLine(
                      color: Colors.grey.withOpacity(0.2),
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
                        final formatted = NumberFormat.compact().format(value);
                        return Text(
                          formatted,
                          style: const TextStyle(fontSize: 12),
                        );
                      },
                      reservedSize: 40,
                    ),
                  ),
                ),
                borderData: FlBorderData(
                  show: true,
                  border: Border.all(color: Colors.grey.withOpacity(0.3)),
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
                      color: AppTheme.emeraldGreen.withOpacity(0.1),
                      gradient: LinearGradient(
                        colors: [
                          AppTheme.emeraldGreen.withOpacity(0.3),
                          AppTheme.emeraldGreen.withOpacity(0.05),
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
