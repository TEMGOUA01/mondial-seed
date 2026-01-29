import 'dart:async';

import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:provider/provider.dart';
import 'package:untitled/core/theme/app_theme.dart';
import 'package:untitled/features/inventory/models/product.dart';
import 'package:untitled/features/inventory/services/product_service.dart';
import 'package:untitled/core/services/session_service.dart';
import 'package:untitled/core/services/synchronization_service.dart';
import 'package:untitled/core/services/print_service.dart';
import 'package:untitled/core/widgets/sync_status_indicator.dart';
import 'package:untitled/core/constants/permission_keys.dart';
import 'package:untitled/core/storage/hive_repositories.dart';
import 'package:untitled/core/storage/hive_safe_wrapper.dart';
import 'package:untitled/features/inventory/add_product_screen.dart';
import 'package:untitled/features/inventory/widgets/stock_adjustment_bottom_sheet.dart';
import 'package:untitled/features/inventory/widgets/edit_product_bottom_sheet.dart';
import 'package:untitled/features/inventory/widgets/stock_history_bottom_sheet.dart';
import 'package:untitled/features/inventory/screens/load_stock_screen.dart';
import 'package:untitled/features/inventory/screens/close_tour_screen.dart';
import 'package:untitled/features/inventory/services/stock_movement_engine.dart';
import 'package:untitled/features/stores/services/store_service.dart';
import 'package:untitled/features/stores/models/store.dart';
import 'package:hive_flutter/hive_flutter.dart';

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

  static const Color _lowStock = Colors.red;
  static const Color _warnStock = AppTheme.goldenAccentDark;
  static const int _lowStockThreshold = 5;
  static const int _warnStockThreshold = 15;

  Future<int?> _askTransferQuantity(BuildContext context) async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Quantité à transférer'),
          content: TextField(
            controller: ctrl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(hintText: 'Ex: 10'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Annuler'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(true),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.goldenAccent,
                foregroundColor: Colors.black,
              ),
              child: const Text('OK'),
            ),
          ],
        );
      },
    );

    if (ok != true) return null;
    final qty = int.tryParse(ctrl.text.trim());
    if (qty == null || qty <= 0) return null;
    return qty;
  }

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
    // La synchronisation est maintenant gérée de manière centralisée.
    // On peut potentiellement déclencher une synchronisation ici si nécessaire.
    // Par exemple, au démarrage de l'app, le SynchronizationService pourrait
    // être initialisé pour s'exécuter.
    // Pour l'instant, on se fie au bouton manuel et à la synchro de fond.
    final syncService = context.read<SynchronizationService>();
    unawaited(syncService.syncAllForCurrentUser(force: false));
  }

  Future<void> _syncProducts(BuildContext context) async {
    final syncService = context.read<SynchronizationService>();
    await syncService.syncAllForCurrentUser(force: true);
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
          icon: const Icon(Icons.more_vert, color: Colors.white),
          tooltip: 'Plus',
          onSelected: (value) {
            switch (value) {
              case 'print':
                _printInventory(context, storeId);
                return;
              case 'load':
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const LoadStockScreen()),
                );
                return;
              case 'close':
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const CloseTourScreen()),
                );
                return;
              case 'export_general':
                _handleInventoryExport(context, 'general', storeId);
                return;
              case 'export_store':
                _handleInventoryExport(context, 'store', storeId);
                return;
            }
          },
          itemBuilder: (context) => const [
            PopupMenuItem(
              value: 'print',
              child: Row(
                children: [
                  Icon(Icons.print),
                  SizedBox(width: 8),
                  Text('Imprimer'),
                ],
              ),
            ),
            PopupMenuDivider(),
            PopupMenuItem(
              value: 'load',
              child: Row(
                children: [
                  Icon(Icons.add_box),
                  SizedBox(width: 8),
                  Text('Charger stock embarqué'),
                ],
              ),
            ),
            PopupMenuItem(
              value: 'close',
              child: Row(
                children: [
                  Icon(Icons.assignment_turned_in),
                  SizedBox(width: 8),
                  Text('Clôturer tournée'),
                ],
              ),
            ),
            PopupMenuDivider(),
            PopupMenuItem(
              value: 'export_general',
              child: Text('Extraire: Inventaire Général'),
            ),
            PopupMenuItem(
              value: 'export_store',
              child: Text('Extraire: Par Magasin'),
            ),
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
                  suffixIcon: _searchQuery.isEmpty
                      ? null
                      : IconButton(
                          onPressed: () {
                            _searchController.clear();
                          },
                          icon: const Icon(Icons.close, color: Colors.grey),
                        ),
                  contentPadding: const EdgeInsets.symmetric(
                    vertical: AppTheme.spacingS,
                  ),
                ),
              ),
            ),
            TabBar(
              controller: _tabController,
              indicatorColor: AppTheme.goldenAccent,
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
    final sessionService = context.read<SessionService>();
    final storeId = sessionService.currentUserStoreId;
    if (storeId == null || storeId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Erreur: Magasin non défini')),
      );
      return;
    }

    if (!sessionService.canViewGlobalStock) {
      unawaited(_printInventory(context, storeId));
      return;
    }

    unawaited(_printGeneralInventory(context));
  }

  void _exportStoreInventory(BuildContext context, String storeId) {
    final sessionService = context.read<SessionService>();
    if (!sessionService.canViewGlobalStock) {
      unawaited(_printInventory(context, storeId));
      return;
    }

    unawaited(_printInventoryByStorePicker(context));
  }

  Future<void> _printGeneralInventory(BuildContext context) async {
    final dialogNavigator = Navigator.of(context, rootNavigator: true);
    final messenger = ScaffoldMessenger.of(context);
    final productsRepo = context.read<ProductsRepository>();
    final printService = context.read<PrintService>();

    bool dialogShown = false;

    try {
      showDialog(
        context: context,
        useRootNavigator: true,
        barrierDismissible: false,
        builder: (context) => const AlertDialog(
          content: Row(
            children: [
              CircularProgressIndicator(),
              SizedBox(width: 16),
              Text('Préparation de l\'inventaire général...'),
            ],
          ),
        ),
      );
      dialogShown = true;

      final products = await productsRepo.getAll();
      products.sort((a, b) => a.name.compareTo(b.name));

      if (products.isEmpty) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Aucun produit à imprimer')),
        );
        return;
      }

      await printService.printInventory(
        products: products,
        storeName: 'Inventaire Général',
      );

      if (mounted) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Inventaire imprimé avec succès!'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text('Erreur lors de l\'impression: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
      debugPrint('❌ Erreur impression inventaire général: $e');
    } finally {
      if (dialogShown && dialogNavigator.canPop()) {
        dialogNavigator.pop();
      }
    }
  }

  Future<void> _printInventoryByStorePicker(BuildContext context) async {
    final dialogNavigator = Navigator.of(context, rootNavigator: true);
    final messenger = ScaffoldMessenger.of(context);
    final storeService = context.read<StoreService>();
    final productService = context.read<ProductService>();
    final printService = context.read<PrintService>();

    bool dialogShown = false;

    try {
      await storeService.syncStoresOnce();
    } catch (_) {
      // ignore
    }

    final stores = await storeService.watchStores(activeOnly: false).first;
    if (!context.mounted) return;

    if (stores.isEmpty) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Aucun magasin disponible')),
      );
      return;
    }

    Store selected = stores.first;
    final picked = await showDialog<Store>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Choisir un magasin'),
          content: StatefulBuilder(
            builder: (context, setState) {
              return DropdownButtonFormField<String>(
                initialValue: selected.id,
                decoration: const InputDecoration(
                  labelText: 'Magasin',
                  border: OutlineInputBorder(),
                ),
                items: stores
                    .map(
                      (s) => DropdownMenuItem<String>(
                        value: s.id,
                        child: Text(s.isActive ? s.name : '${s.name} (inactif)'),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v == null) return;
                  setState(() {
                    selected = stores.firstWhere((s) => s.id == v);
                  });
                },
              );
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Annuler'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(selected),
              child: const Text('OK'),
            ),
          ],
        );
      },
    );

    if (picked == null) return;

    if (!context.mounted) return;

    showDialog(
      context: context,
      useRootNavigator: true,
      barrierDismissible: false,
      builder: (context) => const AlertDialog(
        content: Row(
          children: [
            CircularProgressIndicator(),
            SizedBox(width: 16),
            Text('Préparation de l\'inventaire...'),
          ],
        ),
      ),
    );
    dialogShown = true;

    try {
      final products = await productService.getProductsForPrinting(picked.id);

      if (products.isEmpty) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Aucun produit à imprimer')),
        );
        return;
      }

      await printService.printInventory(
        products: products,
        storeName: picked.name,
      );

      if (mounted) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Inventaire imprimé avec succès!'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text('Erreur lors de l\'impression: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
      debugPrint('❌ Erreur impression inventaire magasin: $e');
    } finally {
      if (dialogShown && dialogNavigator.canPop()) {
        dialogNavigator.pop();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Builder(
      builder: (context) {
        final sessionService = context.read<SessionService>();
        final productService = context.read<ProductService>();
        final productsRepo = context.read<ProductsRepository>();
        final storeService = context.read<StoreService>();
        final stockEngine = context.read<StockMovementEngine>();

        final storeId = sessionService.currentUserStoreId;
        debugPrint('🏪 InventoryScreen: Utilise storeId = "$storeId"');

        final createdBy = sessionService.currentUserId ?? '';

        final canViewGlobalStock = sessionService.canViewGlobalStock;
        final canCreateProduct = sessionService.canCreateProduct;
        final canTransfer = sessionService.canTransfer;

        return Scaffold(
          appBar: _buildAppBar(storeId),
          body: Container(
            color: AppTheme.appBackground,
            child: Padding(
              padding: const EdgeInsets.all(AppTheme.spacingL),
              child: Card(
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: AppTheme.largeRadius),
                child: storeId == null
                    ? const Center(
                        child: Text(
                          'Erreur: Magasin non défini.\nVeuillez vous reconnecter.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 16),
                        ),
                      )
                    : canViewGlobalStock
                        ? _BossMatrixView(
                            searchQuery: _searchQuery,
                            productsRepo: productsRepo,
                            storeService: storeService,
                            stockEngine: stockEngine,
                            canTransfer: canTransfer,
                            createdBy: createdBy,
                            lowStockThreshold: _lowStockThreshold,
                            warnStockThreshold: _warnStockThreshold,
                            lowStockColor: _lowStock,
                            warnStockColor: _warnStock,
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

                        var filteredProducts = products;
                        if (_searchQuery.isNotEmpty) {
                          final q = _searchQuery.toLowerCase();
                          filteredProducts = products
                              .where(
                                (p) =>
                                    p.name.toLowerCase().contains(q) ||
                                    p.sku.toLowerCase().contains(q),
                              )
                              .toList();
                        }

                        if (products.isEmpty) {
                          final settingsBox =
                              Hive.box<dynamic>('settings');

                          final syncRootRaw = settingsBox.get('sync');
                          final Map<String, dynamic> syncMap = <String, dynamic>{};
                          if (syncRootRaw != null) {
                            final asMap = SafeCast.toMap(syncRootRaw);
                            if (asMap != null) {
                              syncMap.addAll(asMap);
                            }
                          }

                          final rawResult =
                              syncMap['products_last_result_$storeId'];
                          final Map<String, dynamic>? lastResult = rawResult is Map
                              ? rawResult
                                  .map((k, v) => MapEntry(k.toString(), v))
                              : null;

                          final firebaseDocsRaw = lastResult?['firebaseDocs'];
                          final int? firebaseDocs =
                              firebaseDocsRaw is int ? firebaseDocsRaw : null;

                          final matchedDocsRaw = lastResult?['matchedDocs'];
                          final int? matchedDocs =
                              matchedDocsRaw is int ? matchedDocsRaw : null;
                          final showFirebaseEmptyBanner = lastResult != null &&
                              (firebaseDocs == 0 || matchedDocs == 0);
                          final firebaseEmptyText = (firebaseDocs == 0)
                              ? 'Aucun produit trouvé sur Firebase pour ce magasin.'
                              : 'Produits Firebase trouvés, mais aucun ne correspond à storeId="$storeId".';

                          return Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                if (showFirebaseEmptyBanner)
                                  Container(
                                    margin: const EdgeInsets.only(
                                      left: 16,
                                      right: 16,
                                      bottom: 16,
                                    ),
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: Colors.orange.withValues(
                                        alpha: 0.12,
                                      ),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: Colors.orange.withValues(
                                          alpha: 0.3,
                                        ),
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        const Icon(
                                          Icons.warning_amber_rounded,
                                          color: Colors.orange,
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Text(
                                            '$firebaseEmptyText\nVérifie Firestore > products > champ storeId.',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                const Icon(
                                  Icons.inventory_2_outlined,
                                  size: 64,
                                  color: Colors.grey,
                                ),
                                const SizedBox(height: 16),
                                const Text(
                                  'Aucun produit trouvé',
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                const Text(
                                  'Appuyez sur + pour ajouter un produit',
                                  style: TextStyle(color: Colors.grey),
                                ),
                              ],
                            ),
                          );
                        }

                        return TabBarView(
                          controller: _tabController,
                          children: [
                            _buildUnifiedList(
                              products: filteredProducts,
                              allProductsRepo: productsRepo,
                              storeService: storeService,
                              stockEngine: stockEngine,
                              canTransfer: canTransfer,
                              currentStoreId: storeId,
                              createdBy: sessionService.currentUserId ?? 'unknown',
                            ),
                            _buildUnifiedList(
                              products: filteredProducts
                                  .where((p) => p.quantity > 0)
                                  .toList(),
                              allProductsRepo: productsRepo,
                              storeService: storeService,
                              stockEngine: stockEngine,
                              canTransfer: canTransfer,
                              currentStoreId: storeId,
                              createdBy: sessionService.currentUserId ?? 'unknown',
                            ),
                            _buildUnifiedList(
                              products: filteredProducts
                                  .where((p) => p.quantity < 20)
                                  .toList(),
                              allProductsRepo: productsRepo,
                              storeService: storeService,
                              stockEngine: stockEngine,
                              canTransfer: canTransfer,
                              currentStoreId: storeId,
                              createdBy: sessionService.currentUserId ?? 'unknown',
                            ),
                          ],
                        );
                      },
                    ),
              ),
            ),
          ),
          floatingActionButton: canCreateProduct
              ? FloatingActionButton(
                  heroTag: 'fab_inventory',
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (context) => const AddProductScreen(),
                      ),
                    );
                  },
                  backgroundColor: AppTheme.goldenAccent,
                  tooltip: 'Ajouter un produit',
                  child: const Icon(Icons.add, color: Colors.black),
                )
              : null,
        );
      },
    );
  }

  Widget _buildProductList(List<Product> products) {
    final sessionService = context.read<SessionService>();
    final canCreateProduct = sessionService.hasPermission(PermissionKeys.canCreateProduct);
    
    if (products.isEmpty) {
      return const Center(child: Text('Aucun produit dans cette catégorie.'));
    }

    final isSmallScreen = MediaQuery.of(context).size.width < 420;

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
                    ? Colors.red.withValues(alpha: 0.2)
                    : AppTheme.emeraldGreen.withValues(alpha: 0.2),
                borderRadius: AppTheme.mediumRadius,
              ),
              child: Icon(
                isLowStock
                    ? FontAwesomeIcons.triangleExclamation
                    : FontAwesomeIcons.seedling,
                color: isLowStock ? Colors.red : AppTheme.emeraldGreen,
              ),
            ),
            title: Text(
              product.name,
              style: const TextStyle(fontWeight: FontWeight.w500),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(
              'Catégorie: ${product.category} • Quantité: ${product.quantity}',
              style: const TextStyle(fontSize: 12, color: Colors.grey),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: isSmallScreen
                ? PopupMenuButton<String>(
                    icon: const Icon(Icons.more_vert),
                    onSelected: (value) {
                      switch (value) {
                        case 'edit':
                          showModalBottomSheet(
                            context: context,
                            isScrollControlled: true,
                            builder: (context) =>
                                EditProductBottomSheet(product: product),
                          );
                          break;
                        case 'adjust':
                          showModalBottomSheet(
                            context: context,
                            isScrollControlled: true,
                            builder: (context) =>
                                StockAdjustmentBottomSheet(product: product),
                          );
                          break;
                        case 'history':
                          showModalBottomSheet(
                            context: context,
                            isScrollControlled: true,
                            builder: (context) =>
                                StockHistoryBottomSheet(product: product),
                          );
                          break;
                      }
                    },
                    itemBuilder: (context) => [
                      if (canCreateProduct)
                        const PopupMenuItem(
                          value: 'edit',
                          child: Text('Modifier'),
                        ),
                      const PopupMenuItem(
                        value: 'adjust',
                        child: Text('Ajuster stock'),
                      ),
                      const PopupMenuItem(
                        value: 'history',
                        child: Text('Historique'),
                      ),
                    ],
                  )
                : Row(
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
                      if (canCreateProduct) ...[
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
                      ],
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
                        icon: const Icon(
                          Icons.history,
                          color: AppTheme.goldenAccent,
                        ),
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

  Future<void> _printInventory(BuildContext context, String? storeId) async {
    if (storeId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Erreur: Magasin non défini'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final productService = context.read<ProductService>();
    final printService = context.read<PrintService>();

    try {
      // Afficher un indicateur de chargement
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const AlertDialog(
          content: Row(
            children: [
              CircularProgressIndicator(),
              SizedBox(width: 16),
              Text('Préparation de l\'inventaire...'),
            ],
          ),
        ),
      );

      // Récupérer tous les produits du magasin
      final products = await productService.getProductsForPrinting(storeId);

      // Fermer le dialogue de chargement
      if (!mounted) return;
      navigator.pop();

      if (products.isEmpty) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Aucun produit à imprimer'),
          ),
        );
        return;
      }

      // Imprimer l'inventaire
      await printService.printInventory(
        products: products,
        storeName: 'Magasin',
      );

      if (!mounted) return;
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Inventaire imprimé avec succès!'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      // Fermer le dialogue de chargement s'il est ouvert
      if (mounted) {
        navigator.pop();
        messenger.showSnackBar(
          SnackBar(
            content: Text('Erreur lors de l\'impression: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }

      debugPrint('❌ Erreur impression inventaire: $e');
    }
  }

  Widget _buildUnifiedList({
    required List<Product> products,
    required ProductsRepository allProductsRepo,
    required StoreService storeService,
    required StockMovementEngine stockEngine,
    required bool canTransfer,
    required String currentStoreId,
    required String createdBy,
  }) {
    if (!canTransfer) {
      return _buildProductList(products);
    }

    return _UnifiedTransferList(
      products: products,
      allProductsRepo: allProductsRepo,
      storeService: storeService,
      stockEngine: stockEngine,
      currentStoreId: currentStoreId,
      createdBy: createdBy,
      askQuantity: _askTransferQuantity,
    );
  }
}

class _UnifiedTransferList extends StatelessWidget {
  final List<Product> products;
  final ProductsRepository allProductsRepo;
  final StoreService storeService;
  final StockMovementEngine stockEngine;
  final String currentStoreId;
  final String createdBy;
  final Future<int?> Function(BuildContext context) askQuantity;

  const _UnifiedTransferList({
    required this.products,
    required this.allProductsRepo,
    required this.storeService,
    required this.stockEngine,
    required this.currentStoreId,
    required this.createdBy,
    required this.askQuantity,
  });

  @override
  Widget build(BuildContext context) {
    String formatTransferError(Object e, StackTrace st) {
      try {
        final boxedError = (e as dynamic).error;
        final boxedStack = (e as dynamic).stack;
        debugPrint('❌ Erreur transfert (boxed): $boxedError');
        debugPrint('❌ Stack transfert (boxed): $boxedStack');
        return boxedError?.toString() ?? e.toString();
      } catch (_) {
        debugPrint('❌ Erreur transfert: $e');
        debugPrint('❌ Stack transfert: $st');
        return e.toString();
      }
    }

    return StreamBuilder<List<Store>>(
      stream: storeService.watchStores(activeOnly: true),
      builder: (context, storesSnap) {
        final stores = storesSnap.data ?? const <Store>[];

        return StreamBuilder(
          stream: allProductsRepo.watch(),
          builder: (context, _) {
            return FutureBuilder<List<Product>>(
              future: allProductsRepo.getAll(),
              builder: (context, allSnap) {
                final all = allSnap.data ?? const <Product>[];
                final bySkuStore = <String, Map<String, Product>>{};
                for (final p in all) {
                  final sku = p.sku;
                  if (sku.isEmpty) continue;
                  bySkuStore.putIfAbsent(sku, () => <String, Product>{});
                  bySkuStore[sku]![p.storeId] = p;
                }

                return ListView.builder(
                  padding: const EdgeInsets.all(AppTheme.spacingL),
                  itemCount: products.length,
                  itemBuilder: (context, index) {
                    final product = products[index];
                    final sku = product.sku;
                    final otherStores = stores
                        .where((s) => s.id != currentStoreId)
                        .toList();

                    return Card(
                      child: ExpansionTile(
                        title: Text(product.name),
                        subtitle: Text(
                          'SKU: ${product.sku} • Quantité: ${product.quantity}',
                        ),
                        children: [
                          if (sku.isEmpty)
                            const Padding(
                              padding: EdgeInsets.all(AppTheme.spacingM),
                              child: Text('SKU manquant: transfert impossible.'),
                            )
                          else
                            ...otherStores.map((store) {
                              final qty =
                                  bySkuStore[sku]?[store.id]?.quantity ?? 0;
                              return ListTile(
                                title: Text(store.name),
                                subtitle: Text('Stock: $qty'),
                                trailing: ElevatedButton(
                                  onPressed: () async {
                                    final messenger = ScaffoldMessenger.of(context);
                                    final q = await askQuantity(context);
                                    if (q == null) return;
                                    try {
                                      await stockEngine.applyTransfer(
                                        sku: sku,
                                        fromStoreId: currentStoreId,
                                        toStoreId: store.id,
                                        quantity: q,
                                        createdBy: createdBy,
                                      );
                                      messenger.showSnackBar(
                                        const SnackBar(
                                          content: Text('Transfert initié avec succès'),
                                        ),
                                      );
                                    } catch (e, st) {
                                      final msg = formatTransferError(e, st);
                                      messenger.showSnackBar(
                                        SnackBar(
                                          content: Text('Erreur transfert: $msg'),
                                          backgroundColor: Colors.red,
                                        ),
                                      );
                                    }
                                  },
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppTheme.goldenAccent,
                                    foregroundColor: Colors.black,
                                  ),
                                  child: const Text('Initier Transfert'),
                                ),
                              );
                            }),
                        ],
                      ),
                    );
                  },
                );
              },
            );
          },
        );
      },
    );
  }
}

class _BossMatrixView extends StatelessWidget {
  final String searchQuery;
  final ProductsRepository productsRepo;
  final StoreService storeService;
  final StockMovementEngine stockEngine;
  final bool canTransfer;
  final String createdBy;
  final int lowStockThreshold;
  final int warnStockThreshold;
  final Color lowStockColor;
  final Color warnStockColor;

  const _BossMatrixView({
    required this.searchQuery,
    required this.productsRepo,
    required this.storeService,
    required this.stockEngine,
    required this.canTransfer,
    required this.createdBy,
    required this.lowStockThreshold,
    required this.warnStockThreshold,
    required this.lowStockColor,
    required this.warnStockColor,
  });

  @override
  Widget build(BuildContext context) {
    const double productColWidth = 280;
    const double storeColWidth = 140;
    const double totalColWidth = 110;

    return StreamBuilder<List<Store>>(
      stream: storeService.watchStores(activeOnly: true),
      builder: (context, storesSnap) {
        final stores = storesSnap.data ?? const <Store>[];

        return StreamBuilder(
          stream: productsRepo.watch(),
          builder: (context, _) {
            return FutureBuilder<List<Product>>(
              future: productsRepo.getAll(),
              builder: (context, allSnap) {
                final all = allSnap.data ?? const <Product>[];

                // group by sku
                final rows = <String, List<Product>>{};
                for (final p in all) {
                  if (p.sku.isEmpty) continue;
                  rows.putIfAbsent(p.sku, () => <Product>[]);
                  rows[p.sku]!.add(p);
                }

                var skuKeys = rows.keys.toList()..sort();
                if (searchQuery.isNotEmpty) {
                  final q = searchQuery.toLowerCase();
                  skuKeys = skuKeys.where((sku) {
                    final prods = rows[sku] ?? const <Product>[];
                    final anyName = prods.any((p) => p.name.toLowerCase().contains(q));
                    return sku.toLowerCase().contains(q) || anyName;
                  }).toList();
                }

                final source = _MatrixDataSource(
                  context: context,
                  skuKeys: skuKeys,
                  rows: rows,
                  stores: stores,
                  stockEngine: stockEngine,
                  canTransfer: canTransfer,
                  createdBy: createdBy,
                  lowStockThreshold: lowStockThreshold,
                  warnStockThreshold: warnStockThreshold,
                  lowStockColor: lowStockColor,
                  warnStockColor: warnStockColor,
                );

                return LayoutBuilder(
                  builder: (context, constraints) {
                    final minWidth = productColWidth + (stores.length * storeColWidth) + totalColWidth;
                    final viewportWidth = constraints.hasBoundedWidth
                        ? constraints.maxWidth
                        : MediaQuery.sizeOf(context).width;
                    final tableWidth = viewportWidth > minWidth
                        ? viewportWidth
                        : minWidth.toDouble();

                    return SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: SizedBox(
                        width: tableWidth,
                        height: constraints.maxHeight,
                        child: SingleChildScrollView(
                          child: PaginatedDataTable(
                            header: const Text('Stock global (tous magasins)'),
                            showFirstLastButtons: true,
                            dividerThickness: 0,
                            columnSpacing: 0,
                            horizontalMargin: 12,
                            rowsPerPage: 10,
                            columns: [
                              const DataColumn(
                                label: SizedBox(
                                  width: productColWidth,
                                  child: Align(
                                    alignment: Alignment.centerLeft,
                                    child: Text('Produit'),
                                  ),
                                ),
                              ),
                              ...stores.map(
                                (s) => DataColumn(
                                  label: SizedBox(
                                    width: storeColWidth,
                                    child: Center(
                                      child: Text(
                                        s.name,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ),
                                  numeric: true,
                                ),
                              ),
                              const DataColumn(
                                label: SizedBox(
                                  width: totalColWidth,
                                  child: Center(child: Text('Total')),
                                ),
                                numeric: true,
                              ),
                            ],
                            source: source,
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            );
          },
        );
      },
    );
  }
}

class _MatrixDataSource extends DataTableSource {
  final BuildContext context;
  final List<String> skuKeys;
  final Map<String, List<Product>> rows;
  final List<Store> stores;
  final StockMovementEngine stockEngine;
  final bool canTransfer;
  final String createdBy;
  final int lowStockThreshold;
  final int warnStockThreshold;
  final Color lowStockColor;
  final Color warnStockColor;

  _MatrixDataSource({
    required this.context,
    required this.skuKeys,
    required this.rows,
    required this.stores,
    required this.stockEngine,
    required this.canTransfer,
    required this.createdBy,
    required this.lowStockThreshold,
    required this.warnStockThreshold,
    required this.lowStockColor,
    required this.warnStockColor,
  });

  String _formatTransferError(Object e, StackTrace st) {
    try {
      final boxedError = (e as dynamic).error;
      final boxedStack = (e as dynamic).stack;
      debugPrint('❌ Erreur transfert (boxed): $boxedError');
      debugPrint('❌ Stack transfert (boxed): $boxedStack');
      return boxedError?.toString() ?? e.toString();
    } catch (_) {
      debugPrint('❌ Erreur transfert: $e');
      debugPrint('❌ Stack transfert: $st');
      return e.toString();
    }
  }

  TextStyle _qtyStyle(int qty, {bool isTotal = false}) {
    if (qty <= lowStockThreshold) {
      return TextStyle(
        color: lowStockColor,
        fontWeight: isTotal ? FontWeight.w700 : FontWeight.w600,
      );
    }
    if (qty <= warnStockThreshold) {
      return TextStyle(
        color: warnStockColor,
        fontWeight: isTotal ? FontWeight.w700 : FontWeight.w600,
      );
    }
    return TextStyle(
      fontWeight: isTotal ? FontWeight.w700 : FontWeight.w500,
    );
  }

  Future<void> _openTransferDialog({
    required String sku,
    required String fromStoreId,
  }) async {
    if (!canTransfer) return;
    if (sku.trim().isEmpty) return;

    final messenger = ScaffoldMessenger.of(context);

    final otherStores = stores.where((s) => s.id != fromStoreId).toList();
    if (otherStores.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Aucun magasin destination disponible')),
      );
      return;
    }

    final qtyCtrl = TextEditingController();
    String? toStoreId = otherStores.first.id;

    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Transfert de stock'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: toStoreId,
                decoration: const InputDecoration(
                  labelText: 'Magasin destination',
                  border: OutlineInputBorder(),
                ),
                items: otherStores
                    .map(
                      (s) => DropdownMenuItem<String>(
                        value: s.id,
                        child: Text(s.name),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  toStoreId = v;
                },
              ),
              const SizedBox(height: AppTheme.spacingM),
              TextField(
                controller: qtyCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Quantité',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Annuler'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.goldenAccent,
                foregroundColor: Colors.black,
              ),
              child: const Text('Initier Transfert'),
            ),
          ],
        );
      },
    );

    if (ok != true) return;

    final qty = int.tryParse(qtyCtrl.text.trim());
    if (qty == null || qty <= 0) return;
    if (toStoreId == null || toStoreId!.trim().isEmpty) return;

    try {
      await stockEngine.applyTransfer(
        sku: sku,
        fromStoreId: fromStoreId,
        toStoreId: toStoreId!,
        quantity: qty,
        createdBy: createdBy,
      );
      messenger.showSnackBar(
        const SnackBar(content: Text('Transfert initié avec succès')),
      );
    } catch (e, st) {
      final msg = _formatTransferError(e, st);
      messenger.showSnackBar(
        SnackBar(
          content: Text('Erreur transfert: $msg'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  DataRow? getRow(int index) {
    if (index < 0 || index >= skuKeys.length) return null;
    final sku = skuKeys[index];
    final products = rows[sku] ?? const <Product>[];

    final productName = products.isNotEmpty ? products.first.name : '';
    final byStore = <String, int>{};
    for (final p in products) {
      byStore[p.storeId] = (byStore[p.storeId] ?? 0) + p.quantity;
    }
    final total = byStore.values.fold<int>(0, (a, b) => a + b);

    return DataRow.byIndex(
      index: index,
      cells: [
        DataCell(
          SizedBox(
            width: 280,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  productName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                Text(
                  sku,
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ],
            ),
          ),
        ),
        ...stores.map(
          (s) => DataCell(
            SizedBox(
              width: 140,
              child: Center(
                child: Text(
                  '${byStore[s.id] ?? 0}',
                  style: _qtyStyle(byStore[s.id] ?? 0),
                ),
              ),
            ),
            onTap: canTransfer
                ? () => _openTransferDialog(sku: sku, fromStoreId: s.id)
                : null,
          ),
        ),
        DataCell(
          Container(
            width: 110,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(
              color: AppTheme.goldenAccent.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '$total',
              style: _qtyStyle(total, isTotal: true),
            ),
          ),
        ),
      ],
    );
  }

  @override
  bool get isRowCountApproximate => false;

  @override
  int get rowCount => skuKeys.length;

  @override
  int get selectedRowCount => 0;
}
