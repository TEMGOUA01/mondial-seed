import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:intl/intl.dart';
import 'package:untitled/core/theme/app_theme.dart';
import 'package:untitled/core/services/session_service.dart';
import 'models/order_hive_model.dart';
import 'services/order_service.dart';
import 'models/order_model.dart';
import 'order_detail_screen.dart';

/// Écran principal des commandes
/// Affiche la liste des commandes depuis Firestore
///
/// FUTUR OFFLINE :
/// - Utiliser orderService.getOrdersWithOfflineSupport()
/// - Afficher un indicateur de statut de synchronisation
/// - Bouton pour forcer la synchronisation
class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key});

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> with TickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _searchController.addListener(() {
      setState(() {
        // refresh UI
      });
    });

    // 🔄 SYNCHRONISATION AUTOMATIQUE AU DÉMARRAGE
    // Synchroniser automatiquement les commandes au démarrage de l'écran
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _autoSyncOrders();
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _autoSyncOrders() async {
    final orderService = context.read<OrderService>();
    final sessionService = context.read<SessionService>();
    final storeId = sessionService.currentUserStoreId;

    if (storeId != null && storeId.isNotEmpty) {
      debugPrint('🔄 OrdersScreen: Synchronisation automatique au démarrage pour store: "$storeId"');
      try {
        // Synchroniser TOUTES les commandes depuis Firestore vers Hive
        await orderService.syncAllOrdersFromFirestore();
        debugPrint('✅ OrdersScreen: Synchronisation automatique terminée');

        // Vérifier le contenu de la box après synchronisation
        final box = Hive.isBoxOpen('orders_pending')
            ? Hive.box<OrderHiveModel>('orders_pending')
            : await Hive.openBox<OrderHiveModel>('orders_pending');
        final allOrders = box.values.toList();
        debugPrint('📊 OrdersScreen: Box contient ${allOrders.length} commandes au total');
        final storeOrders = allOrders.where((o) => o.storeId == storeId).toList();
        debugPrint('📊 OrdersScreen: ${storeOrders.length} commandes pour store "$storeId"');

      } catch (e) {
        debugPrint('⚠️ OrdersScreen: Erreur synchronisation automatique: $e');
        // Ne pas afficher d'erreur à l'utilisateur, continuer avec les données locales
      }
    } else {
      debugPrint('⚠️ OrdersScreen: StoreId null ou vide, synchronisation ignorée');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = MediaQuery.of(context).size.width > 800;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const Icon(Icons.receipt_long, size: 24),
            const SizedBox(width: 12),
            const Text('Commandes'),
          ],
        ),
        backgroundColor: AppTheme.emeraldGreen,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.filter_list),
            onPressed: () {
              // TODO: Implémenter le filtrage
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Filtrage à venir')),
              );
            },
            tooltip: 'Filtrer',
          ),
          // DEBUG: Bouton pour tester la synchronisation
          IconButton(
            icon: const Icon(Icons.sync),
            onPressed: () async {
              final storeId = context.read<SessionService>().currentUserStoreId;
              debugPrint('🔍 DEBUG: Test synchronisation manuelle pour store: $storeId');

              try {
                final orderService = context.read<OrderService>();
                await orderService.syncAllOrdersFromFirestore();
                if (!context.mounted) return;
                final messenger = ScaffoldMessenger.of(context);
                messenger.showSnackBar(
                  const SnackBar(content: Text('Synchronisation terminée - vérifier logs')),
                );
              } catch (e) {
                if (!context.mounted) return;
                final messenger = ScaffoldMessenger.of(context);
                messenger.showSnackBar(
                  SnackBar(content: Text('Erreur: $e')),
                );
              }
            },
            tooltip: 'Synchroniser',
          ),
          // DEBUG: Bouton pour inspecter la box Hive
          IconButton(
            icon: const Icon(Icons.info),
            onPressed: () async {
              final storeId = context.read<SessionService>().currentUserStoreId;
              final box = Hive.isBoxOpen('orders_pending')
                  ? Hive.box<OrderHiveModel>('orders_pending')
                  : await Hive.openBox<OrderHiveModel>('orders_pending');

              debugPrint('🔍 DEBUG: Inspection box Hive "orders_pending"');
              debugPrint('📊 Total dans box: ${box.length} éléments');

              if (box.isNotEmpty) {
                final allOrders = box.values.toList();
                debugPrint('📋 Toutes les commandes:');
                for (final order in allOrders.take(5)) {
                  debugPrint('  - ID: ${order.orderId}, Store: ${order.storeId}, Type: ${order.type}, Total: ${order.totalAmount}, Synced: ${order.synced}');
                }

                if (storeId != null) {
                  final storeOrders = allOrders.where((o) => o.storeId == storeId).toList();
                  debugPrint('📋 Commandes pour store "$storeId": ${storeOrders.length}');
                }
              }

              if (!context.mounted) return;
              final messenger = ScaffoldMessenger.of(context);
              messenger.showSnackBar(
                SnackBar(content: Text('Inspection terminée - voir logs (${box.length} éléments)')),
              );
            },
            tooltip: 'Inspecter Box',
          ),
        ],
      ),
      body: Container(
        color: Theme.of(context).scaffoldBackgroundColor,
        child: Consumer<OrderService>(
          builder: (context, orderService, child) {
            return ValueListenableBuilder(
              valueListenable: context.read<Box<OrderHiveModel>>().listenable(),
              builder: (context, Box<OrderHiveModel> box, _) {
                try {
                  final storeId = context.read<SessionService>().currentUserStoreId;

                  if (storeId == null) {
                    return const Center(
                      child: Text('Magasin non défini'),
                    );
                  }

                  final orders = box.values
                      .where((order) => order.storeId == storeId)
                      .map((order) => order.toOrderModel())
                      .toList()
                    ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

                  debugPrint('📋 OrdersScreen: ${orders.length} commandes chargées depuis Hive pour store: $storeId');

                  if (orders.isEmpty) {
                    return _buildEmptyStateWithTestData(context, orderService);
                  }

                  return _buildOrdersList(context, orders, isDesktop);
                } catch (e) {
                  return _buildErrorState(e.toString());
                }
              },
            );
          },
        ),
      ),
    );
  }

  Widget _buildErrorState(String error) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.red[50],
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.error_outline,
                size: 48,
                color: Colors.red[400],
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              'Erreur de chargement',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Colors.red,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              error,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: Colors.grey[600],
              ),
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: () {
                // TODO: Implémenter le rechargement
              },
              icon: const Icon(Icons.refresh),
              label: const Text('Réessayer'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.emeraldGreen,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyStateWithTestData(BuildContext context, OrderService orderService) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(32),
              decoration: BoxDecoration(
                color: Colors.grey[100],
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.receipt_long,
                size: 64,
                color: Colors.grey[400],
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              'Aucune commande trouvée',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Colors.grey,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Les nouvelles commandes apparaîtront ici automatiquement',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: Colors.grey[600],
              ),
            ),
            const SizedBox(height: 32),
            ElevatedButton.icon(
              onPressed: () => _showTestDataDialog(context),
              icon: const Icon(Icons.add),
              label: const Text('Créer des données de test'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.emeraldGreen,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showTestDataDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Données de test'),
        content: const Text(
          'Pour voir des commandes dans cette interface, vous devez d\'abord créer des ventes dans l\'application POS.\n\n'
          'Les commandes sont automatiquement créées lors des ventes et apparaîtront ici en temps réel.'
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Compris'),
          ),
        ],
      ),
    );
  }

  Widget _buildOrdersList(BuildContext context, List<OrderModel> orders, bool isDesktop) {
    return ListView.builder(
      padding: EdgeInsets.all(isDesktop ? AppTheme.spacingXL : AppTheme.spacingL),
      itemCount: orders.length,
      itemBuilder: (context, index) {
        final order = orders[index];
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: _buildOrderCard(context, order, isDesktop),
        );
      },
    );
  }

  Widget _buildOrderCard(BuildContext context, OrderModel order, bool isDesktop) {
    final currencyFormat = NumberFormat.currency(locale: 'fr_FR', symbol: 'CFA');

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (context) => OrderDetailScreen(orderId: order.id),
            ),
          );
        },
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: Colors.grey[100]!,
              width: 1,
            ),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  // Icône et type
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: _getOrderColor(order.type).withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      _getOrderIcon(order.type),
                      color: _getOrderColor(order.type),
                      size: 28,
                    ),
                  ),
                  const SizedBox(width: 16),

                  // Informations principales
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // ID de commande
                        Row(
                          children: [
                            Text(
                              'CMD-${order.id.substring(0, 6)}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 16,
                                color: Colors.black87,
                              ),
                            ),
                            const SizedBox(width: 8),
                            // Badge de type
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: _getOrderColor(order.type).withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                _getOrderTypeText(order.type),
                                style: TextStyle(
                                  fontSize: 10,
                                  color: _getOrderColor(order.type),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            // Badge de synchronisation (si non synchronisé)
                            if (!order.synced) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Colors.orange.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: Colors.orange.withValues(alpha: 0.3),
                                    width: 1,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.sync_problem,
                                      size: 10,
                                      color: Colors.orange[700],
                                    ),
                                    const SizedBox(width: 2),
                                    Text(
                                      'Non sync',
                                      style: TextStyle(
                                        fontSize: 9,
                                        color: Colors.orange[700],
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),

                        const SizedBox(height: 4),

                        // Date et heure
                        Row(
                          children: [
                            Icon(
                              Icons.access_time,
                              size: 14,
                              color: Colors.grey[500],
                            ),
                            const SizedBox(width: 4),
                            Text(
                              DateFormat('dd MMM yyyy à HH:mm', 'fr').format(order.createdAt),
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey[600],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  // Montant et statut
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      // Montant
                      Text(
                        currencyFormat.format(order.totalAmount),
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.emeraldGreen,
                        ),
                      ),

                      const SizedBox(height: 8),

                  // Statut avec icône
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: _getStatusColor(order.status),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _getStatusIcon(order.status),
                          size: 12,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          _getStatusText(order.status),
                          style: const TextStyle(
                            fontSize: 11,
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        // TODO: Ajouter indicateur offline quand implémenté
                        // if (order.isOffline) ...[
                        //   const SizedBox(width: 6),
                        //   Icon(Icons.wifi_off, size: 10, color: Colors.white70),
                        // ],
                      ],
                    ),
                  ),
                    ],
                  ),
                ],
              ),

              // Ligne de séparation subtile
              if (isDesktop) ...[
                const SizedBox(height: 16),
                Container(
                  height: 1,
                  color: Colors.grey[100],
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Appuyer pour voir les détails',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey[500],
                      ),
                    ),
                    Icon(
                      Icons.arrow_forward_ios,
                      size: 14,
                      color: Colors.grey[400],
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Color _getOrderColor(String type) {
    switch (type.toLowerCase()) {
      case 'sale':
        return AppTheme.emeraldGreen;
      case 'purchase':
        return Colors.blue;
      case 'transfer':
        return Colors.orange;
      default:
        return Colors.grey;
    }
  }

  IconData _getOrderIcon(String type) {
    switch (type.toLowerCase()) {
      case 'sale':
        return Icons.shopping_cart;
      case 'purchase':
        return Icons.inventory;
      case 'transfer':
        return Icons.swap_horiz;
      default:
        return Icons.receipt;
    }
  }

  String _getOrderTypeText(String type) {
    switch (type.toLowerCase()) {
      case 'sale':
        return 'VENTE';
      case 'purchase':
        return 'ACHAT';
      case 'transfer':
        return 'TRANSFERT';
      default:
        return type.toUpperCase();
    }
  }

  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'pending':
        return Colors.orange[600]!;
      case 'synced':
        return AppTheme.emeraldGreen;
      case 'cancelled':
        return Colors.red[500]!;
      default:
        return Colors.grey[500]!;
    }
  }

  IconData _getStatusIcon(String status) {
    switch (status.toLowerCase()) {
      case 'pending':
        return Icons.schedule;
      case 'synced':
        return Icons.check_circle;
      case 'cancelled':
        return Icons.cancel;
      default:
        return Icons.help;
    }
  }

  String _getStatusText(String status) {
    switch (status.toLowerCase()) {
      case 'pending':
        return 'EN ATTENTE';
      case 'synced':
        return 'SYNCHRONISÉ';
      case 'cancelled':
        return 'ANNULÉ';
      default:
        return status.toUpperCase();
    }
  }
}
