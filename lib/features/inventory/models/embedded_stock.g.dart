// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'embedded_stock.dart';

// **************************************************************************
// TypeAdapterGenerator
// **************************************************************************

class EmbeddedStockAdapter extends TypeAdapter<EmbeddedStock> {
  @override
  final int typeId = 8;

  @override
  EmbeddedStock read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return EmbeddedStock(
      id: fields[0] as String,
      productId: fields[1] as String,
      productName: fields[2] as String,
      storeId: fields[3] as String,
      userId: fields[4] as String,
      loadedQty: fields[5] as int,
      currentQty: fields[6] as int,
      returnedQty: fields[7] as int,
      loadedAt: fields[8] as DateTime,
      unloadedAt: fields[9] as DateTime?,
      isActive: fields[10] as bool,
      notes: fields[11] as String?,
    );
  }

  @override
  void write(BinaryWriter writer, EmbeddedStock obj) {
    writer
      ..writeByte(12)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.productId)
      ..writeByte(2)
      ..write(obj.productName)
      ..writeByte(3)
      ..write(obj.storeId)
      ..writeByte(4)
      ..write(obj.userId)
      ..writeByte(5)
      ..write(obj.loadedQty)
      ..writeByte(6)
      ..write(obj.currentQty)
      ..writeByte(7)
      ..write(obj.returnedQty)
      ..writeByte(8)
      ..write(obj.loadedAt)
      ..writeByte(9)
      ..write(obj.unloadedAt)
      ..writeByte(10)
      ..write(obj.isActive)
      ..writeByte(11)
      ..write(obj.notes);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is EmbeddedStockAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}
