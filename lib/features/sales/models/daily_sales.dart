import 'package:hive_flutter/hive_flutter.dart';

part 'daily_sales.g.dart';

@HiveType(typeId: 5)
class DailySales {
  @HiveField(0)
  final String date;

  @HiveField(1)
  final double totalAmount;

  @HiveField(2)
  final int orderCount;

  @HiveField(3)
  final DateTime lastUpdated;

  @HiveField(4)
  final bool isSynced;

  DailySales({
    required this.date,
    required this.totalAmount,
    required this.orderCount,
    required this.lastUpdated,
    this.isSynced = false,
  });
}
