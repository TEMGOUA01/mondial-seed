import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../../../core/services/session_service.dart';
import '../services/invoice_service.dart';
import '../models/invoice_model.dart';
import 'invoice_detail_screen.dart';

class InvoicesScreen extends StatefulWidget {
  const InvoicesScreen({super.key});

  @override
  State<InvoicesScreen> createState() => _InvoicesScreenState();
}

class _InvoicesScreenState extends State<InvoicesScreen>
    with TickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);

    // 🔄 SYNCHRONISATION AUTOMATIQUE AU DÉMARRAGE
    // Synchroniser automatiquement les factures au démarrage de l'écran
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _autoSyncInvoices();
    });
  }

  Future<void> _autoSyncInvoices() async {
    debugPrint('🚀 [SCREEN] _autoSyncInvoices() appelé');

    final invoiceService = context.read<InvoiceService>();
    final sessionService = context.read<SessionService>();
    final storeId = sessionService.currentUserStoreId;

    debugPrint('🔍 [SCREEN] StoreId récupéré: $storeId');

    if (storeId != null && storeId.isNotEmpty) {
      debugPrint('🔄 [SCREEN] Synchronisation automatique au démarrage pour store: $storeId');

      try {
        debugPrint('⏳ [SCREEN] Début syncAllInvoicesFromFirestore...');
        // Synchroniser TOUTES les factures depuis Firestore vers Hive
        await invoiceService.syncAllInvoicesFromFirestore();
        debugPrint('✅ [SCREEN] Synchronisation automatique terminée avec succès');
      } catch (e) {
        debugPrint('⚠️ [SCREEN] Erreur synchronisation automatique: $e');
        debugPrint('🔍 [SCREEN] Stack trace sync: ${StackTrace.current}');
        // Ne pas afficher d'erreur à l'utilisateur, continuer avec les données locales
      }
    } else {
      debugPrint('⚠️ [SCREEN] StoreId null ou vide, pas de synchronisation');
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<InvoiceService>(
      builder: (context, invoiceService, child) {
        return Scaffold(
          appBar: AppBar(
            title: const Text('Factures'),
            backgroundColor: Theme.of(context).primaryColor,
            elevation: 0,
            actions: [
              IconButton(
                icon: const Icon(Icons.refresh),
                onPressed: () async {
                  debugPrint('🔄 [SCREEN] Bouton refresh appuyé - resynchronisation manuelle');
                  // Resynchroniser manuellement les factures
                  await _autoSyncInvoices();
                  // Forcer le refresh du StreamBuilder
                  setState(() {});
                },
                tooltip: 'Actualiser',
              ),
            ],
            bottom: TabBar(
              controller: _tabController,
              tabs: const [
                Tab(text: 'Toutes'),
                Tab(text: 'En attente'),
              ],
            ),
          ),
          body: Container(
            color: Theme.of(context).scaffoldBackgroundColor,
            child: TabBarView(
              controller: _tabController,
              children: [
                // Onglet "Toutes les factures"
                StreamBuilder<List<InvoiceModel>>(
                  stream: invoiceService.getInvoices(),
                  initialData: [], // Évite l'état vide temporaire
                  builder: (context, snapshot) {
                    debugPrint('🔄 [SCREEN] StreamBuilder "Toutes" - State: ${snapshot.connectionState}');

                    if (snapshot.hasError) {
                      debugPrint('❌ [SCREEN] Erreur dans stream "Toutes": ${snapshot.error}');
                      return _buildErrorState(snapshot.error.toString());
                    }

                    if (snapshot.connectionState == ConnectionState.waiting) {
                      debugPrint('⏳ [SCREEN] En attente de données "Toutes"...');
                      return _buildLoadingState();
                    }

                    final invoices = snapshot.data ?? [];
                    debugPrint('📋 [SCREEN] ${invoices.length} factures reçues dans "Toutes"');

                    if (invoices.isNotEmpty) {
                      debugPrint('📋 [SCREEN] Échantillon des factures reçues:');
                      for (var i = 0; i < invoices.length && i < 3; i++) {
                        final inv = invoices[i];
                        debugPrint('   - ID: ${inv.id}, Status: ${inv.status}, Total: ${inv.totalAmount}');
                      }
                    }

                    if (invoices.isEmpty) {
                      debugPrint('⚠️ [SCREEN] Aucune facture à afficher dans "Toutes"');
                      return _buildEmptyState();
                    }

                    return _buildInvoicesList(context, invoices);
                  },
                ),

                // Onglet "Factures en attente"
                StreamBuilder<List<InvoiceModel>>(
                  stream: invoiceService.getPendingInvoices(),
                  initialData: [], // Évite l'état vide temporaire
                  builder: (context, snapshot) {
                    debugPrint('🔄 [SCREEN] StreamBuilder "En attente" - State: ${snapshot.connectionState}');

                    if (snapshot.hasError) {
                      debugPrint('❌ [SCREEN] Erreur dans stream "En attente": ${snapshot.error}');
                      return _buildErrorState(snapshot.error.toString());
                    }

                    if (snapshot.connectionState == ConnectionState.waiting) {
                      debugPrint('⏳ [SCREEN] En attente de données "En attente"...');
                      return _buildLoadingState();
                    }

                    final pendingInvoices = snapshot.data ?? [];
                    debugPrint('📋 [SCREEN] ${pendingInvoices.length} factures reçues dans "En attente"');

                    if (pendingInvoices.isNotEmpty) {
                      debugPrint('📋 [SCREEN] Échantillon des factures pending reçues:');
                      for (var i = 0; i < pendingInvoices.length && i < 3; i++) {
                        final inv = pendingInvoices[i];
                        debugPrint('   - ID: ${inv.id}, Status: ${inv.status}, Total: ${inv.totalAmount}');
                      }
                    }

                    if (pendingInvoices.isEmpty) {
                      debugPrint('⚠️ [SCREEN] Aucune facture en attente à afficher');
                      return _buildEmptyPendingState();
                    }

                    return _buildPendingInvoicesList(context, pendingInvoices);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildErrorState(String error) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.error_outline, size: 64, color: Colors.red[300]),
          const SizedBox(height: 16),
          Text(
            'Erreur de chargement',
            style: TextStyle(
              fontSize: 18,
              color: Colors.grey[600],
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            error,
            style: TextStyle(color: Colors.grey[500], fontSize: 14),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildLoadingState() {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircularProgressIndicator(),
          SizedBox(height: 16),
          Text(
            'Chargement des factures...',
            style: TextStyle(color: Colors.grey, fontSize: 16),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyPendingState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.hourglass_empty, size: 64, color: Colors.orange[300]),
          const SizedBox(height: 16),
          Text(
            'Aucune facture en attente',
            style: TextStyle(
              fontSize: 18,
              color: Colors.grey[600],
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Les factures en attente s\'affichent ici',
            style: TextStyle(color: Colors.grey[500], fontSize: 14),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildPendingInvoicesList(
    BuildContext context,
    List<InvoiceModel> invoices,
  ) {
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: invoices.length,
      itemBuilder: (context, index) {
        final invoice = invoices[index];
        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: ListTile(
            leading: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.orange.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.hourglass_bottom, color: Colors.orange),
            ),
            title: Text(
              'Facture ${invoice.id.substring(0, 8)}...',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  NumberFormat.currency(locale: 'fr_FR', symbol: 'CFA')
                      .format(invoice.totalAmount),
                  style: const TextStyle(
                    fontWeight: FontWeight.w500,
                    color: Colors.green,
                  ),
                ),
                Text(
                  'Créée le ${DateFormat('dd/MM/yyyy HH:mm').format(invoice.createdAt)}',
                  style: TextStyle(color: Colors.grey[600], fontSize: 12),
                ),
              ],
            ),
            trailing: ElevatedButton.icon(
              onPressed: () => _resumePendingInvoice(context, invoice),
              icon: const Icon(Icons.payment, size: 16),
              label: const Text('Payer'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
              ),
            ),
            onTap: () => _showInvoiceActions(context, invoice),
          ),
        );
      },
    );
  }

  Future<void> _resumePendingInvoice(
    BuildContext context,
    InvoiceModel invoice,
  ) async {
    // Afficher un dialogue pour choisir la méthode de paiement
    final paymentMethods = ['Cash', 'Carte Bancaire', 'Mobile Money'];
    String selectedPaymentMethod = paymentMethods[0];

    final messenger = ScaffoldMessenger.of(context);
    final invoiceService = Provider.of<InvoiceService>(
      context,
      listen: false,
    );

    final result = await showDialog<String>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('Confirmer le paiement'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Montant: ${NumberFormat.currency(locale: 'fr_FR', symbol: 'CFA').format(invoice.totalAmount)}',
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: selectedPaymentMethod,
                decoration: const InputDecoration(
                  labelText: 'Méthode de paiement',
                  border: OutlineInputBorder(),
                ),
                items: paymentMethods.map((method) {
                  return DropdownMenuItem(value: method, child: Text(method));
                }).toList(),
                onChanged: (value) {
                  if (value != null) {
                    selectedPaymentMethod = value;
                  }
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Annuler'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(selectedPaymentMethod),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
              child: const Text('Confirmer'),
            ),
          ],
        );
      },
    );

    if (!mounted || result == null) {
      return;
    }

    if (mounted) {
      try {
        await invoiceService.resumePendingInvoice(
          invoiceId: invoice.id,
          paymentMethod: result,
        );
        final success = true;

        if (success && mounted) {
          messenger.showSnackBar(
            const SnackBar(
              content: Text('Facture payée avec succès !'),
              backgroundColor: Colors.green,
            ),
          );
        }
      } catch (e) {
        if (mounted) {
          messenger.showSnackBar(
            SnackBar(
              content: Text('Erreur lors du paiement: $e'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    }
  }

  void _showInvoiceActions(BuildContext context, InvoiceModel invoice) {
    showModalBottomSheet(
      context: context,
      builder: (BuildContext context) {
        return Container(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.visibility),
                title: const Text('Voir détails'),
                onTap: () {
                  Navigator.of(context).pop();
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (context) =>
                          InvoiceDetailScreen(invoiceId: invoice.id),
                    ),
                  );
                },
              ),
              if (invoice.isPending) ...[
                ListTile(
                  leading: const Icon(Icons.payment, color: Colors.green),
                  title: const Text('Marquer comme payée'),
                  onTap: () {
                    Navigator.of(context).pop();
                    _resumePendingInvoice(context, invoice);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.cancel, color: Colors.red),
                  title: const Text('Annuler'),
                  onTap: () async {
                    Navigator.of(context).pop();
                    final messenger = ScaffoldMessenger.of(context);
                    try {
                      final invoiceService = Provider.of<InvoiceService>(
                        context,
                        listen: false,
                      );
                      await invoiceService.cancelPendingInvoice(invoice.id);
                      if (mounted) {
                        messenger.showSnackBar(
                          const SnackBar(
                            content: Text('Facture annulée'),
                            backgroundColor: Colors.orange,
                          ),
                        );
                      }
                    } catch (e) {
                      if (mounted) {
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text('Erreur lors de l\'annulation: $e'),
                            backgroundColor: Colors.red,
                          ),
                        );
                      }
                    }
                  },
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.receipt_long_outlined, size: 64, color: Colors.grey[300]),
          const SizedBox(height: 16),
          Text(
            'Aucune facture trouvée',
            style: TextStyle(
              fontSize: 18,
              color: Colors.grey[600],
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Les factures apparaîtront ici après les ventes',
            style: TextStyle(color: Colors.grey[500], fontSize: 14),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildInvoicesList(BuildContext context, List<InvoiceModel> invoices) {
    return RefreshIndicator(
      onRefresh: () async {
        // Force refresh du stream
        await Future.delayed(const Duration(milliseconds: 500));
      },
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemCount: invoices.length,
        itemBuilder: (context, index) {
          final invoice = invoices[index];
          return _buildInvoiceCard(context, invoice);
        },
      ),
    );
  }

  Widget _buildInvoiceCard(BuildContext context, InvoiceModel invoice) {
    final currencyFormat = NumberFormat.currency(
      locale: 'fr_FR',
      symbol: 'CFA',
      decimalDigits: 0,
    );

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (context) => InvoiceDetailScreen(invoiceId: invoice.id),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header avec numéro et statut
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Facture #${invoice.id.substring(0, 8)}',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 18,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Commande #${invoice.orderId.substring(0, 8)}',
                          style: TextStyle(
                            color: Colors.grey[600],
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: invoice.isPaid
                          ? Colors.green[50]
                          : Colors.orange[50],
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: invoice.isPaid
                            ? Colors.green[200]!
                            : Colors.orange[200]!,
                        width: 1,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          invoice.isPaid ? Icons.check_circle : Icons.pending,
                          size: 16,
                          color: invoice.isPaid
                              ? Colors.green[700]
                              : Colors.orange[700],
                        ),
                        const SizedBox(width: 6),
                        Text(
                          invoice.isPaid ? 'Payée' : 'Impayée',
                          style: TextStyle(
                            color: invoice.isPaid
                                ? Colors.green[700]
                                : Colors.orange[700],
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                  // Badge de synchronisation (si non synchronisé)
                  if (!invoice.synced) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.orange.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: Colors.orange.withValues(alpha: 0.3),
                          width: 1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.sync_problem,
                            size: 12,
                            color: Colors.orange[700],
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Non sync',
                            style: TextStyle(
                              fontSize: 10,
                              color: Colors.orange[700],
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),

              const SizedBox(height: 16),

              // Informations principales
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          currencyFormat.format(invoice.totalAmount),
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: Theme.of(context).primaryColor,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Paiement: ${invoice.paymentMethod.toUpperCase()}',
                          style: TextStyle(
                            color: Colors.grey[600],
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        DateFormat('dd/MM/yyyy').format(invoice.createdAt),
                        style: TextStyle(color: Colors.grey[600], fontSize: 14),
                      ),
                      Text(
                        DateFormat('HH:mm').format(invoice.createdAt),
                        style: TextStyle(color: Colors.grey[500], fontSize: 12),
                      ),
                    ],
                  ),
                ],
              ),

              // Informations supplémentaires si présentes
              if (invoice.customerName != null || invoice.paidAt != null) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    if (invoice.customerName != null) ...[
                      Icon(Icons.person, size: 16, color: Colors.grey[500]),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          invoice.customerName!,
                          style: TextStyle(
                            color: Colors.grey[700],
                            fontSize: 14,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                    if (invoice.paidAt != null) ...[
                      const Spacer(),
                      Icon(
                        Icons.check_circle,
                        size: 16,
                        color: Colors.green[600],
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Payée le ${DateFormat('dd/MM').format(invoice.paidAt!)}',
                        style: TextStyle(
                          color: Colors.green[600],
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
