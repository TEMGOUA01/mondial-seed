import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../../core/theme/app_theme.dart';
import '../models/product.dart';
import '../models/stock_movement.dart';
import '../../inventory/services/product_service.dart';

class StockHistoryBottomSheet extends StatelessWidget {
  final Product product;

  const StockHistoryBottomSheet({
    super.key,
    required this.product,
  });

  @override
  Widget build(BuildContext context) {
    final productService = context.read<ProductService>(); // Injecté via Provider
    return DraggableScrollableSheet(
      initialChildSize: 0.7,
      minChildSize: 0.4,
      maxChildSize: 0.9,
      expand: false,
      builder: (BuildContext context, ScrollController scrollController) {
        return Container(
          padding: const EdgeInsets.all(AppTheme.spacingL),
          decoration: BoxDecoration(
            color: Theme.of(context).canvasColor,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(12)), // Correction ici
          ),
          child: Column(
            children: [
              Text(
                'Historique de stock: ${product.name}',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: AppTheme.spacingL),
              Expanded(
                child: StreamBuilder<List<StockMovement>>(
                  stream: productService.getStockMovementsByProduct(product.id),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (snapshot.hasError) {
                      return Center(child: Text('Erreur: ${snapshot.error}'));
                    }
                    if (!snapshot.hasData || snapshot.data!.isEmpty) {
                      return const Center(child: Text('Aucun mouvement de stock.'));
                    }

                    final movements = snapshot.data!;

                    return ListView.builder(
                      controller: scrollController,
                      itemCount: movements.length,
                      itemBuilder: (context, index) {
                        final movement = movements[index];
                        final String formattedDate = DateFormat('dd/MM/yyyy HH:mm').format(movement.createdAt);
                        String typeText;
                        Color typeColor;
                        IconData typeIcon;

                        switch (movement.type) {
                          case StockMovementType.entry:
                            typeText = 'Entrée';
                            typeColor = Colors.green;
                            typeIcon = Icons.arrow_downward;
                            break;
                          case StockMovementType.exit:
                            typeText = 'Sortie';
                            typeColor = Colors.red;
                            typeIcon = Icons.arrow_upward;
                            break;
                          case StockMovementType.adjustment:
                            typeText = 'Ajustement';
                            typeColor = Colors.blue;
                            typeIcon = Icons.tune;
                            break;
                          case StockMovementType.transfer:
                            typeText = 'Transfert';
                            typeColor = Colors.orange;
                            typeIcon = Icons.swap_horiz;
                            break;
                          case StockMovementType.consignmentOut:
                            typeText = 'Dépôt-vente';
                            typeColor = Colors.deepOrange;
                            typeIcon = Icons.local_shipping;
                            break;
                        }

                        return Card(
                          margin: const EdgeInsets.only(bottom: AppTheme.spacingM),
                          shape: RoundedRectangleBorder(borderRadius: AppTheme.mediumRadius),
                          child: Padding(
                            padding: const EdgeInsets.all(AppTheme.spacingM),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(typeIcon, color: typeColor, size: 18),
                                    const SizedBox(width: 8),
                                    Text(
                                      'Type: $typeText (${movement.quantity} unités)',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: typeColor,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: AppTheme.spacingS),
                                Text('Avant: ${movement.previousQuantity} → Après: ${movement.newQuantity}'),
                                const SizedBox(height: AppTheme.spacingS),
                                Text('Par: ${movement.createdBy} le $formattedDate'),
                                if (movement.comment != null && movement.comment!.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: AppTheme.spacingS),
                                    child: Text('Commentaire: ${movement.comment}'),
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
