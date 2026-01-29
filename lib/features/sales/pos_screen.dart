import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/feedback_utils.dart';
import '../../core/services/print_service.dart';
import '../inventory/models/product.dart';
import '../inventory/services/product_service.dart';
import '../inventory/services/inventory_service.dart';
import '../../core/services/session_service.dart';
import 'services/pos_service.dart';
import 'models/cart_item.dart';
import '../../core/services/connectivity_service.dart';
import '../invoices/services/invoice_service.dart';
import '../inventory/services/stock_movement_engine.dart';
import '../debts/models/debt.dart';
import '../stores/models/store.dart';
import '../stores/services/store_service.dart';

class PosScreen extends StatefulWidget {
  const PosScreen({super.key});

  @override
  State<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends State<PosScreen> {
  final TextEditingController _searchController = TextEditingController();
  String? _initializedStoreId;

  bool _requireSaleStoreSelected() {
    final session = context.read<SessionService>();
    if (!session.canViewGlobalStock) return true;

    final saleStoreId = context.read<PosService>().saleStoreId;
    if (saleStoreId != null && saleStoreId.isNotEmpty) return true;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Choisissez un magasin de vente')),
    );
    return false;
  }

  @override
  void initState() {
    super.initState();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    final storeId = Provider.of<SessionService>(context, listen: false)
        .currentUserStoreId;

    // Important: le storeId peut arriver après le premier build.
    // On (ré)initialise dès que le storeId devient disponible ou change.
    if (storeId != null && storeId.isNotEmpty && storeId != _initializedStoreId) {
      final posService = Provider.of<PosService>(context, listen: false);
      final storeService = Provider.of<StoreService>(context, listen: false);
      posService.setDependencies(
        Provider.of<ConnectivityService>(context, listen: false),
        Provider.of<SessionService>(context, listen: false),
        Provider.of<InvoiceService>(context, listen: false),
        Provider.of<StockMovementEngine>(context, listen: false),
        Provider.of<ProductService>(context, listen: false),
        Provider.of<InventoryService>(context, listen: false),
      );

      final session = Provider.of<SessionService>(context, listen: false);
      if (session.canViewGlobalStock) {
        Future.microtask(() async {
          try {
            await storeService.syncStoresOnce();
          } catch (_) {
            // ignore
          }
        });
      }
      _initializedStoreId = storeId;
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final storeId = context.read<SessionService>().currentUserStoreId;

    // Vérifier si storeId est disponible
    if (storeId == null || storeId.isEmpty) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Point de Vente'),
          backgroundColor: AppTheme.emeraldGreen,
          foregroundColor: Colors.white,
        ),
        body: const Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.store, size: 64, color: Colors.grey),
              SizedBox(height: 16),
              Text(
                'Magasin non défini',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w500),
              ),
              SizedBox(height: 8),
              Text(
                'Veuillez vous reconnecter pour accéder au point de vente',
                style: TextStyle(color: Colors.grey),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Point de Vente'),
        backgroundColor: AppTheme.emeraldGreen,
        foregroundColor: Colors.white,
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          // Desktop layout
          if (constraints.maxWidth > 800) {
            return _buildDesktopLayout();
          }
          // Mobile layout
          return _buildMobileLayout();
        },
      ),
    );
  }

  Widget _buildDesktopLayout() {
    return Row(
      children: [
        // Produits disponibles (gauche)
        Expanded(
          flex: 2,
          child: Column(
            children: [
              _buildSaleStoreSelector(),
              _buildSearchBar(),
              Expanded(child: _buildProductsGrid()),
            ],
          ),
        ),
        // Séparateur vertical
        Container(width: 1, color: Colors.grey.shade300),
        // Panier (droite)
        Expanded(flex: 1, child: _buildCartPanel()),
      ],
    );
  }

  Widget _buildMobileLayout() {
    return Column(
      children: [
        _buildSaleStoreSelector(),
        _buildSearchBar(),
        Expanded(
          child: Row(children: [Expanded(child: _buildProductsGrid())]),
        ),
        _buildCartSummary(),
      ],
    );
  }

  Widget _buildSaleStoreSelector() {
    final session = context.watch<SessionService>();
    if (!session.canViewGlobalStock) {
      return const SizedBox.shrink();
    }

    final selectedId = context.watch<PosService>().saleStoreId;
    final storeService = context.read<StoreService>();

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppTheme.spacingL,
        AppTheme.spacingL,
        AppTheme.spacingL,
        0,
      ),
      child: StreamBuilder<List<Store>>(
        stream: storeService.watchStores(activeOnly: false),
        initialData: const <Store>[],
        builder: (context, snapshot) {
          final stores = snapshot.data ?? const <Store>[];
          final items = stores
              .map(
                (s) => DropdownMenuItem<String>(
                  value: s.id,
                  child: Text(s.isActive ? s.name : '${s.name} (inactif)'),
                ),
              )
              .toList();

          final canUseSelected = items.any((e) => e.value == selectedId);

          return DropdownButtonFormField<String>(
            initialValue:
                (selectedId != null && selectedId.isNotEmpty && canUseSelected)
                    ? selectedId
                    : null,
            decoration: const InputDecoration(
              labelText: 'Magasin de vente',
              border: OutlineInputBorder(),
            ),
            items: items,
            onChanged: (v) {
              context.read<PosService>().setSaleStoreId(v);
            },
          );
        },
      ),
    );
  }

  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.all(AppTheme.spacingL),
      child: TextField(
        controller: _searchController,
        decoration: InputDecoration(
          hintText: 'Rechercher un produit...',
          prefixIcon: const Icon(Icons.search),
          border: OutlineInputBorder(borderRadius: AppTheme.mediumRadius),
          filled: true,
          fillColor: Colors.grey.shade50,
        ),
        onChanged: (value) {
          context.read<PosService>().updateSearchQuery(value);
        },
      ),
    );
  }

  Widget _buildProductsGrid() {
    return StreamBuilder<List<Product>>(
      stream: context.watch<PosService>().productsStream ??
          Stream.value(const <Product>[]),
      initialData: const <Product>[],
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(child: Text('Erreur: ${snapshot.error}'));
        }

        final products = context.watch<PosService>().filterProducts(
          snapshot.data ?? const <Product>[],
        );

        if (products.isEmpty) {
          final session = context.read<SessionService>();
          final storeId = session.canViewGlobalStock
              ? context.read<PosService>().saleStoreId
              : session.currentUserStoreId;
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Aucun produit en local'),
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  onPressed: storeId == null
                      ? null
                      : () async {
                          try {
                            await context
                                .read<ProductService>()
                                .syncProductsOnce(storeId);
                          } catch (e) {
                            if (context.mounted) {
                              FeedbackUtils.showErrorSnackBar(
                                context,
                                'Erreur synchronisation: $e',
                              );
                            }
                          }
                        },
                  icon: const Icon(Icons.sync),
                  label: const Text('Synchroniser'),
                ),
              ],
            ),
          );
        }

        final width = MediaQuery.of(context).size.width;
        final crossAxisCount = width < 600 ? 2 : 4;
        final childAspectRatio = width < 600 ? 0.78 : 0.8;

        return GridView.builder(
          padding: const EdgeInsets.all(AppTheme.spacingM),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            childAspectRatio: childAspectRatio,
            crossAxisSpacing: AppTheme.spacingM,
            mainAxisSpacing: AppTheme.spacingM,
          ),
          itemCount: products.length,
          itemBuilder: (context, index) {
            final product = products[index];
            return _buildProductCard(product);
          },
        );
      },
    );
  }

  Widget _buildProductCard(Product product) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: AppTheme.mediumRadius),
      child: InkWell(
        onTap: () async {
          if (!_requireSaleStoreSelected()) return;
          final success = await context.read<PosService>().addToCart(product);
          if (!mounted) return;
          if (!success) {
            FeedbackUtils.showErrorSnackBar(
              context,
              'Stock insuffisant pour ${product.name}',
            );
          }
        },
        borderRadius: AppTheme.mediumRadius,
        child: Padding(
          padding: const EdgeInsets.all(AppTheme.spacingM),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.inventory_2, size: 40, color: AppTheme.emeraldGreen),
              const SizedBox(height: AppTheme.spacingS),
              Text(
                product.name,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: AppTheme.spacingS),
              Text(
                '${product.price.toStringAsFixed(0)} CFA',
                style: const TextStyle(
                  color: AppTheme.emeraldGreen,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: AppTheme.spacingS),
              Text(
                'Stock: ${product.quantity}',
                style: TextStyle(
                  fontSize: 12,
                  color: product.quantity < 20 ? Colors.red : Colors.grey,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCartPanel() {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(AppTheme.spacingL),
          color: Colors.grey.shade50,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Panier',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              Consumer<PosService>(
                builder: (context, posService, child) {
                  return Text(
                    '${posService.itemCount} article${posService.itemCount > 1 ? 's' : ''}',
                    style: const TextStyle(color: Colors.grey),
                  );
                },
              ),
            ],
          ),
        ),
        Expanded(
          child: Consumer<PosService>(
            builder: (context, posService, child) {
              if (posService.cartItems.isEmpty) {
                return const Center(child: Text('Panier vide'));
              }

              return ListView.builder(
                itemCount: posService.cartItems.length,
                itemBuilder: (context, index) {
                  final cartItem = posService.cartItems[index];
                  return _buildCartItem(cartItem);
                },
              );
            },
          ),
        ),
        _buildCartSummary(),
      ],
    );
  }

  Future<void> _showQuantityDialog(
    BuildContext context,
    CartItem cartItem,
  ) async {
    final TextEditingController quantityController = TextEditingController(
      text: cartItem.quantity.toString(),
    );

    return showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text('Quantité pour ${cartItem.product.name}'),
          content: TextField(
            controller: quantityController,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Quantité',
              hintText: 'Entrez la quantité souhaitée',
            ),
            autofocus: true,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Annuler'),
            ),
            ElevatedButton(
              onPressed: () async {
                final navigator = Navigator.of(context);
                final newQuantity =
                    int.tryParse(quantityController.text) ?? cartItem.quantity;
                if (newQuantity > 0) {
                  final success = await context
                      .read<PosService>()
                      .updateQuantity(cartItem.product.id, newQuantity);
                  if (!context.mounted) return;
                  if (success) {
                    navigator.pop();
                  } else {
                    FeedbackUtils.showErrorSnackBar(
                      context,
                      'Stock insuffisant pour ${cartItem.product.name}',
                    );
                  }
                }
              },
              child: const Text('Valider'),
            ),
          ],
        );
      },
    );
  }

  Widget _buildCartItem(CartItem cartItem) {
    return Container(
      margin: const EdgeInsets.all(AppTheme.spacingS),
      padding: const EdgeInsets.all(AppTheme.spacingM),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: AppTheme.mediumRadius,
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  cartItem.product.name,
                  style: const TextStyle(fontWeight: FontWeight.w500),
                ),
                Text(
                  '${cartItem.product.price.toStringAsFixed(0)} CFA',
                  style: const TextStyle(color: Colors.grey, fontSize: 12),
                ),
              ],
            ),
          ),
          InkWell(
            onTap: () => _showQuantityDialog(context, cartItem),
            borderRadius: BorderRadius.circular(4),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                border: Border.all(color: AppTheme.emeraldGreen),
                borderRadius: BorderRadius.circular(4),
                color: AppTheme.emeraldGreen.withValues(alpha: 0.1),
              ),
              child: Text(
                '${cartItem.quantity}',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: AppTheme.emeraldGreen,
                ),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.delete, color: Colors.red),
            onPressed: () =>
                context.read<PosService>().removeFromCart(cartItem.product.id),
          ),
        ],
      ),
    );
  }

  Future<void> _showPaymentDialog(
    BuildContext context,
    PosService posService,
  ) async {
    String selectedPaymentMethod = 'Cash';
    bool isLoading = false;
    final clientNameCtrl = TextEditingController();
    ClientType clientType = ClientType.divers;
    final List<String> paymentMethods = [
      'Cash',
      'Carte Bancaire',
      'Retour',
      'Autre',
    ];

    return showDialog(
      context: context,
      barrierDismissible: !isLoading, // Empêcher la fermeture pendant le chargement
      builder: (BuildContext context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: const Text('Encaissement'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Total: ${posService.total.toStringAsFixed(0)} CFA',
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.emeraldGreen,
                    ),
                  ),
                  const SizedBox(height: AppTheme.spacingL),
                  const Text(
                    'Mode de paiement:',
                    style: TextStyle(fontWeight: FontWeight.w500),
                  ),
                  const SizedBox(height: AppTheme.spacingM),
                  Wrap(
                    spacing: 8,
                    children: paymentMethods.map((method) {
                      IconData icon;
                      switch (method) {
                        case 'Cash':
                          icon = Icons.money;
                          break;
                        case 'Carte Bancaire':
                          icon = Icons.credit_card;
                          break;
                        case 'Retour':
                          icon = Icons.undo;
                          break;
                        case 'Autre':
                          icon = Icons.more_horiz;
                          break;
                        default:
                          icon = Icons.payment;
                      }
                      return ChoiceChip(
                        label: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(icon, size: 16),
                            const SizedBox(width: 4),
                            Text(method),
                          ],
                        ),
                        selected: selectedPaymentMethod == method,
                        onSelected: isLoading ? null : (selected) {
                          if (selected) {
                            setState(() => selectedPaymentMethod = method);
                          }
                        },
                      );
                    }).toList(),
                  ),
                  if (isLoading) ...[
                    const SizedBox(height: AppTheme.spacingL),
                    const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        CircularProgressIndicator(),
                        SizedBox(width: 12),
                        Text('Traitement en cours...'),
                      ],
                    ),
                  ],
                  const SizedBox(height: AppTheme.spacingL),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: isLoading ? null : () => Navigator.of(context).pop(),
                  child: const Text('Annuler'),
                ),
                OutlinedButton.icon(
                  onPressed: isLoading
                      ? null
                      : () async {
                          if (!_requireSaleStoreSelected()) return;
                          // Formulaire dette obligatoire
                          final ok = await showDialog<bool>(
                            context: context,
                            builder: (ctx) {
                              return StatefulBuilder(
                                builder: (ctx, setInner) {
                                  return AlertDialog(
                                    title: const Text('Créer une dette'),
                                    content: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        TextField(
                                          controller: clientNameCtrl,
                                          decoration: const InputDecoration(
                                            labelText: 'Nom du client',
                                          ),
                                        ),
                                        const SizedBox(height: AppTheme.spacingM),
                                        DropdownButtonFormField<ClientType>(
                                          initialValue: clientType,
                                          decoration: const InputDecoration(
                                            labelText: 'Type client',
                                          ),
                                          items: ClientType.values
                                              .map(
                                                (t) => DropdownMenuItem(
                                                  value: t,
                                                  child: Text(t.name),
                                                ),
                                              )
                                              .toList(),
                                          onChanged: (v) {
                                            if (v == null) return;
                                            setInner(() => clientType = v);
                                          },
                                        ),
                                      ],
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () => Navigator.of(ctx).pop(false),
                                        child: const Text('Annuler'),
                                      ),
                                      ElevatedButton(
                                        onPressed: () {
                                          final name = clientNameCtrl.text.trim();
                                          if (name.isEmpty) {
                                            return;
                                          }
                                          Navigator.of(ctx).pop(true);
                                        },
                                        child: const Text('Confirmer'),
                                      ),
                                    ],
                                  );
                                },
                              );
                            },
                          );

                          if (ok != true) return;

                          if (!context.mounted) return;

                          setState(() => isLoading = true);
                          final navigator = Navigator.of(context);
                          final messenger = ScaffoldMessenger.of(context);
                          try {
                            final success = await posService.checkoutAsDebt(
                              clientName: clientNameCtrl.text.trim(),
                              clientType: clientType.name,
                              paymentMethod: selectedPaymentMethod,
                            );
                            if (!context.mounted) return;
                            if (success) {
                              navigator.pop();
                              messenger.showSnackBar(
                                const SnackBar(
                                  content: Text('Dette créée avec succès!'),
                                  backgroundColor: Colors.green,
                                ),
                              );
                            }
                          } catch (e) {
                            if (!context.mounted) return;
                            messenger.showSnackBar(
                              SnackBar(
                                content: Text('Erreur création dette: $e'),
                              ),
                            );
                          } finally {
                            if (mounted) {
                              setState(() => isLoading = false);
                            }
                          }
                        },
                  icon: const Icon(Icons.timer),
                  label: const Text('Mettre en dette'),
                ),
                ElevatedButton.icon(
                  onPressed: isLoading ? null : () async {
                    if (!_requireSaleStoreSelected()) return;
                    setState(() => isLoading = true);
                    final navigator = Navigator.of(context);
                    final messenger = ScaffoldMessenger.of(context);
                    try {
                      final success = await posService.checkout(
                        paymentMethod: selectedPaymentMethod,
                      );
                      if (!mounted) return;
                      if (success) {
                        navigator.pop();
                        messenger.showSnackBar(
                          const SnackBar(
                            content: Text('Vente enregistrée avec succès!'),
                            backgroundColor: Colors.green,
                          ),
                        );
                      }
                    } catch (e) {
                      if (!mounted) return;
                      try {
                        navigator.pop();
                      } catch (navError) {
                        debugPrint(
                          '⚠️ Erreur lors de la fermeture de la boîte de dialogue: $navError',
                        );
                      }
                      messenger.showSnackBar(
                        SnackBar(
                          content: Text('Erreur lors de l\'encaissement: $e'),
                        ),
                      );
                    } finally {
                      if (mounted) {
                        setState(() => isLoading = false);
                      }
                    }
                  },
                  icon: isLoading
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                          ),
                        )
                      : const Icon(Icons.check),
                  label: const Text('Valider & Terminer'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: isLoading ? Colors.grey : null,
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: isLoading ? null : () async {
                    if (!_requireSaleStoreSelected()) return;
                    setState(() => isLoading = true);
                    final navigator = Navigator.of(context);
                    final messenger = ScaffoldMessenger.of(context);
                    final printService = context.read<PrintService>();
                    try {
                      final success = await posService.checkout(
                        paymentMethod: selectedPaymentMethod,
                      );
                      if (!mounted) return;
                      if (success) {
                        navigator.pop();

                        // Imprimer la facture
                        try {
                          final paidAmount = posService.total; // Pour l'instant, on considère que le paiement est exact
                          await printService.printInvoice(
                            invoiceId: 'POS_${DateTime.now().millisecondsSinceEpoch}',
                            items: posService.cartItems,
                            total: posService.total,
                            paidAmount: paidAmount,
                            changeAmount: 0, // Pas de monnaie
                            customerName: 'Client',
                            date: DateTime.now(),
                          );

                          if (!mounted) return;
                          messenger.showSnackBar(
                            const SnackBar(
                              content: Text('Vente enregistrée et facture imprimée!'),
                              backgroundColor: Colors.green,
                            ),
                          );
                        } catch (printError) {
                          debugPrint('❌ Erreur impression: $printError');
                          if (!mounted) return;
                          messenger.showSnackBar(
                            const SnackBar(
                              content: Text('Vente enregistrée mais erreur d\'impression'),
                              backgroundColor: Colors.red,
                            ),
                          );
                        }
                      }
                    } catch (e) {
                      if (!mounted) return;
                      try {
                        navigator.pop();
                      } catch (navError) {
                        debugPrint(
                          '⚠️ Erreur lors de la fermeture de la boîte de dialogue: $navError',
                        );
                      }
                      messenger.showSnackBar(
                        SnackBar(
                          content: Text('Erreur lors de l\'encaissement: $e'),
                        ),
                      );
                    } finally {
                      if (mounted) {
                        setState(() => isLoading = false);
                      }
                    }
                  },
                  icon: const Icon(Icons.print),
                  label: const Text('Imprimer'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: isLoading ? Colors.grey : null,
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildCartSummary() {
    return Container(
      padding: const EdgeInsets.all(AppTheme.spacingL),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Colors.grey.shade200)),
      ),
      child: Column(
        children: [
          Consumer<PosService>(
            builder: (context, posService, child) {
              return Text(
                'Total: ${posService.total.toStringAsFixed(0)} CFA',
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.emeraldGreen,
                ),
              );
            },
          ),
          const SizedBox(height: AppTheme.spacingM),
          SizedBox(
            width: double.infinity,
            child: Consumer<PosService>(
              builder: (context, posService, child) {
                return ElevatedButton(
                  onPressed: posService.cartItems.isEmpty
                      ? null
                      : () => _showPaymentDialog(context, posService),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.goldenAccent,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  child: const Text('Encaisser'),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
