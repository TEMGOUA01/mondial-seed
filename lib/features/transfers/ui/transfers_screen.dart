import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/services/session_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../inventory/services/stock_movement_engine.dart';
import '../models/stock_transfer.dart';

class TransfersScreen extends StatelessWidget {
  const TransfersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final session = context.read<SessionService>();
    final storeId = session.currentUserStoreId ?? '';
    final canReceive = session.canReceive;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Transferts'),
        backgroundColor: AppTheme.emeraldGreen,
        foregroundColor: Colors.white,
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('stock_transfers')
            .where('toStoreId', isEqualTo: storeId)
            .where('status', isEqualTo: StockTransferStatus.pending.name)
            .snapshots(),
        builder: (context, snapshot) {
          final docs = snapshot.data?.docs ?? const [];
          final transfers = docs
              .map((d) => StockTransfer.fromFirestore(d.data(), d.id))
              .toList();

          if (snapshot.connectionState == ConnectionState.waiting && transfers.isEmpty) {
            return const Center(child: CircularProgressIndicator());
          }

          if (transfers.isEmpty) {
            return const Center(child: Text('Aucun transfert en attente.'));
          }

          return ListView.builder(
            padding: const EdgeInsets.all(AppTheme.spacingL),
            itemCount: transfers.length,
            itemBuilder: (context, index) {
              final t = transfers[index];
              return Card(
                child: ListTile(
                  title: Text('SKU: ${t.sku}  •  Qté: ${t.quantity}'),
                  subtitle: Text('De: ${t.fromStoreId}  →  Vers: ${t.toStoreId}'),
                  trailing: canReceive
                      ? ElevatedButton(
                          onPressed: () async {
                            await context.read<StockMovementEngine>().confirmTransfer(
                                  transferId: t.id,
                                  confirmedBy: session.currentUserId ?? 'unknown',
                                );
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.goldenAccent,
                            foregroundColor: Colors.black,
                          ),
                          child: const Text('Valider'),
                        )
                      : null,
                ),
              );
            },
          );
        },
      ),
    );
  }
}
