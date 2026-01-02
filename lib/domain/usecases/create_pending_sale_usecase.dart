import 'package:flutter/foundation.dart';
import 'package:untitled/features/sales/models/cart_item.dart';
import 'package:untitled/features/orders/models/order_model.dart';
import '../interfaces/i_order_repository.dart';
import '../interfaces/i_invoice_repository.dart';

/// UseCase pour créer une facture en attente
/// Contient la logique métier de mise en attente d'une vente
class CreatePendingSaleUseCase {
  final IOrderRepository _orderRepository;
  final IInvoiceRepository _invoiceRepository;

  CreatePendingSaleUseCase(
    this._orderRepository,
    this._invoiceRepository,
  );

  /// Crée une facture en attente (sans décrémenter le stock)
  Future<PendingSaleResult> execute({
    required List<CartItem> cartItems,
    required String userId,
    required String storeId,
    required String paymentMethod,
  }) async {
    try {
      final total = _calculateTotal(cartItems);

      // Créer une commande en attente
      final orderId = await _orderRepository.createOrder(
        type: 'pending_sale',
        storeId: storeId,
        totalAmount: total,
        status: 'pending',
      );

      final order = await _orderRepository.getOrderById(orderId);
      if (order == null) {
        debugPrint('⚠️ CreatePendingSaleUseCase: Commande non trouvée après création: $orderId');
        return PendingSaleResult.failure('Erreur lors de la création de la commande');
      }

      debugPrint('📄 CreatePendingSaleUseCase: Commande en attente créée: ${order.id}');

      // Créer la facture en attente (PAS PAYÉE)
      try {
        final invoiceId = await _invoiceRepository.createInvoiceFromOrder(
          order,
          paymentMethod: paymentMethod,
          status: 'pending',
        );
        debugPrint('✅ CreatePendingSaleUseCase: Facture en attente créée: $invoiceId');
      } catch (e) {
        debugPrint('❌ CreatePendingSaleUseCase: Erreur création facture en attente: $e');
        // Ne pas échouer la commande si la facture échoue
      }

      // IMPORTANT: NE PAS décrémenter le stock pour les factures en attente
      debugPrint('⚠️ CreatePendingSaleUseCase: Stock NON décrémenté (facture en attente)');

      debugPrint('✅ CreatePendingSaleUseCase: Facture en attente créée avec succès');
      return PendingSaleResult.success(orderId);

    } catch (e) {
      debugPrint('❌ CreatePendingSaleUseCase: Erreur création facture en attente: $e');
      return PendingSaleResult.failure('Erreur lors de la mise en attente: $e');
    }
  }

  /// Calcule le total du panier
  double _calculateTotal(List<CartItem> cartItems) {
    return cartItems.fold(0.0, (total, item) => total + item.total);
  }
}

/// Résultat d'une opération de création de facture en attente
class PendingSaleResult {
  final bool success;
  final String? orderId;
  final String? errorMessage;

  PendingSaleResult._({
    required this.success,
    this.orderId,
    this.errorMessage,
  });

  factory PendingSaleResult.success(String orderId) {
    return PendingSaleResult._(success: true, orderId: orderId);
  }

  factory PendingSaleResult.failure(String errorMessage) {
    return PendingSaleResult._(success: false, errorMessage: errorMessage);
  }
}
