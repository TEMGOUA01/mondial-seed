import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import '../../../core/services/session_service.dart';
import '../../../core/services/connectivity_service.dart';
import '../../../core/storage/hive_safe_wrapper.dart';
import '../models/delivery_model.dart';

/// Service pour gérer les livraisons
/// Utilise SessionService pour récupérer automatiquement le storeId
class DeliveryService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final SessionService _sessionService;
  final ConnectivityService _connectivityService;

  DeliveryService(this._sessionService, this._connectivityService);

  /// Récupère toutes les livraisons pour le magasin actuel
  Stream<List<DeliveryModel>> getDeliveries() {
    final storeId = _sessionService.currentUserStoreId;

    if (storeId == null || storeId.isEmpty) {
      return Stream.value([]);
    }

    return _firestore
        .collection('deliveries')
        .where('storeId', isEqualTo: storeId)
        .snapshots()
        .map((snapshot) {
          final deliveries = snapshot.docs
              .map((doc) => DeliveryModel.fromFirestore(doc))
              .toList();

          // Trier par date décroissante
          deliveries.sort((a, b) => b.createdAt.compareTo(a.createdAt));

          return deliveries;
        })
        .handleError((error) {
          debugPrint('Erreur lors de la récupération des livraisons: $error');
          return <DeliveryModel>[];
        });
  }

  /// Récupère une livraison par son ID
  Future<DeliveryModel?> getDeliveryById(String deliveryId) async {
    try {
      final doc = await _firestore.collection('deliveries').doc(deliveryId).get();
      if (doc.exists) {
        return DeliveryModel.fromFirestore(doc);
      }
      return null;
    } catch (e) {
      debugPrint('Erreur dans getDeliveryById($deliveryId): $e');
      return null;
    }
  }

  /// Crée une nouvelle livraison
  Future<String> createDelivery({
    required String orderId,
    required String customerName,
    required String customerPhone,
    required String deliveryAddress,
    required double totalAmount,
    DateTime? scheduledDate,
    String? deliveryNotes,
    String? assignedDriver,
  }) async {
    final storeId = _sessionService.currentUserStoreId;
    if (storeId == null) {
      throw Exception('Magasin non défini');
    }

    if (!_connectivityService.isOnline) {
      throw Exception('Connexion Internet requise pour créer une livraison');
    }

    final deliveryId = _firestore.collection('deliveries').doc().id;

    final delivery = DeliveryModel(
      id: deliveryId,
      orderId: orderId,
      storeId: storeId,
      customerName: customerName,
      customerPhone: customerPhone,
      deliveryAddress: deliveryAddress,
      totalAmount: totalAmount,
      status: 'pending',
      createdAt: DateTime.now(),
      scheduledDate: scheduledDate,
      deliveryNotes: deliveryNotes,
      assignedDriver: assignedDriver,
    );

    await _firestore.collection('deliveries').doc(deliveryId).set(delivery.toFirestore());

    return deliveryId;
  }

  /// Met à jour le statut d'une livraison
  Future<void> updateDeliveryStatus(String deliveryId, String newStatus) async {
    try {
      final updateData = {
        'status': newStatus,
        'updatedAt': FieldValue.serverTimestamp(),
      };

      // Si la livraison est marquée comme livrée, ajouter la date de livraison
      if (newStatus == 'delivered') {
        updateData['deliveredAt'] = FieldValue.serverTimestamp();
      }

      await _firestore.collection('deliveries').doc(deliveryId).update(updateData);
    } catch (e) {
      debugPrint('Erreur lors de la mise à jour du statut de livraison: $e');
      rethrow;
    }
  }

  /// Met à jour les informations d'une livraison
  Future<void> updateDelivery(String deliveryId, {
    String? customerName,
    String? customerPhone,
    String? deliveryAddress,
    DateTime? scheduledDate,
    String? deliveryNotes,
    String? assignedDriver,
  }) async {
    try {
      final updateData = <String, dynamic>{
        'updatedAt': FieldValue.serverTimestamp(),
      };

      if (customerName != null) updateData['customerName'] = customerName;
      if (customerPhone != null) updateData['customerPhone'] = customerPhone;
      if (deliveryAddress != null) updateData['deliveryAddress'] = deliveryAddress;
      if (scheduledDate != null) updateData['scheduledDate'] = Timestamp.fromDate(scheduledDate);
      if (deliveryNotes != null) updateData['deliveryNotes'] = deliveryNotes;
      if (assignedDriver != null) updateData['assignedDriver'] = assignedDriver;

      await _firestore.collection('deliveries').doc(deliveryId).update(updateData);
    } catch (e) {
      debugPrint('Erreur lors de la mise à jour de la livraison: $e');
      rethrow;
    }
  }

  /// Supprime une livraison
  Future<void> deleteDelivery(String deliveryId) async {
    try {
      await _firestore.collection('deliveries').doc(deliveryId).delete();
    } catch (e) {
      debugPrint('Erreur lors de la suppression de la livraison: $e');
      rethrow;
    }
  }

  /// Récupère les statistiques des livraisons pour le magasin actuel
  Future<Map<String, int>> getDeliveryStats() async {
    final storeId = _sessionService.currentUserStoreId;
    if (storeId == null) {
      return {'pending': 0, 'in_transit': 0, 'delivered': 0, 'cancelled': 0};
    }

    try {
      final snapshot = await _firestore
          .collection('deliveries')
          .where('storeId', isEqualTo: storeId)
          .get();

      int pending = 0;
      int inTransit = 0;
      int delivered = 0;
      int cancelled = 0;

      for (final doc in snapshot.docs) {
        final data = doc.data();
        final status = SafeCast.toStringDefault(data['status'], 'pending');

        switch (status) {
          case 'pending':
            pending++;
            break;
          case 'in_transit':
            inTransit++;
            break;
          case 'delivered':
            delivered++;
            break;
          case 'cancelled':
            cancelled++;
            break;
        }
      }

      return {
        'pending': pending,
        'in_transit': inTransit,
        'delivered': delivered,
        'cancelled': cancelled,
      };
    } catch (e) {
      debugPrint('Erreur lors de la récupération des statistiques: $e');
      return {'pending': 0, 'in_transit': 0, 'delivered': 0, 'cancelled': 0};
    }
  }

  /// Récupère les livraisons par statut
  Stream<List<DeliveryModel>> getDeliveriesByStatus(String status) {
    final storeId = _sessionService.currentUserStoreId;

    if (storeId == null || storeId.isEmpty) {
      return Stream.value([]);
    }

    return _firestore
        .collection('deliveries')
        .where('storeId', isEqualTo: storeId)
        .where('status', isEqualTo: status)
        .snapshots()
        .map((snapshot) {
          final deliveries = snapshot.docs
              .map((doc) => DeliveryModel.fromFirestore(doc))
              .toList();

          deliveries.sort((a, b) => b.createdAt.compareTo(a.createdAt));

          return deliveries;
        })
        .handleError((error) {
          debugPrint('Erreur lors de la récupération des livraisons par statut: $error');
          return <DeliveryModel>[];
        });
  }
}
