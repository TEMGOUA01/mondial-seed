import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/feedback_utils.dart';
import '../inventory/models/product.dart';
import '../inventory/services/product_service.dart';
import '../../core/services/session_service.dart';
import 'services/pos_service.dart';
import 'models/cart_item.dart';
import '../../core/services/connectivity_service.dart';
import '../orders/services/order_service.dart';
import '../invoices/services/invoice_service.dart';
import '../inventory/services/stock_movement_engine.dart';

class PosScreen extends StatefulWidget {
  const PosScreen({super.key});

  @override
  State<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends State<PosScreen> {
  final TextEditingController _searchController = TextEditingController();
  bool _isInitialized = false;

  @override
  void initState() {
    super.initState();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    // Initialiser le PosService avec les dépendances une seule fois
    if (!_isInitialized) {
      final posService = Provider.of<PosService>(context, listen: false);
      posService.setDependencies(
        Provider.of<ConnectivityService>(context, listen: false),
        Provider.of<SessionService>(context, listen: false),
        Provider.of<OrderService>(context, listen: false),
        Provider.of<InvoiceService>(context, listen: false),
        Provider.of<StockMovementEngine>(context, listen: false),
        Provider.of<ProductService>(context, listen: false),
      );
      _isInitialized = true;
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
    if (storeId == null) {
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
        _buildSearchBar(),
        Expanded(
          child: Row(children: [Expanded(child: _buildProductsGrid())]),
        ),
        _buildCartSummary(),
      ],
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
      stream: context.watch<PosService>().productsStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(child: Text('Erreur: ${snapshot.error}'));
        }

        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final products = context.watch<PosService>().filterProducts(
          snapshot.data!,
        );

        if (products.isEmpty) {
          return const Center(child: Text('Aucun produit trouvé'));
        }

        return GridView.builder(
          padding: const EdgeInsets.all(AppTheme.spacingM),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 4,
            childAspectRatio: 0.8,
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
          final success = await context.read<PosService>().addToCart(product);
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
                final newQuantity =
                    int.tryParse(quantityController.text) ?? cartItem.quantity;
                if (newQuantity > 0) {
                  final success = await context
                      .read<PosService>()
                      .updateQuantity(cartItem.product.id, newQuantity);
                  if (success)
                    Navigator.of(context).pop();
                  else
                    FeedbackUtils.showErrorSnackBar(
                      context,
                      'Stock insuffisant pour ${cartItem.product.name}',
                    );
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
                color: AppTheme.emeraldGreen.withOpacity(0.1),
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
    final List<String> paymentMethods = [
      'Cash',
      'Carte Bancaire',
      'Retour',
      'Autre',
    ];

    return showDialog(
      context: context,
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
                        onSelected: (selected) {
                          if (selected)
                            setState(() => selectedPaymentMethod = method);
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: AppTheme.spacingL),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Annuler'),
                ),
                ElevatedButton(
                  onPressed: () async {
                    try {
                      final success = await posService.checkout(
                        paymentMethod: selectedPaymentMethod,
                      );
                      if (success && mounted) {
                        Navigator.of(context).pop();
                        FeedbackUtils.showSuccessSnackBar(
                          context,
                          'Vente enregistrée avec succès!',
                        );
                      }
                    } catch (e) {
                      if (mounted) {
                        // Utiliser une approche plus sûre pour éviter le crash Navigator
                        try {
                          Navigator.of(context).pop();
                        } catch (navError) {
                          debugPrint(
                            '⚠️ Erreur lors de la fermeture de la boîte de dialogue: $navError',
                          );
                        }
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Erreur lors de l\'encaissement: $e'),
                          ),
                        );
                      }
                    }
                  },
                  child: const Text('Valider & Terminer'),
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
