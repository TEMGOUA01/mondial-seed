import 'package:hive/hive.dart';

import 'store.dart';

class StoreAdapter extends TypeAdapter<Store> {
  @override
  final int typeId = 7;

  @override
  Store read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };

    return Store(
      id: fields[0] as String,
      name: fields[1] as String,
      address: fields[2] as String,
      managerName: fields[3] as String,
      createdAt: fields[4] as DateTime,
      isActive: fields[5] as bool,
      isWarehouse: (fields[6] as bool?) ?? false,
      isConsignment: (fields[7] as bool?) ?? false,
    );
  }

  @override
  void write(BinaryWriter writer, Store obj) {
    writer
      ..writeByte(8)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.name)
      ..writeByte(2)
      ..write(obj.address)
      ..writeByte(3)
      ..write(obj.managerName)
      ..writeByte(4)
      ..write(obj.createdAt)
      ..writeByte(5)
      ..write(obj.isActive)
      ..writeByte(6)
      ..write(obj.isWarehouse)
      ..writeByte(7)
      ..write(obj.isConsignment);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is StoreAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}
