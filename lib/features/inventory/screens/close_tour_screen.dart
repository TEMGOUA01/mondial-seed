import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/services/session_service.dart';
import '../services/embedded_stock_service.dart';
import '../models/embedded_stock.dart';

class CloseTourScreen extends StatefulWidget {
  const CloseTourScreen({super.key});

  @override
  State<CloseTourScreen> createState() => _CloseTourScreenState();
}

class _CloseTourScreenState extends State<CloseTourScreen> {
  final Map<String, int> _returnedQuantities = {};
  bool _isLoading = false;
  String? _errorMessage;
  String? _notes;
  List<EmbeddedStock>? _activeStocks;

  @override
  void initState() {
    super.initState();
    _loadActiveStocks();
  }

  Future<void> _loadActiveStocks() async {
    try {
      final embeddedStockService = context.read<EmbeddedStockService>();
      final userId = context.read<SessionService>().currentUserId;

      if (userId != null) {
        _activeStocks = await embeddedStockService.embeddedStockRepo.getActiveByUser(userId);
        setState(() {});
      }
    } catch (e) {
      setState(() {
        _errorMessage = 'Erreur chargement stock: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Clôturer la Tournée'),
        backgroundColor: Theme.of(context).primaryColor,
        foregroundColor: Colors.white,
      ),
      body: _activeStocks == null
          ? const Center(child: CircularProgressIndicator())
          : _buildContent(),
    );
  }

  Widget _buildContent() {
    if (_activeStocks!.isEmpty) {
      return const Center(
        child: Text('Aucun stock embarqué actif trouvé'),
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

        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Balance de la tournée',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Saisissez les quantités ramenées pour chaque produit.',
                  style: TextStyle(color: Colors.grey),
                ),
                const SizedBox(height: 24),

                ..._activeStocks!.map((stock) => _buildProductBalance(stock)),

                const SizedBox(height: 24),
                _buildSummary(),

                const SizedBox(height: 24),
                const Text(
                  'Notes (optionnel)',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                TextField(
                  maxLines: 3,
                  decoration: const InputDecoration(
                    hintText: 'Commentaires sur la tournée...',
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (value) => _notes = value,
                ),
              ],
            ),
          ),
        ),

        Container(
          padding: const EdgeInsets.all(16),
          color: Colors.grey[100],
          child: SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _isLoading ? null : _confirmClosure,
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
                backgroundColor: Theme.of(context).primaryColor,
              ),
              child: _isLoading
                  ? const CircularProgressIndicator(color: Colors.white)
                  : const Text(
                      'Clôturer la Tournée',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildProductBalance(EmbeddedStock stock) {
    final returnedQty = _returnedQuantities[stock.productId] ?? 0;
    final theoreticalRemaining = stock.loadedQty - stock.soldQty;
    final loss = theoreticalRemaining - returnedQty;

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              stock.productName,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),

            // Statistiques
            Row(
              children: [
                Expanded(
                  child: _buildStatCard('Chargé', stock.loadedQty.toString()),
                ),
                Expanded(
                  child: _buildStatCard('Vendu', stock.soldQty.toString()),
                ),
                Expanded(
                  child: _buildStatCard('Restant', stock.currentQty.toString()),
                ),
              ],
            ),

            const SizedBox(height: 16),
            const Divider(),

            // Calcul théorique
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.blue.shade50,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                children: [
                  const Text(
                    'Calcul théorique',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Restant théorique: ${stock.loadedQty} - ${stock.soldQty} = $theoreticalRemaining',
                    style: const TextStyle(fontSize: 14),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // Saisie quantité ramenée
            Row(
              children: [
                const Text('Quantité ramenée:'),
                const SizedBox(width: 12),
                Expanded(
                  child: Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.remove),
                        onPressed: returnedQty > 0
                            ? () => _updateReturnedQuantity(stock.productId, returnedQty - 1)
                            : null,
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          border: Border.all(color: Colors.grey),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          '$returnedQty',
                          style: const TextStyle(fontSize: 16),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.add),
                        onPressed: () => _updateReturnedQuantity(stock.productId, returnedQty + 1),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            // Alerte de perte
            if (loss > 0) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.orange.shade100,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.warning, color: Colors.orange),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Perte détectée: $loss unité(s)',
                        style: const TextStyle(color: Colors.orange, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildStatCard(String label, String value) {
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        child: Column(
          children: [
            Text(
              value,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            Text(
              label,
              style: TextStyle(fontSize: 12, color: Colors.grey[600]),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummary() {
    int totalLoaded = 0;
    int totalSold = 0;
    int totalReturned = 0;
    int totalLoss = 0;

    for (final stock in _activeStocks!) {
      final returnedQty = _returnedQuantities[stock.productId] ?? 0;
      final theoreticalRemaining = stock.loadedQty - stock.soldQty;
      final loss = theoreticalRemaining - returnedQty;

      totalLoaded += stock.loadedQty;
      totalSold += stock.soldQty;
      totalReturned += returnedQty;
      totalLoss += loss > 0 ? loss : 0;
    }

    return Card(
      color: Colors.green.shade50,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Résumé de la tournée',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: _buildSummaryItem('Total chargé', totalLoaded.toString())),
                Expanded(child: _buildSummaryItem('Total vendu', totalSold.toString())),
                Expanded(child: _buildSummaryItem('Total ramené', totalReturned.toString())),
              ],
            ),
            if (totalLoss > 0) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.red.shade100,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.error, color: Colors.red),
                    const SizedBox(width: 8),
                    Text(
                      'Pertes totales: $totalLoss unité(s)',
                      style: const TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryItem(String label, String value) {
    return Column(
      children: [
        Text(
          value,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
        ),
        Text(
          label,
          style: TextStyle(fontSize: 12, color: Colors.grey[600]),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  void _updateReturnedQuantity(String productId, int quantity) {
    setState(() {
      if (quantity >= 0) {
        _returnedQuantities[productId] = quantity;
      }
    });
  }

  Future<void> _confirmClosure() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirmer la clôture'),
        content: const Text(
          'Cette action va:\n\n'
          '• Clôturer définitivement la tournée\n'
          '• Réintégrer les quantités ramenées au stock général\n'
          '• Calculer les pertes/vols\n\n'
          'Cette action est irréversible.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Clôturer'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await _performClosure();
    }
  }

  Future<void> _performClosure() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final messenger = ScaffoldMessenger.of(context);
      final navigator = Navigator.of(context);
      final embeddedStockService = context.read<EmbeddedStockService>();
      final results = await embeddedStockService.closeTour(_returnedQuantities, notes: _notes);

      if (!mounted) return;

      // Afficher le résumé détaillé
      await _showClosureResults(results);
      if (!mounted) return;

      messenger.showSnackBar(
        const SnackBar(
          content: Text('Tournée clôturée avec succès !'),
          backgroundColor: Colors.green,
        ),
      );

      // Retour à l'écran précédent
      navigator.pop();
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

  Future<void> _showClosureResults(Map<String, dynamic> results) async {
    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Résultats de la clôture'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('📊 Total produits: ${results['summary']['totalProducts']}'),
              Text('📦 Total ramené: ${results['summary']['totalReturned']}'),
              Text('💸 Total perdu: ${results['summary']['totalLost']}'),

              const SizedBox(height: 16),
              const Text('Détail par produit:', style: TextStyle(fontWeight: FontWeight.bold)),

              ...results.entries.where((e) => e.key != 'summary').map((entry) {
                final product = entry.value;
                return Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    '${entry.key}:\n'
                    '  • Chargé: ${product['loaded']}\n'
                    '  • Vendu: ${product['sold']}\n'
                    '  • Ramené: ${product['returned']}\n'
                    '  • Perdu: ${product['lost']}',
                    style: const TextStyle(fontSize: 12),
                  ),
                );
              }),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }
}


