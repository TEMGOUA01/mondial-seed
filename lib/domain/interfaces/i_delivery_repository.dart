/// Interface pour la gestion des livraisons
abstract class IDeliveryRepository {
  /// Synchronise les livraisons en attente vers Firestore
  Future<bool> syncPendingDeliveries(String storeId);

  /// Récupère les livraisons non synchronisées
  Future<List<DeliveryModel>> getPendingDeliveries(String storeId);

  /// Vérifie s'il y a des livraisons en attente de synchronisation
  Future<bool> hasPendingDeliveries(String storeId);

  /// Retourne le nombre de livraisons synchronisées récemment
  Future<int> getSyncedDeliveriesCount(String storeId);
}

/// Stub pour DeliveryModel - sera remplacé par l'import réel
class DeliveryModel {
  // Stub - à remplacer par le vrai modèle de livraison
}
