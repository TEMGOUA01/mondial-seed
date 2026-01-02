// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'invoice_hive_model.dart';

// **************************************************************************
// TypeAdapterGenerator
// **************************************************************************

class InvoiceHiveModelAdapter extends TypeAdapter<InvoiceHiveModel> {
  @override
  final int typeId = 5;

  @override
  InvoiceHiveModel read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return InvoiceHiveModel(
      localId: fields[0] as String,
      invoiceId: fields[1] as String,
      orderId: fields[2] as String,
      storeId: fields[3] as String,
      customerName: fields[4] as String?,
      totalAmount: fields[5] as double,
      paymentMethod: fields[6] as String,
      status: fields[7] as String,
      createdAt: fields[8] as DateTime,
      paidAt: fields[9] as DateTime?,
      synced: fields[10] as bool,
    );
  }

  @override
  void write(BinaryWriter writer, InvoiceHiveModel obj) {
    writer
      ..writeByte(11)
      ..writeByte(0)
      ..write(obj.localId)
      ..writeByte(1)
      ..write(obj.invoiceId)
      ..writeByte(2)
      ..write(obj.orderId)
      ..writeByte(3)
      ..write(obj.storeId)
      ..writeByte(4)
      ..write(obj.customerName)
      ..writeByte(5)
      ..write(obj.totalAmount)
      ..writeByte(6)
      ..write(obj.paymentMethod)
      ..writeByte(7)
      ..write(obj.status)
      ..writeByte(8)
      ..write(obj.createdAt)
      ..writeByte(9)
      ..write(obj.paidAt)
      ..writeByte(10)
      ..write(obj.synced);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is InvoiceHiveModelAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}
