import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';
import '../../models/daily_sales.dart';
import '../../../../core/services/session_service.dart';
import '../../../../core/services/connectivity_service.dart';

class SalesTrackerService extends ChangeNotifier {
  final SessionService _sessionService;
  final ConnectivityService _connectivityService;
  final Box<DailySales> _dailySalesBox;

  SalesTrackerService(
    this._sessionService,
    this._connectivityService,
    this._dailySalesBox,
  );

  Stream<double> getTodaySalesStream() {
    return Stream<double>.periodic(const Duration(seconds: 30), (_) {
      return _calculateTodaySales();
    }).distinct();
  }

  double _calculateTodaySales() {
    try {
      final today = DateTime.now().toString().split(' ')[0]; // Format YYYY-MM-DD
      final todaySales = _dailySalesBox.values
          .where((sale) => sale.date == today)
          .fold(0.0, (sum, sale) => sum + sale.totalAmount);
      return todaySales;
    } catch (e) {
      debugPrint('Error calculating today sales: $e');
      return 0.0;
    }
  }

  Future<void> addDailySales(DailySales dailySales) async {
    try {
      await _dailySalesBox.put(dailySales.date, dailySales);
      notifyListeners();
    } catch (e) {
      debugPrint('Error adding daily sales: $e');
    }
  }

  DailySales? getDailySales(String date) {
    try {
      return _dailySalesBox.get(date);
    } catch (e) {
      debugPrint('Error getting daily sales for date $date: $e');
      return null;
    }
  }
}