// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'daily_sales.dart';

// **************************************************************************
// TypeAdapterGenerator
// **************************************************************************

class DailySalesAdapter extends TypeAdapter<DailySales> {
  @override
  final int typeId = 5;

  @override
  DailySales read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return DailySales(
      date: fields[0] as String,
      totalAmount: fields[1] as double,
      orderCount: fields[2] as int,
      lastUpdated: fields[3] as DateTime,
      isSynced: fields[4] as bool,
    );
  }

  @override
  void write(BinaryWriter writer, DailySales obj) {
    writer
      ..writeByte(5)
      ..writeByte(0)
      ..write(obj.date)
      ..writeByte(1)
      ..write(obj.totalAmount)
      ..writeByte(2)
      ..write(obj.orderCount)
      ..writeByte(3)
      ..write(obj.lastUpdated)
      ..writeByte(4)
      ..write(obj.isSynced);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DailySalesAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}
