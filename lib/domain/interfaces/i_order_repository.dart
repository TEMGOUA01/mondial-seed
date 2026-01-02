import 'package:untitled/features/orders/models/order_model.dart';

/// Interface pour la gestion des commandes
abstract class IOrderRepository {
  /// Crée une nouvelle commande
  Future<String> createOrder({
    required String type,
    required String storeId,
    required double totalAmount,
    String? status,
  });

  /// Récupère une commande par son ID
  Future<OrderModel?> getOrderById(String orderId);

  /// Vérifie s'il y a des commandes en attente de synchronisation
  Future<bool> hasPendingOrders(String storeId);

  /// Synchronise les commandes en attente
  Future<bool> syncPendingOrders(String storeId);

  /// Retourne le nombre de commandes synchronisées récemment
  Future<int> getSyncedOrdersCount(String storeId);
}
