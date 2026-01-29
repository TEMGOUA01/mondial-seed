import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/services/session_service.dart';
import '../services/product_service.dart';
import '../services/embedded_stock_service.dart';
import '../models/product.dart';

class LoadStockScreen extends StatefulWidget {
  const LoadStockScreen({super.key});

  @override
  State<LoadStockScreen> createState() => _LoadStockScreenState();
}

class _LoadStockScreenState extends State<LoadStockScreen> {
  final Map<String, int> _selectedProducts = {};
  bool _isLoading = false;
  String? _errorMessage;

  EmbeddedStockService? _embeddedStockService;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    // Récupérer EmbeddedStockService depuis le contexte
    if (_embeddedStockService == null) {
      try {
        _embeddedStockService = context.read<EmbeddedStockService>();
        debugPrint('✅ LoadStockScreen: EmbeddedStockService récupéré avec succès');
      } catch (e) {
        debugPrint('❌ LoadStockScreen: Impossible de récupérer EmbeddedStockService: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final productService = context.read<ProductService>();
    final sessionService = context.read<SessionService>();

    // Debug: vérifier le storeId
    final storeId = sessionService.currentUserStoreId ?? '';
    debugPrint('🏪 LoadStockScreen: storeId récupéré: "$storeId" (longueur: ${storeId.length})');
    debugPrint('🏪 LoadStockScreen: userId: ${sessionService.currentUserId}');
    debugPrint('🏪 LoadStockScreen: session complète: ${sessionService.getCurrentUser()}');

    // Vérifier si l'utilisateur est connecté et a un storeId
    if (storeId.isEmpty) {
      debugPrint('❌ LoadStockScreen: storeId vide - utilisateur non connecté ou storeId non défini');
      return Scaffold(
        appBar: AppBar(
          title: const Text('Chargement Stock Embarqué'),
          backgroundColor: Theme.of(context).primaryColor,
          foregroundColor: Colors.white,
        ),
        body: const Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.warning, size: 64, color: Colors.orange),
              SizedBox(height: 16),
              Text(
                'Utilisateur non connecté',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 8),
              Text(
                'Veuillez vous connecter pour accéder au chargement de stock',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Chargement Stock Embarqué'),
        backgroundColor: Theme.of(context).primaryColor,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white),
            tooltip: 'Actualiser',
            onPressed: () {
              debugPrint('🔄 LoadStockScreen: Actualisation forcée');
              setState(() {
                // Forcer le rebuild du StreamBuilder
              });
            },
          ),
          if (_selectedProducts.isNotEmpty)
            TextButton(
              onPressed: _isLoading ? null : () => _confirmLoad(context),
              child: Text(
                'Charger (${_selectedProducts.length})',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
            ),
        ],
      ),
      body: StreamBuilder<List<Product>>(
        stream: productService.getProductsByStore(sessionService.currentUserStoreId ?? ''),
        initialData: const <Product>[],
        builder: (context, snapshot) {
          debugPrint('🔄 LoadStockScreen: StreamBuilder state: ${snapshot.connectionState}, hasData: ${snapshot.hasData}, data length: ${snapshot.data?.length ?? 0}');

          if (snapshot.hasError) {
            debugPrint('❌ LoadStockScreen: Erreur StreamBuilder: ${snapshot.error}');
            return Center(child: Text('Erreur: ${snapshot.error}'));
          }

          if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
            debugPrint('⏳ LoadStockScreen: En attente des données...');
            return const Center(child: CircularProgressIndicator());
          }

          // Si on a des données (même vides), afficher la liste
          final allProducts = snapshot.data ?? [];
          debugPrint('📦 LoadStockScreen: ${allProducts.length} produits disponibles');

          // Pour le chargement de stock embarqué, afficher tous les produits du magasin
          // (pas seulement ceux avec du stock, car on peut charger depuis le stock central)
          final products = allProducts;

          if (products.isEmpty) {
            final storeId = sessionService.currentUserStoreId ?? '';
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Aucun produit en local'),
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    onPressed: storeId.isEmpty
                        ? null
                        : () async {
                            try {
                              await productService.syncProductsOnce(storeId);
                            } catch (e) {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Erreur synchronisation: $e',
                                    ),
                                    backgroundColor: Colors.red,
                                  ),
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

          return Column(
            children: [
              if (_errorMessage != null)
                Container(
                  color: Colors.red.shade100,
                  padding: const EdgeInsets.all(8),
                  child: Row(
                    children: [
                      const Icon(Icons.error, color: Colors.red),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _errorMessage!,
                          style: const TextStyle(color: Colors.red),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, color: Colors.red),
                        onPressed: () => setState(() => _errorMessage = null),
                      ),
                    ],
                  ),
                ),

              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'Sélectionnez les produits à charger dans le stock embarqué',
                  style: Theme.of(context).textTheme.titleMedium,
                  textAlign: TextAlign.center,
                ),
              ),

              Expanded(
                child: ListView.builder(
                  itemCount: products.length,
                  itemBuilder: (context, index) {
                    final product = products[index];
                    final selectedQty = _selectedProducts[product.id] ?? 0;

                    return Card(
                      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        product.name,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 16,
                                        ),
                                      ),
                                      Text(
                                        'Stock disponible: ${product.quantity}',
                                        style: TextStyle(
                                          color: Colors.grey[600],
                                          fontSize: 14,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (selectedQty > 0)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: Theme.of(context).primaryColor,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Text(
                                      '$selectedQty',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                              ],
                            ),

                            if (selectedQty > 0) ...[
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  const Text('Quantité à charger:'),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Row(
                                      children: [
                                        IconButton(
                                          icon: const Icon(Icons.remove),
                                          onPressed: selectedQty > 1
                                              ? () => _updateQuantity(product.id, selectedQty - 1)
                                              : () => _removeProduct(product.id),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                          decoration: BoxDecoration(
                                            border: Border.all(color: Colors.grey),
                                            borderRadius: BorderRadius.circular(4),
                                          ),
                                          child: Text(
                                            '$selectedQty',
                                            style: const TextStyle(fontSize: 16),
                                          ),
                                        ),
                                        IconButton(
                                          icon: const Icon(Icons.add),
                                          onPressed: selectedQty < 100 // Limite à 100 unités max par chargement
                                              ? () => _updateQuantity(product.id, selectedQty + 1)
                                              : null,
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ] else
                              ElevatedButton(
                                onPressed: () => _addProduct(product),
                                child: const Text('Ajouter au chargement'),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),

              if (_selectedProducts.isNotEmpty) ...[
                Container(
                  padding: const EdgeInsets.all(16),
                  color: Colors.grey[100],
                  child: Column(
                    children: [
                      Text(
                        '${_selectedProducts.length} produit(s) sélectionné(s)',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: _isLoading ? null : () => _confirmLoad(context),
                          style: ElevatedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            backgroundColor: Theme.of(context).primaryColor,
                          ),
                          child: _isLoading
                              ? const CircularProgressIndicator(color: Colors.white)
                              : const Text(
                                  'Confirmer le chargement',
                                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  void _addProduct(Product product) {
    setState(() {
      _selectedProducts[product.id] = 1;
      _errorMessage = null;
    });
  }

  void _updateQuantity(String productId, int quantity) {
    setState(() {
      _selectedProducts[productId] = quantity;
    });
  }

  void _removeProduct(String productId) {
    setState(() {
      _selectedProducts.remove(productId);
    });
  }

  Future<void> _confirmLoad(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirmer le chargement'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${_selectedProducts.length} produit(s) à charger:'),
            const SizedBox(height: 8),
            ..._selectedProducts.entries.map((entry) {
              // Pour l'instant, utiliser l'ID du produit car getProductById n'existe pas
              return Text('• Produit ${entry.key}: ${entry.value} unités');
            }),
            const SizedBox(height: 16),
            const Text(
              '⚠️ Cette action va retirer ces produits du stock général.',
              style: TextStyle(color: Colors.orange, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: ElevatedButton.styleFrom(backgroundColor: Theme.of(context).primaryColor),
            child: const Text('Confirmer'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await _performLoad();
    }
  }

  Future<void> _performLoad() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      if (_embeddedStockService == null) {
        debugPrint('❌ LoadStockScreen: EmbeddedStockService non disponible');
        setState(() {
          _errorMessage = 'Service de stock embarqué non disponible. Veuillez redémarrer l\'application.';
        });
        return;
      }

      await _embeddedStockService!.loadStock(_selectedProducts);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Stock embarqué chargé avec succès !'),
            backgroundColor: Colors.green,
          ),
        );

        // Retour à l'écran précédent
        Navigator.of(context).pop();
      }
    } catch (e) {
      setState(() {
        _errorMessage = e.toString();
      });
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }
}
