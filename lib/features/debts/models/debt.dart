import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';

import '../../sales/models/cart_item.dart';
import '../../inventory/models/product.dart';

enum ClientType {
  divers,
  professionnel,
}

class DebtAdapter extends TypeAdapter<Debt> {
  @override
  final int typeId = 11;

  @override
  Debt read(BinaryReader reader) {
    try {
      final numOfFields = reader.readByte();
      final fields = <int, dynamic>{};

      for (int i = 0; i < numOfFields; i++) {
        try {
          final fieldIndex = reader.readByte();
          final fieldValue = reader.read();
          fields[fieldIndex] = fieldValue;
        } catch (fieldError) {
          debugPrint('⚠️ DebtAdapter: Erreur lecture champ $i: $fieldError');
        }
      }

      return Debt.safe(
        id: _safeString(fields[0]),
        orderId: _safeString(fields[1]),
        items: _safeCartItemList(fields[2]),
        totalAmount: _safeDouble(fields[3]),
        createdAt: _safeDateTime(fields[4]),
        storeId: _safeString(fields[5]),
        commercialId: _safeString(fields[6]),
        clientName: _safeString(fields[7]),
        clientType: _safeString(fields[8]),
        status: _safeString(fields[9]),
        isSynced: _safeBool(fields[10]),
        paidSaleId: _safeString(fields[11]),
        cancelReason: _safeString(fields[12]),
      );
    } catch (e) {
      debugPrint('🚨 DebtAdapter: Erreur critique désérialisation, fallback: $e');
      return Debt.safe();
    }
  }

  @override
  void write(BinaryWriter writer, Debt obj) {
    try {
      writer
        ..writeByte(13)
        ..writeByte(0)
        ..write(obj.id)
        ..writeByte(1)
        ..write(obj.orderId)
        ..writeByte(2)
        ..write(obj.items)
        ..writeByte(3)
        ..write(obj.totalAmount)
        ..writeByte(4)
        ..write(obj.createdAt)
        ..writeByte(5)
        ..write(obj.storeId)
        ..writeByte(6)
        ..write(obj.commercialId)
        ..writeByte(7)
        ..write(obj.clientName)
        ..writeByte(8)
        ..write(obj.clientType)
        ..writeByte(9)
        ..write(obj.status)
        ..writeByte(10)
        ..write(obj.isSynced)
        ..writeByte(11)
        ..write(obj.paidSaleId)
        ..writeByte(12)
        ..write(obj.cancelReason);
    } catch (e) {
      debugPrint('❌ DebtAdapter: Erreur écriture: $e');
    }
  }

  String? _safeString(dynamic value) {
    if (value == null) return null;
    if (value is String) return value.isEmpty ? null : value;
    return value.toString().isEmpty ? null : value.toString();
  }

  double? _safeDouble(dynamic value) {
    if (value == null) return null;
    if (value is double) return value;
    if (value is int) return value.toDouble();
    if (value is String) {
      try {
        return double.parse(value);
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  DateTime? _safeDateTime(dynamic value) {
    if (value == null) return null;
    if (value is DateTime) return value;
    if (value is int) return DateTime.fromMillisecondsSinceEpoch(value);
    if (value is String) {
      try {
        return DateTime.parse(value);
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  bool? _safeBool(dynamic value) {
    if (value == null) return null;
    if (value is bool) return value;
    if (value is int) return value != 0;
    if (value is String) {
      final v = value.toLowerCase().trim();
      if (v == 'true' || v == '1') return true;
      if (v == 'false' || v == '0') return false;
    }
    return null;
  }

  List<CartItem>? _safeCartItemList(dynamic value) {
    if (value == null) return null;
    if (value is List<CartItem>) return value;
    if (value is List) {
      try {
        return value.cast<CartItem>();
      } catch (_) {
        debugPrint('⚠️ DebtAdapter: Impossible de convertir en List<CartItem>');
        return [];
      }
    }
    return [];
  }
}

class Debt {
  final String id;
  final String orderId;
  final List<CartItem> items;
  final double totalAmount;
  final DateTime createdAt;
  final String storeId;
  final String commercialId;
  final String clientName;
  /// Stocké comme String pour compatibilité Firestore/Hive.
  final String clientType;
  /// open | paid | cancelled
  final String status;
  final bool isSynced;
  /// Sale créée lors du paiement de la dette (Option B)
  final String? paidSaleId;

  /// Raison d'annulation si status == cancelled
  final String? cancelReason;

  Debt({
    required this.id,
    required this.orderId,
    required this.items,
    required this.totalAmount,
    required this.createdAt,
    required this.storeId,
    required this.commercialId,
    required this.clientName,
    required this.clientType,
    required this.status,
    required this.isSynced,
    this.paidSaleId,
    this.cancelReason,
  });

  Debt copyWith({
    String? id,
    String? orderId,
    List<CartItem>? items,
    double? totalAmount,
    DateTime? createdAt,
    String? storeId,
    String? commercialId,
    String? clientName,
    String? clientType,
    String? status,
    bool? isSynced,
    String? paidSaleId,
    String? cancelReason,
  }) {
    return Debt(
      id: id ?? this.id,
      orderId: orderId ?? this.orderId,
      items: items ?? this.items,
      totalAmount: totalAmount ?? this.totalAmount,
      createdAt: createdAt ?? this.createdAt,
      storeId: storeId ?? this.storeId,
      commercialId: commercialId ?? this.commercialId,
      clientName: clientName ?? this.clientName,
      clientType: clientType ?? this.clientType,
      status: status ?? this.status,
      isSynced: isSynced ?? this.isSynced,
      paidSaleId: paidSaleId ?? this.paidSaleId,
      cancelReason: cancelReason ?? this.cancelReason,
    );
  }

  factory Debt.safe({
    String? id,
    String? orderId,
    List<CartItem>? items,
    double? totalAmount,
    DateTime? createdAt,
    String? storeId,
    String? userId,
    String? commercialId,
    String? clientName,
    String? clientType,
    String? status,
    bool? isSynced,
    String? paidSaleId,
    String? cancelReason,
  }) {
    return Debt(
      id: id ?? '',
      orderId: orderId ?? '',
      items: items ?? [],
      totalAmount: totalAmount ?? 0.0,
      createdAt: createdAt ?? DateTime.now(),
      storeId: storeId ?? '',
      commercialId: commercialId ?? '',
      clientName: clientName ?? '',
      clientType: clientType ?? ClientType.divers.name,
      status: status ?? 'open',
      isSynced: isSynced ?? false,
      paidSaleId: paidSaleId,
      cancelReason: cancelReason,
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'orderId': orderId,
      'storeId': storeId,
      'commercialId': commercialId,
      'clientName': clientName,
      'clientType': clientType,
      'status': status,
      'totalAmount': totalAmount,
      'createdAt': Timestamp.fromDate(createdAt),
      if (paidSaleId != null) 'paidSaleId': paidSaleId,
      if (cancelReason != null) 'cancelReason': cancelReason,
      'items': items
          .map(
            (e) => {
              'productId': e.product.id,
              'sku': e.product.sku,
              'productName': e.product.name,
              'productCategory': e.product.category,
              'unitPrice': e.product.price,
              'costPrice': e.product.costPrice,
              'quantity': e.quantity,
            },
          )
          .toList(),
    };
  }

  factory Debt.fromFirestore(String id, Map<String, dynamic> data) {
    final rawItems = data['items'];
    final items = <CartItem>[];
    if (rawItems is List) {
      for (final it in rawItems) {
        if (it is! Map) continue;
        try {
          final m = Map<String, dynamic>.from(it);
          final productId = (m['productId'] ?? '').toString();
          final sku = (m['sku'] ?? '').toString();
          final name = (m['productName'] ?? '').toString();
          final category = (m['productCategory'] ?? 'Autres').toString();
          final unitPrice = (m['unitPrice'] is num)
              ? (m['unitPrice'] as num).toDouble()
              : 0.0;
          final costPrice = (m['costPrice'] is num)
              ? (m['costPrice'] as num).toDouble()
              : 0.0;
          final qty = (m['quantity'] is num) ? (m['quantity'] as num).toInt() : 0;

          final product = Product(
            id: productId,
            name: name,
            category: category,
            price: unitPrice,
            costPrice: costPrice,
            quantity: 0,
            storeId: (data['storeId'] ?? '').toString(),
            expirationDate: null,
            sku: sku,
          );
          items.add(CartItem(product: product, quantity: qty));
        } catch (_) {}
      }
    }

    final createdAtRaw = data['createdAt'];
    DateTime createdAt = DateTime.now();
    if (createdAtRaw is Timestamp) {
      createdAt = createdAtRaw.toDate();
    }

    return Debt(
      id: id,
      orderId: (data['orderId'] ?? '').toString(),
      items: items,
      totalAmount: (data['totalAmount'] is num)
          ? (data['totalAmount'] as num).toDouble()
          : 0.0,
      createdAt: createdAt,
      storeId: (data['storeId'] ?? '').toString(),
      commercialId: (data['commercialId'] ?? '').toString(),
      clientName: (data['clientName'] ?? '').toString(),
      clientType: (data['clientType'] ?? ClientType.divers.name).toString(),
      status: (data['status'] ?? 'open').toString(),
      isSynced: true,
      paidSaleId: data['paidSaleId']?.toString(),
      cancelReason: data['cancelReason']?.toString(),
    );
  }
}
