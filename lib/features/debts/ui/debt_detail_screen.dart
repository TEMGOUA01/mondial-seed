import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../models/debt.dart';

class DebtDetailScreen extends StatelessWidget {
  final Debt debt;

  const DebtDetailScreen({
    super.key,
    required this.debt,
  });

  String _formatCFA(double amount) {
    final formatted = amount.toStringAsFixed(0);
    final buffer = StringBuffer();
    final length = formatted.length;

    for (int i = 0; i < length; i++) {
      if (i > 0 && (length - i) % 3 == 0) {
        buffer.write(' ');
      }
      buffer.write(formatted[i]);
    }

    return '${buffer.toString()} CFA';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Détail dette'),
        backgroundColor: AppTheme.emeraldGreen,
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: const EdgeInsets.all(AppTheme.spacingL),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppTheme.spacingL),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    debt.clientName,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text('Type: ${debt.clientType}'),
                  Text('Statut: ${debt.status}'),
                  if (debt.cancelReason != null && debt.cancelReason!.isNotEmpty)
                    Text('Raison: ${debt.cancelReason}'),
                  Text('Montant: ${_formatCFA(debt.totalAmount)}'),
                  Text('Date: ${debt.createdAt.toLocal()}'),
                  if (debt.paidSaleId != null && debt.paidSaleId!.isNotEmpty)
                    Text('SaleId: ${debt.paidSaleId}'),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppTheme.spacingL),
          const Text(
            'Articles',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: AppTheme.spacingM),
          ...debt.items.map(
            (it) => Card(
              child: ListTile(
                title: Text(it.product.name),
                subtitle: Text(it.product.sku.isEmpty ? it.product.category : it.product.sku),
                trailing: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('x${it.quantity}'),
                    Text(_formatCFA(it.total)),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
