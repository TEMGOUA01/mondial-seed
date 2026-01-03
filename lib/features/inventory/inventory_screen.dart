import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:provider/provider.dart';
import 'package:untitled/core/theme/app_theme.dart';
import 'package:untitled/features/inventory/models/product.dart';
import 'package:untitled/features/inventory/services/product_service.dart';
import 'package:untitled/core/services/session_service.dart';
import 'package:untitled/core/services/sync_service.dart';
import 'package:untitled/core/widgets/sync_status_indicator.dart';
import 'package:untitled/features/inventory/add_product_screen.dart';
import 'package:untitled/features/inventory/widgets/stock_adjustment_bottom_sheet.dart';
import 'package:untitled/features/inventory/widgets/edit_product_bottom_sheet.dart';
import 'package:untitled/features/inventory/widgets/stock_history_bottom_sheet.dart';

class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key});

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen>
    with TickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _searchController.addListener(() {
      setState(() {
        _searchQuery = _searchController.text;
      });
    });

    // 🔄 SYNCHRONISATION AUTOMATIQUE AU DÉMARRAGE
    // Synchroniser automatiquement les produits au démarrage de l'écran
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _autoSyncProducts();
    });
  }

  Future<void> _autoSyncProducts() async {
    final sessionService = context.read<SessionService>();
    final storeId = sessionService.currentUserStoreId;

    if (storeId != null && storeId.isNotEmpty) {
      debugPrint('🔄 InventoryScreen: Synchronisation automatique au démarrage pour store: $storeId');
      try {
        await context.read<ProductService>().syncProductsOnce(storeId);
        debugPrint('✅ InventoryScreen: Synchronisation automatique terminée');
      } catch (e) {
        debugPrint('⚠️ InventoryScreen: Erreur synchronisation automatique: $e');
        // Ne pas afficher d'erreur à l'utilisateur, continuer avec les données locales
      }
    }
  }

  Future<void> _syncProducts(BuildContext context) async {
    final syncService = context.read<SyncService>();
    final sessionService = context.read<SessionService>();
    final storeId = sessionService.currentUserStoreId;

    if (storeId != null) {
      syncService.startSync();
      try {
        await context.read<ProductService>().syncProductsOnce(storeId);
        syncService.completeSync();
      } catch (e) {
        debugPrint('Erreur lors de la synchronisation des produits: $e');
        syncService.failSync();
      }
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  /// Construit l'AppBar avec les services injectés
  PreferredSizeWidget _buildAppBar(String? storeId) {
    return AppBar(
      title: Row(
        children: [
          const Icon(Icons.inventory, size: 24),
          const SizedBox(width: 12),
          const Text('Inventaire'),
        ],
      ),
      backgroundColor: AppTheme.emeraldGreen,
      foregroundColor: Colors.white,
      leading: const SyncStatusIndicator(),
      actions: [
        IconButton(
          icon: const Icon(Icons.refresh, color: Colors.white),
          tooltip: 'Synchroniser les produits',
            onPressed: () {
              // Protection pour éviter l'appel pendant le build
              WidgetsBinding.instance.addPostFrameCallback((_) {
                _syncProducts(context);
              });
            },
        ),
        PopupMenuButton<String>(
          icon: const Icon(Icons.download, color: Colors.white),
          tooltip: 'Extraire l\'inventaire',
          onSelected: (value) =>
              _handleInventoryExport(context, value, storeId),
          itemBuilder: (context) => [
            const PopupMenuItem(
              value: 'general',
              child: Text('Inventaire Général'),
            ),
            const PopupMenuItem(value: 'store', child: Text('Par Magasin')),
          ],
        ),
      ],
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(100.0),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(AppTheme.spacingM),
              child: TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: 'Rechercher un produit...',
                  fillColor: Colors.white,
                  filled: true,
                  border: OutlineInputBorder(
                    borderRadius: AppTheme.mediumRadius,
                    borderSide: BorderSide.none,
                  ),
                  prefixIcon: const Icon(Icons.search, color: Colors.grey),
                  contentPadding: const EdgeInsets.symmetric(
                    vertical: AppTheme.spacingS,
                  ),
                ),
              ),
            ),
            TabBar(
              controller: _tabController,
              indicatorColor: Colors.white,
              labelColor: Colors.white,
              unselectedLabelColor: Colors.white70,
              tabs: const [
                Tab(text: 'Tous'),
                Tab(text: 'En stock'),
                Tab(text: 'Stock faible'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _handleInventoryExport(
    BuildContext context,
    String exportType,
    String? storeId,
  ) {
    if (storeId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Erreur: Magasin non défini')),
      );
      return;
    }

    switch (exportType) {
      case 'general':
        _exportGeneralInventory(context);
        break;
      case 'store':
        _exportStoreInventory(context, storeId);
        break;
    }
  }

  void _exportGeneralInventory(BuildContext context) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Export inventaire général à implémenter')),
    );
  }

  void _exportStoreInventory(BuildContext context, String storeId) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Export inventaire magasin $storeId à implémenter'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Builder(
      builder: (context) {
        final sessionService = context.read<SessionService>();
        final productService = context.read<ProductService>();

        final storeId = sessionService.currentUserStoreId;
        debugPrint('🏪 InventoryScreen: Utilise storeId = "$storeId"');

        return Scaffold(
          appBar: _buildAppBar(storeId),
          body: storeId == null
              ? const Center(
                  child: Text(
                    'Erreur: Magasin non défini.\nVeuillez vous reconnecter.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 16),
                  ),
                )
              : StreamBuilder<List<Product>>(
                  stream: productService.getProductsByStore(storeId),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            CircularProgressIndicator(),
                            SizedBox(height: 16),
                            Text('Chargement des produits...'),
                          ],
                        ),
                      );
                    }

                    if (snapshot.hasError) {
                      return Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(
                              Icons.error_outline,
                              size: 64,
                              color: Colors.red,
                            ),
                            const SizedBox(height: 16),
                            Text(
                              'Erreur de chargement: ${snapshot.error}',
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.red),
                            ),
                          ],
                        ),
                      );
                    }

                    final products = snapshot.data ?? [];
                    debugPrint(
                      '📱 InventoryScreen: StreamBuilder reçoit ${products.length} produits',
                    );

                    var filteredProducts = products;
                    if (_searchQuery.isNotEmpty) {
                      filteredProducts = products
                          .where(
                            (p) => p.name.toLowerCase().contains(
                              _searchQuery.toLowerCase(),
                            ),
                          )
                          .toList();
                      debugPrint(
                        '📱 InventoryScreen: Après filtrage: ${filteredProducts.length} produits',
                      );
                    }

                    if (products.isEmpty) {
                      return const Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.inventory_2_outlined,
                              size: 64,
                              color: Colors.grey,
                            ),
                            SizedBox(height: 16),
                            Text(
                              'Aucun produit trouvé.\nAppuyez sur le bouton de synchronisation pour charger les produits.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Colors.grey),
                            ),
                          ],
                        ),
                      );
                    }

                    return TabBarView(
                      controller: _tabController,
                      children: [
                        _buildProductList(filteredProducts),
                        _buildProductList(
                          filteredProducts
                              .where((p) => p.quantity > 0)
                              .toList(),
                        ),
                        _buildProductList(
                          filteredProducts
                              .where((p) => p.quantity < 20)
                              .toList(),
                        ),
                      ],
                    );
                  },
                ),
          floatingActionButton: FloatingActionButton(
            heroTag: 'fab_inventory',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (context) => const AddProductScreen(),
                ),
              );
            },
            backgroundColor: AppTheme.goldenAccent,
            child: const Icon(Icons.add, color: Colors.black),
            tooltip: 'Ajouter un produit',
          ),
        );
      },
    );
  }

  Widget _buildProductList(List<Product> products) {
    if (products.isEmpty) {
      return const Center(child: Text('Aucun produit dans cette catégorie.'));
    }

    return ListView.builder(
      padding: const EdgeInsets.all(AppTheme.spacingL),
      itemCount: products.length,
      itemBuilder: (context, index) {
        final product = products[index];
        final bool isLowStock = product.quantity < 20;

        return Container(
          margin: const EdgeInsets.only(bottom: AppTheme.spacingM),
          decoration: AppTheme.glassDecoration,
          child: ListTile(
            leading: Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                color: isLowStock
                    ? Colors.red.withOpacity(0.2)
                    : AppTheme.emeraldGreen.withOpacity(0.2),
                borderRadius: AppTheme.mediumRadius,
              ),
              child: Icon(
                isLowStock
                    ? FontAwesomeIcons.exclamationTriangle
                    : FontAwesomeIcons.seedling,
                color: isLowStock ? Colors.red : AppTheme.emeraldGreen,
              ),
            ),
            title: Text(
              product.name,
              style: const TextStyle(fontWeight: FontWeight.w500),
            ),
            subtitle: Text(
              'Catégorie: ${product.category} • Quantité: ${product.quantity}',
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${product.price.toStringAsFixed(0)} CFA',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: AppTheme.emeraldGreen,
                  ),
                ),
                const SizedBox(width: AppTheme.spacingS),
                IconButton(
                  icon: const Icon(
                    Icons.edit_note,
                    color: AppTheme.goldenAccent,
                  ),
                  onPressed: () {
                    showModalBottomSheet(
                      context: context,
                      isScrollControlled: true,
                      builder: (context) =>
                          EditProductBottomSheet(product: product),
                    );
                  },
                ),
                const SizedBox(width: AppTheme.spacingS),
                IconButton(
                  icon: const Icon(
                    Icons.sync_alt,
                    color: AppTheme.goldenAccent,
                  ),
                  onPressed: () {
                    showModalBottomSheet(
                      context: context,
                      isScrollControlled: true,
                      builder: (context) =>
                          StockAdjustmentBottomSheet(product: product),
                    );
                  },
                ),
                const SizedBox(width: AppTheme.spacingS),
                IconButton(
                  icon: const Icon(Icons.history, color: AppTheme.goldenAccent),
                  onPressed: () {
                    showModalBottomSheet(
                      context: context,
                      isScrollControlled: true,
                      builder: (context) =>
                          StockHistoryBottomSheet(product: product),
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
