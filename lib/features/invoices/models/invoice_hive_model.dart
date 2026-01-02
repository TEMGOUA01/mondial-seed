import 'package:hive/hive.dart';
import 'invoice_model.dart';

part 'invoice_hive_model.g.dart';

/// Modèle Hive pour le stockage offline des factures
/// Séparé du InvoiceModel pour éviter les conflits Firestore/Hive
@HiveType(typeId: 5) // TypeId différent des autres modèles
class InvoiceHiveModel extends HiveObject {
  @HiveField(0)
  final String localId;

  @HiveField(1)
  final String invoiceId;

  @HiveField(2)
  final String orderId;

  @HiveField(3)
  final String storeId;

  @HiveField(4)
  final String? customerName;

  @HiveField(5)
  final double totalAmount;

  @HiveField(6)
  final String paymentMethod;

  @HiveField(7)
  final String status;

  @HiveField(8)
  final DateTime createdAt;

  @HiveField(9)
  final DateTime? paidAt;

  @HiveField(10)
  final bool synced;

  InvoiceHiveModel({
    required this.localId,
    required this.invoiceId,
    required this.orderId,
    required this.storeId,
    this.customerName,
    required this.totalAmount,
    required this.paymentMethod,
    required this.status,
    required this.createdAt,
    this.paidAt,
    this.synced = false, // Par défaut non synchronisé pour les données Hive
  });

  /// Créer depuis InvoiceModel (pour sauvegarder offline)
  factory InvoiceHiveModel.fromInvoiceModel(String invoiceId, InvoiceModel invoice) {
    return InvoiceHiveModel(
      localId: '${invoice.storeId}_${invoiceId}_${DateTime.now().millisecondsSinceEpoch}',
      invoiceId: invoiceId,
      orderId: invoice.orderId,
      storeId: invoice.storeId,
      customerName: invoice.customerName,
      totalAmount: invoice.totalAmount,
      paymentMethod: invoice.paymentMethod,
      status: invoice.status,
      createdAt: invoice.createdAt,
      paidAt: invoice.paidAt,
      synced: false, // Données fraîchement créées = non synchronisées
    );
  }

  /// Convertir vers InvoiceModel (pour l'affichage)
  InvoiceModel toInvoiceModel() {
    return InvoiceModel(
      id: invoiceId,
      orderId: orderId,
      storeId: storeId,
      customerName: customerName,
      totalAmount: totalAmount,
      paymentMethod: paymentMethod,
      status: status,
      createdAt: createdAt,
      paidAt: paidAt,
      synced: synced,
    );
  }

  /// Marquer comme synchronisé
  InvoiceHiveModel copyWithSynced() {
    return InvoiceHiveModel(
      localId: localId,
      invoiceId: invoiceId,
      orderId: orderId,
      storeId: storeId,
      customerName: customerName,
      totalAmount: totalAmount,
      paymentMethod: paymentMethod,
      status: status,
      createdAt: createdAt,
      paidAt: paidAt,
      synced: true, // Maintenant synchronisé
    );
  }
}
