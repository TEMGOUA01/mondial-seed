import 'package:flutter/foundation.dart';
import 'package:untitled/features/sales/models/cart_item.dart';
import '../interfaces/i_product_repository.dart';
import '../interfaces/i_order_repository.dart';
import '../interfaces/i_invoice_repository.dart';
import '../interfaces/i_sale_repository.dart';

/// CONSTANTES POUR ÉVITER LES STRINGS HARD-CODÉS
class SaleConstants {
  static const String orderTypeSale = 'sale';
  static const String orderStatusPaid = 'paid';
  static const String invoiceStatusPaid = 'paid';
}

/// UseCase pour créer une vente
/// Contient toute la logique métier de création d'une vente
/// SUIT LES PRINCIPES CLEAN ARCHITECTURE:
/// ✅ Logique métier pure (pas d'accès direct aux données)
/// ✅ Dépendances injectées via interfaces
/// ✅ Séparation claire des responsabilités
/// ✅ Testable unitairement
class CreateSaleUseCase {
  final IProductRepository _productRepository;
  final IOrderRepository _orderRepository;
  final IInvoiceRepository _invoiceRepository;
  final ISaleRepository _saleRepository;

  CreateSaleUseCase(
    this._productRepository,
    this._orderRepository,
    this._invoiceRepository,
    this._saleRepository,
  );

  /// Crée une vente avec tous ses éléments (stock, commande, facture)
  /// PRINCIPES CLEAN ARCHITECTURE RESPECTÉS:
  /// - Logique métier orchestrée via repositories
  /// - Pas d'accès direct aux frameworks (Firestore)
  /// - Gestion d'erreur centralisée
  /// - Séparation online/offline
  Future<SaleResult> execute({
    required List<CartItem> cartItems,
    required String userId,
    required String storeId,
    required String paymentMethod,
    required bool isOnline,
  }) async {
    try {
      // 1. Valider le stock disponible
      final stockValidation = await _validateStock(cartItems, storeId);
      if (!stockValidation.isValid) {
        return SaleResult.failure(
          stockValidation.errorMessage ?? 'Erreur de validation du stock',
        );
      }

      final total = _calculateTotal(cartItems);

      if (isOnline) {
        return await _createOnlineSale(
          cartItems: cartItems,
          userId: userId,
          storeId: storeId,
          paymentMethod: paymentMethod,
          total: total,
        );
      } else {
        return await _createOfflineSale(
          cartItems: cartItems,
          userId: userId,
          storeId: storeId,
          paymentMethod: paymentMethod,
          total: total,
        );
      }
    } catch (e) {
      debugPrint(
        '❌ CreateSaleUseCase: Erreur lors de la création de vente: $e',
      );
      return SaleResult.failure('Erreur lors de la création de la vente: $e');
    }
  }

  /// Valide que le stock est suffisant pour tous les articles du panier
  Future<StockValidationResult> _validateStock(
    List<CartItem> cartItems,
    String storeId,
  ) async {
    debugPrint(
      '🔍 CreateSaleUseCase: Validation du stock pour ${cartItems.length} articles',
    );

    for (final cartItem in cartItems) {
      final productId = cartItem.product.id;
      final productName = cartItem.product.name;
      final requestedQuantity = cartItem.quantity;

      final availableStock = await _productRepository.calculateCurrentStock(
        productId,
        storeId,
      );

      if (requestedQuantity > availableStock) {
        final errorMsg =
            'Stock insuffisant pour "$productName". '
            'Demandé: $requestedQuantity, Disponible: $availableStock';

        debugPrint('🚫 CreateSaleUseCase: $errorMsg');
        return StockValidationResult.failure(errorMsg);
      }

      debugPrint(
        '✅ CreateSaleUseCase: Stock OK pour $productName ($requestedQuantity ≤ $availableStock)',
      );
    }

    debugPrint('✅ CreateSaleUseCase: Validation stock complète réussie');
    return StockValidationResult.success();
  }

  /// Calcule le total du panier
  double _calculateTotal(List<CartItem> cartItems) {
    return cartItems.fold(0.0, (total, item) => total + item.total);
  }

  /// Crée une vente en ligne (avec synchronisation immédiate)
  /// DÉLÈGUE à ISaleRepository pour l'accès Firestore
  Future<SaleResult> _createOnlineSale({
    required List<CartItem> cartItems,
    required String userId,
    required String storeId,
    required String paymentMethod,
    required double total,
  }) async {
    try {
      // 1. Créer la vente via repository (gère Firestore + mouvements de stock)
      final saleId = await _saleRepository.createOnlineSale(
        storeId: storeId,
        userId: userId,
        cartItems: cartItems,
        totalAmount: total,
        createdAt: DateTime.now(),
      );

      // 2. Créer automatiquement une commande associée
      final orderId = await _orderRepository.createOrder(
        type: SaleConstants.orderTypeSale,
        storeId: storeId,
        totalAmount: total,
        status: SaleConstants.orderStatusPaid,
      );

      // 3. Créer la facture associée
      final order = await _orderRepository.getOrderById(orderId);
      if (order != null) {
        try {
          final invoiceId = await _invoiceRepository.createInvoiceFromOrder(
            order,
            paymentMethod: paymentMethod.toLowerCase(),
            status: SaleConstants.invoiceStatusPaid,
          );
          debugPrint(
            '✅ CreateSaleUseCase: Facture créée automatiquement: $invoiceId',
          );
        } catch (e) {
          debugPrint('❌ CreateSaleUseCase: Erreur création facture: $e');
          // Continue même si la facture échoue
        }
      }

      // 4. Mettre à jour les métriques du dashboard
      await _productRepository.updateDashboardMetrics(storeId);

      debugPrint('✅ CreateSaleUseCase: Vente en ligne créée avec succès');
      return SaleResult.success(saleId);
    } catch (e) {
      debugPrint('❌ CreateSaleUseCase: Erreur vente en ligne: $e');
      return SaleResult.failure('Erreur lors de l\'encaissement: $e');
    }
  }

  /// Crée une vente hors ligne (stockée localement en attente)
  /// DÉLÈGUE à ISaleRepository pour la logique spécifique offline
  Future<SaleResult> _createOfflineSale({
    required List<CartItem> cartItems,
    required String userId,
    required String storeId,
    required String paymentMethod,
    required double total,
  }) async {
    try {
      // Déléguer la création de vente offline au repository
      final saleId = await _saleRepository.createOfflineSale(
        storeId: storeId,
        userId: userId,
        cartItems: cartItems,
        totalAmount: total,
      );

      // Créer la commande hors ligne
      await _orderRepository.createOrder(
        type: SaleConstants.orderTypeSale,
        storeId: storeId,
        totalAmount: total,
      );

      // Mettre à jour les métriques du dashboard
      await _productRepository.updateDashboardMetrics(storeId);

      debugPrint('✅ CreateSaleUseCase: Vente hors ligne créée avec succès');
      return SaleResult.success(saleId);
    } catch (e) {
      debugPrint('❌ CreateSaleUseCase: Erreur vente hors ligne: $e');
      return SaleResult.failure('Erreur lors de la sauvegarde offline: $e');
    }
  }
}

/// Résultat d'une opération de vente
class SaleResult {
  final bool success;
  final String? saleId;
  final String? errorMessage;

  SaleResult._({required this.success, this.saleId, this.errorMessage});

  factory SaleResult.success(String saleId) {
    return SaleResult._(success: true, saleId: saleId);
  }

  factory SaleResult.failure(String errorMessage) {
    return SaleResult._(success: false, errorMessage: errorMessage);
  }
}

/// Résultat de validation du stock
class StockValidationResult {
  final bool isValid;
  final String? errorMessage;

  StockValidationResult._({required this.isValid, this.errorMessage});

  factory StockValidationResult.success() {
    return StockValidationResult._(isValid: true);
  }

  factory StockValidationResult.failure(String errorMessage) {
    return StockValidationResult._(isValid: false, errorMessage: errorMessage);
  }
}
