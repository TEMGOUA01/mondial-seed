import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:untitled/core/theme/app_theme.dart';
import 'services/delivery_service.dart';
import 'models/delivery_model.dart';
import '../../core/widgets/feedback_utils.dart';

/// Écran principal des livraisons
/// Affiche la liste des livraisons depuis Firestore
class DeliveriesScreen extends StatefulWidget {
  const DeliveriesScreen({super.key});

  @override
  State<DeliveriesScreen> createState() => _DeliveriesScreenState();
}

class _DeliveriesScreenState extends State<DeliveriesScreen>
    with TickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const Icon(Icons.delivery_dining, size: 24),
            const SizedBox(width: 12),
            const Text('Livraisons'),
          ],
        ),
        backgroundColor: AppTheme.emeraldGreen,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.filter_list),
            onPressed: () {
              // TODO: Implémenter le filtrage
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(const SnackBar(content: Text('Filtrage à venir')));
            },
            tooltip: 'Filtrer',
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48.0),
          child: TabBar(
            controller: _tabController,
            indicatorColor: Colors.white,
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            tabs: const [
              Tab(text: 'Toutes'),
              Tab(text: 'En attente'),
              Tab(text: 'En cours'),
              Tab(text: 'Livrées'),
            ],
          ),
        ),
      ),
      body: Container(
        color: Theme.of(context).scaffoldBackgroundColor,
        child: Consumer<DeliveryService>(
          builder: (context, deliveryService, child) {
            return TabBarView(
              controller: _tabController,
              children: [
                _buildDeliveriesList(deliveryService.getDeliveries()),
                _buildDeliveriesList(
                  deliveryService.getDeliveriesByStatus('pending'),
                ),
                _buildDeliveriesList(
                  deliveryService.getDeliveriesByStatus('in_transit'),
                ),
                _buildDeliveriesList(
                  deliveryService.getDeliveriesByStatus('delivered'),
                ),
              ],
            );
          },
        ),
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'fab_deliveries',
        onPressed: () => _showCreateDeliveryDialog(context),
        backgroundColor: AppTheme.emeraldGreen,
        tooltip: 'Nouvelle livraison',
        child: const Icon(Icons.add),
      ),
    );
  }

  Widget _buildDeliveriesList(Stream<List<DeliveryModel>> deliveriesStream) {
    return StreamBuilder<List<DeliveryModel>>(
      stream: deliveriesStream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
            child: CircularProgressIndicator(
              valueColor: AlwaysStoppedAnimation<Color>(AppTheme.emeraldGreen),
            ),
          );
        }

        if (snapshot.hasError) {
          return _buildErrorState(snapshot.error.toString());
        }

        final deliveries = snapshot.data ?? [];

        if (deliveries.isEmpty) {
          return _buildEmptyState();
        }

        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: deliveries.length,
          itemBuilder: (context, index) {
            final delivery = deliveries[index];
            return _buildDeliveryCard(delivery);
          },
        );
      },
    );
  }

  Widget _buildDeliveryCard(DeliveryModel delivery) {
    final statusColor = _getStatusColor(delivery.status);
    final statusLabel = DeliveryModel.getStatusLabel(delivery.status);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8.0)),
      child: InkWell(
        onTap: () => _showDeliveryDetails(delivery),
        borderRadius: BorderRadius.circular(8.0),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header avec numéro de commande et statut
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Commande #${delivery.orderId.substring(0, 8)}',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: statusColor),
                    ),
                    child: Text(
                      statusLabel,
                      style: TextStyle(
                        color: statusColor,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 8),

              // Informations client
              Row(
                children: [
                  const Icon(Icons.person, size: 16, color: Colors.grey),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      delivery.customerName,
                      style: const TextStyle(fontWeight: FontWeight.w500),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 4),

              // Adresse
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.location_on, size: 16, color: Colors.grey),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      delivery.deliveryAddress,
                      style: const TextStyle(color: Colors.grey),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 8),

              // Montant et date
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${delivery.totalAmount.toStringAsFixed(0)} CFA',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppTheme.emeraldGreen,
                      fontSize: 16,
                    ),
                  ),
                  Text(
                    DateFormat('dd/MM/yyyy HH:mm').format(delivery.createdAt),
                    style: const TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                ],
              ),

              // Date de livraison prévue si elle existe
              if (delivery.scheduledDate != null) ...[
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Icon(Icons.schedule, size: 16, color: Colors.blue),
                    const SizedBox(width: 4),
                    Text(
                      'Prévue: ${DateFormat('dd/MM/yyyy HH:mm').format(delivery.scheduledDate!)}',
                      style: const TextStyle(color: Colors.blue, fontSize: 12),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildErrorState(String error) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.red[50],
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.error_outline,
                size: 48,
                color: Colors.red[400],
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Erreur de chargement',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w500,
                color: Colors.grey,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              error,
              style: const TextStyle(color: Colors.grey),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () => setState(() {}),
              child: const Text('Réessayer'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.grey[100],
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.delivery_dining,
                size: 48,
                color: Colors.grey[400],
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Aucune livraison',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w500,
                color: Colors.grey,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Les livraisons apparaîtront ici une fois créées',
              style: TextStyle(color: Colors.grey),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'pending':
        return Colors.orange;
      case 'in_transit':
        return Colors.blue;
      case 'delivered':
        return Colors.green;
      case 'cancelled':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  void _showDeliveryDetails(DeliveryModel delivery) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Livraison #${delivery.id.substring(0, 8)}'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildDetailRow('Client', delivery.customerName),
              _buildDetailRow('Téléphone', delivery.customerPhone),
              _buildDetailRow('Adresse', delivery.deliveryAddress),
              _buildDetailRow(
                'Montant',
                '${delivery.totalAmount.toStringAsFixed(0)} CFA',
              ),
              _buildDetailRow(
                'Statut',
                DeliveryModel.getStatusLabel(delivery.status),
              ),
              if (delivery.scheduledDate != null)
                _buildDetailRow(
                  'Date prévue',
                  DateFormat(
                    'dd/MM/yyyy HH:mm',
                  ).format(delivery.scheduledDate!),
                ),
              if (delivery.deliveredAt != null)
                _buildDetailRow(
                  'Date de livraison',
                  DateFormat('dd/MM/yyyy HH:mm').format(delivery.deliveredAt!),
                ),
              if (delivery.deliveryNotes != null &&
                  delivery.deliveryNotes!.isNotEmpty)
                _buildDetailRow('Notes', delivery.deliveryNotes!),
              if (delivery.assignedDriver != null &&
                  delivery.assignedDriver!.isNotEmpty)
                _buildDetailRow('Livreur', delivery.assignedDriver!),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Fermer'),
          ),
          if (delivery.status == 'pending')
            ElevatedButton(
              onPressed: () => _updateDeliveryStatus(delivery, 'in_transit'),
              child: const Text('Commencer'),
            ),
          if (delivery.status == 'in_transit')
            ElevatedButton(
              onPressed: () => _updateDeliveryStatus(delivery, 'delivered'),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
              child: const Text('Marquer livrée'),
            ),
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(
              '$label:',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }

  Future<void> _updateDeliveryStatus(
    DeliveryModel delivery,
    String newStatus,
  ) async {
    try {
      final deliveryService = context.read<DeliveryService>();
      await deliveryService.updateDeliveryStatus(delivery.id, newStatus);

      if (mounted) {
        Navigator.of(context).pop();
        FeedbackUtils.showSuccessSnackBar(
          context,
          'Statut de livraison mis à jour',
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Erreur: $e')));
      }
    }
  }

  void _showCreateDeliveryDialog(BuildContext context) {
    // TODO: Implémenter la création de livraison
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Création de livraison à implémenter')),
    );
  }
}
