import 'package:flutter/foundation.dart';
import 'package:untitled/features/inventory/services/product_service.dart';
import '../interfaces/i_stock_movement_repository.dart';
import 'package:untitled/features/inventory/models/stock_movement.dart';

/// UseCase pour ajouter un mouvement de stock
/// Point d'entrée unique pour toutes les modifications de stock
class AddStockMovementUseCase {
  final IStockMovementRepository _stockMovementRepository;
  final ProductService _productService;

  AddStockMovementUseCase(this._stockMovementRepository, this._productService);

  /// Applique un mouvement de stock de manière sécurisée
  /// Cette méthode est LA SEULE autorisée à modifier le stock
  Future<bool> execute({
    required String productId,
    required String storeId,
    required StockMovementType type,
    required int quantity,
    required String createdBy,
    String? comment,
  }) async {
    try {
      debugPrint('🔄 AddStockMovementUseCase: Application mouvement $type pour $productId (qté: $quantity)');

      final success = await _stockMovementRepository.applyStockMovement(
        productId: productId,
        storeId: storeId,
        type: type,
        quantity: quantity,
        createdBy: createdBy,
        comment: comment,
      );

      if (success) {
        debugPrint('✅ AddStockMovementUseCase: Mouvement appliqué avec succès');
        // Mettre à jour les métriques du dashboard après un mouvement de stock réussi
        try {
          await _productService.updateDashboardMetrics(storeId);
          debugPrint('📊 AddStockMovementUseCase: Dashboard mis à jour');
        } catch (e) {
          debugPrint('⚠️ AddStockMovementUseCase: Erreur mise à jour dashboard: $e');
        }
      } else {
        debugPrint('❌ AddStockMovementUseCase: Échec application mouvement');
      }

      return success;

    } catch (e) {
      debugPrint('❌ AddStockMovementUseCase: Erreur critique: $e');
      return false;
    }
  }

  /// Applique plusieurs mouvements de stock en une seule opération
  Future<bool> executeBatch(List<StockMovementRequest> requests) async {
    try {
      debugPrint('🔄 AddStockMovementUseCase: Application batch de ${requests.length} mouvements');

      bool allSuccess = true;
      for (final request in requests) {
        final success = await execute(
          productId: request.productId,
          storeId: request.storeId,
          type: request.type,
          quantity: request.quantity,
          createdBy: request.createdBy,
          comment: request.comment,
        );

        if (!success) {
          allSuccess = false;
          debugPrint('⚠️ AddStockMovementUseCase: Échec mouvement pour ${request.productId}');
        }
      }

      debugPrint('✅ AddStockMovementUseCase: Batch terminé - ${allSuccess ? 'Succès' : 'Échecs détectés'}');
      return allSuccess;

    } catch (e) {
      debugPrint('❌ AddStockMovementUseCase: Erreur batch: $e');
      return false;
    }
  }
}

/// Requête de mouvement de stock
class StockMovementRequest {
  final String productId;
  final String storeId;
  final StockMovementType type;
  final int quantity;
  final String createdBy;
  final String? comment;

  StockMovementRequest({
    required this.productId,
    required this.storeId,
    required this.type,
    required this.quantity,
    required this.createdBy,
    this.comment,
  });
}
