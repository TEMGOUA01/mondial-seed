import 'package:hive/hive.dart';
import 'stock_movement.dart';

/// Hive TypeAdapter for StockMovement
class StockMovementAdapter extends TypeAdapter<StockMovement> {
  @override
  final int typeId = 6; // Ensure this ID is unique in your project

  @override
  StockMovement read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };

    return StockMovement(
      id: fields[0] as String,
      productId: fields[1] as String,
      storeId: fields[2] as String,
      type: StockMovementType.values[fields[3] as int],
      quantity: fields[4] as int,
      previousQuantity: fields[5] as int,
      newQuantity: fields[6] as int,
      createdBy: fields[7] as String,
      createdAt: fields[8] as DateTime,
      comment: fields[9] as String?,
    );
  }

  @override
  void write(BinaryWriter writer, StockMovement obj) {
    writer
      ..writeByte(10)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.productId)
      ..writeByte(2)
      ..write(obj.storeId)
      ..writeByte(3)
      ..write(obj.type.index)
      ..writeByte(4)
      ..write(obj.quantity)
      ..writeByte(5)
      ..write(obj.previousQuantity)
      ..writeByte(6)
      ..write(obj.newQuantity)
      ..writeByte(7)
      ..write(obj.createdBy)
      ..writeByte(8)
      ..write(obj.createdAt)
      ..writeByte(9)
      ..write(obj.comment);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is StockMovementAdapter && runtimeType == other.runtimeType && typeId == other.typeId;
}
