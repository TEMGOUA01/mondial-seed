import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';

import 'inventory_item.dart';

class InventoryItemAdapter extends TypeAdapter<InventoryItem> {
  @override
  final int typeId = 9;

  @override
  InventoryItem read(BinaryReader reader) {
    try {
      final fieldCount = reader.readByte();
      final fields = <int, dynamic>{
        for (int i = 0; i < fieldCount; i++) reader.readByte(): reader.read(),
      };

      return InventoryItem(
        id: fields[0]?.toString() ?? '',
        productId: fields[1]?.toString() ?? '',
        storeId: fields[2]?.toString() ?? '',
        quantity: (fields[3] is num) ? (fields[3] as num).toInt() : 0,
        updatedAt: fields[4] as DateTime?,
      );
    } catch (e) {
      debugPrint('⚠️ InventoryItemAdapter: read error: $e');
      return const InventoryItem(
        id: '',
        productId: '',
        storeId: '',
        quantity: 0,
      );
    }
  }

  @override
  void write(BinaryWriter writer, InventoryItem obj) {
    writer
      ..writeByte(5)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.productId)
      ..writeByte(2)
      ..write(obj.storeId)
      ..writeByte(3)
      ..write(obj.quantity)
      ..writeByte(4)
      ..write(obj.updatedAt);
  }
}
