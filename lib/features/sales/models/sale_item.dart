class SaleItem {
  final String id;
  final String saleId;
  final String productId;
  final String productName;
  final String productCategory;
  final int quantity;
  final double unitPrice;
  final double totalPrice;
  final String storeId;

  SaleItem({
    required this.id,
    required this.saleId,
    required this.productId,
    required this.productName,
    required this.productCategory,
    required this.quantity,
    required this.unitPrice,
    required this.totalPrice,
    required this.storeId,
  });

  factory SaleItem.fromFirestore(Map<String, dynamic> data, String id) {
    return SaleItem(
      id: id,
      saleId: data['saleId'] ?? '',
      productId: data['productId'] ?? '',
      productName: data['productName'] ?? '',
      productCategory: data['productCategory'] ?? '',
      quantity: data['quantity'] as int? ?? 0,
      unitPrice: (data['unitPrice'] as num?)?.toDouble() ?? 0.0,
      totalPrice: (data['totalPrice'] as num?)?.toDouble() ?? 0.0,
      storeId: data['storeId'] ?? '',
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'saleId': saleId,
      'productId': productId,
      'productName': productName,
      'productCategory': productCategory,
      'quantity': quantity,
      'unitPrice': unitPrice,
      'totalPrice': totalPrice,
      'storeId': storeId,
    };
  }
}
