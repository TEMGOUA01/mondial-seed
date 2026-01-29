import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/services/session_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../invoices/services/invoice_service.dart';
import '../../orders/models/order_model.dart';

class ConsignmentRegularizationScreen extends StatelessWidget {
  const ConsignmentRegularizationScreen({super.key});

  Stream<QuerySnapshot<Map<String, dynamic>>> _streamSales(String storeId) {
    return FirebaseFirestore.instance
        .collection('sales')
        .where('storeId', isEqualTo: storeId)
        .where('isConsignment', isEqualTo: true)
        .where('isRegularized', isEqualTo: false)
        .orderBy('createdAt', descending: true)
        .snapshots();
  }

  Future<void> _openRegularizeDialog({
    required BuildContext context,
    required String saleId,
    required Map<String, dynamic> saleData,
  }) async {
    final session = context.read<SessionService>();
    final invoiceService = context.read<InvoiceService>();
    final userId = session.currentUserId ?? '';
    if (userId.isEmpty) {
      throw Exception('Utilisateur non connecté');
    }

    final customerCtrl = TextEditingController(
      text: (saleData['customerName'] ?? saleData['clientName'] ?? '').toString(),
    );
    final cashAccountCtrl = TextEditingController(
      text: (saleData['cashAccount'] ?? '').toString(),
    );

    final rawTotal = saleData['totalAmount'];
    final initialTotal = (rawTotal is num) ? rawTotal.toDouble() : 0.0;
    final amountCtrl = TextEditingController(text: initialTotal.toStringAsFixed(0));

    String paymentMethod = 'cash';
    DateTime regularizationDate = DateTime.now();

    final ok = await showDialog<bool>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: const Text('Régularisation dépôt-vente'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: paymentMethod,
                      items: const [
                        DropdownMenuItem(value: 'cash', child: Text('Espèces')),
                        DropdownMenuItem(value: 'card', child: Text('Carte')),
                        DropdownMenuItem(value: 'transfer', child: Text('Virement')),
                        DropdownMenuItem(value: 'cheque', child: Text('Chèque')),
                      ],
                      onChanged: (v) {
                        if (v == null) return;
                        setState(() => paymentMethod = v);
                      },
                      decoration: const InputDecoration(
                        labelText: 'Mode de paiement',
                      ),
                    ),
                    const SizedBox(height: AppTheme.spacingM),
                    TextField(
                      controller: cashAccountCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Caisse / Compte destination',
                      ),
                    ),
                    const SizedBox(height: AppTheme.spacingM),
                    TextField(
                      controller: customerCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Client',
                      ),
                    ),
                    const SizedBox(height: AppTheme.spacingM),
                    TextField(
                      controller: amountCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Montant final',
                      ),
                    ),
                    const SizedBox(height: AppTheme.spacingM),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Date: ${regularizationDate.toLocal()}'.split('.').first,
                          ),
                        ),
                        TextButton(
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: regularizationDate,
                              firstDate: DateTime(2024, 1),
                              lastDate: DateTime.now().add(const Duration(days: 365)),
                            );
                            if (picked != null) {
                              setState(() {
                                regularizationDate = DateTime(
                                  picked.year,
                                  picked.month,
                                  picked.day,
                                  regularizationDate.hour,
                                  regularizationDate.minute,
                                );
                              });
                            }
                          },
                          child: const Text('Changer'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('Annuler'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.goldenAccent,
                    foregroundColor: Colors.black,
                  ),
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text('Valider'),
                ),
              ],
            );
          },
        );
      },
    );

    if (ok != true) return;

    if (!context.mounted) return;

    final finalAmount = double.tryParse(amountCtrl.text.trim()) ?? initialTotal;
    final customerName = customerCtrl.text.trim();
    final cashAccount = cashAccountCtrl.text.trim();

    final storeId = (saleData['storeId'] ?? '').toString();
    final orderId = (saleData['orderId'] ?? saleId).toString();

    final order = OrderModel(
      id: orderId,
      firestoreId: orderId,
      localId: null,
      type: 'sale',
      storeId: storeId,
      totalAmount: finalAmount,
      status: 'paid',
      createdAt: DateTime.now(),
      isSynced: true,
    );

    final invoiceId = await invoiceService.createInvoiceFromOrder(
      order,
      customerName: customerName.isEmpty ? null : customerName,
      paymentMethod: paymentMethod,
      status: 'paid',
    );

    await invoiceService.setInvoicePaidDetails(
      invoiceId: invoiceId,
      paymentMethod: paymentMethod,
      paidAt: regularizationDate,
      cashAccount: cashAccount.isEmpty ? null : cashAccount,
    );

    final firestore = FirebaseFirestore.instance;
    final batch = firestore.batch();

    final saleRef = firestore.collection('sales').doc(saleId);
    batch.set(
      saleRef,
      {
        'isRegularized': true,
        'regularizedAt': Timestamp.fromDate(regularizationDate),
        'regularizedBy': userId,
        'finalAmount': finalAmount,
        'paymentMethod': paymentMethod,
        if (cashAccount.isNotEmpty) 'cashAccount': cashAccount,
        if (customerName.isNotEmpty) 'customerName': customerName,
        'invoiceId': invoiceId,
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );

    final logRef = firestore.collection('consignment_regularizations').doc();
    batch.set(logRef, {
      'saleId': saleId,
      'storeId': storeId,
      'invoiceId': invoiceId,
      'finalAmount': finalAmount,
      'paymentMethod': paymentMethod,
      'cashAccount': cashAccount,
      'customerName': customerName,
      'regularizedAt': Timestamp.fromDate(regularizationDate),
      'regularizedBy': userId,
      'createdAt': FieldValue.serverTimestamp(),
    });

    await batch.commit();
  }

  @override
  Widget build(BuildContext context) {
    final session = context.read<SessionService>();
    final storeId = session.currentUserStoreId ?? '';
    final userId = session.currentUserId ?? '';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Régularisation dépôt-vente'),
        backgroundColor: AppTheme.emeraldGreen,
        foregroundColor: Colors.white,
      ),
      body: Padding(
        padding: const EdgeInsets.all(AppTheme.spacingL),
        child: (storeId.isEmpty || userId.isEmpty)
            ? const Center(child: Text('Utilisateur ou magasin non défini'))
            : StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: _streamSales(storeId),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting &&
                      !snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  if (snapshot.hasError) {
                    return Center(child: Text('Erreur: ${snapshot.error}'));
                  }

                  final docs = snapshot.data?.docs ?? const [];
                  if (docs.isEmpty) {
                    return const Center(
                      child: Text('Aucune vente dépôt-vente à régulariser.'),
                    );
                  }

                  return ListView.separated(
                    itemCount: docs.length,
                    separatorBuilder: (_, __) =>
                        const SizedBox(height: AppTheme.spacingM),
                    itemBuilder: (context, index) {
                      final doc = docs[index];
                      final data = doc.data();

                      final totalAmount = (data['totalAmount'] is num)
                          ? (data['totalAmount'] as num).toDouble()
                          : 0.0;
                      final createdAt = data['createdAt'];
                      DateTime createdAtDate = DateTime.now();
                      if (createdAt is Timestamp) {
                        createdAtDate = createdAt.toDate();
                      }

                      return Card(
                        child: ListTile(
                          title: Text('Vente: ${doc.id}'),
                          subtitle: Text(
                            'Total: ${totalAmount.toStringAsFixed(0)} • ${createdAtDate.toLocal()}',
                          ),
                          trailing: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppTheme.goldenAccent,
                              foregroundColor: Colors.black,
                            ),
                            onPressed: () async {
                              await _openRegularizeDialog(
                                context: context,
                                saleId: doc.id,
                                saleData: data,
                              );
                            },
                            child: const Text('Régulariser'),
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
      ),
    );
  }
}
