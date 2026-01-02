import 'package:untitled/features/orders/models/order_model.dart';
import 'package:untitled/features/invoices/models/invoice_model.dart';

/// Interface pour la gestion des factures
abstract class IInvoiceRepository {
  /// Crée une facture à partir d'une commande
  Future<String> createInvoiceFromOrder(
    OrderModel order, {
    required String paymentMethod,
    required String status,
  });

  /// Récupère une facture par son ID
  Future<InvoiceModel?> getInvoiceById(String invoiceId);

  /// Marque une facture comme payée
  Future<bool> markInvoiceAsPaid(String invoiceId, String paymentMethod);

  /// Vérifie s'il y a des factures en attente de synchronisation
  Future<bool> hasPendingInvoices(String storeId);

  /// Synchronise les factures en attente
  Future<bool> syncPendingInvoices(String storeId);

  /// Retourne le nombre de factures synchronisées récemment
  Future<int> getSyncedInvoicesCount(String storeId);
}
