import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../../../core/services/session_service.dart';

class MarginReportService {
  final FirebaseFirestore _firestore;
  final SessionService _sessionService;

  // Cache pour les noms des commerciaux
  final Map<String, String> _userNamesCache = {};

  MarginReportService(this._firestore, this._sessionService);

  Future<Map<String, String>> _fetchUserNames(Set<String> userIds) async {
    final ids = userIds.where((e) => e.isNotEmpty && e != 'unknown').toList();
    if (ids.isEmpty) return <String, String>{};

    final Map<String, String> result = {};

    // Filtrer les IDs déjà en cache
    final uncachedIds = ids
        .where((id) => !_userNamesCache.containsKey(id))
        .toSet();

    // Ajouter les valeurs en cache au résultat
    for (final id in ids) {
      if (_userNamesCache.containsKey(id)) {
        result[id] = _userNamesCache[id]!;
      }
    }

    if (uncachedIds.isNotEmpty) {
      // Récupérer les données non mises en cache
      for (int i = 0; i < uncachedIds.length; i += 10) {
        final chunk = uncachedIds.toList().sublist(
          i,
          (i + 10 > uncachedIds.length) ? uncachedIds.length : i + 10,
        );
        final snap = await _firestore
            .collection('users')
            .where(FieldPath.documentId, whereIn: chunk)
            .get();

        for (final doc in snap.docs) {
          final data = doc.data();
          final name =
              (data['name'] ?? data['displayName'] ?? data['fullName'] ?? '')
                  .toString();
          if (name.trim().isNotEmpty) {
            final userId = doc.id;
            result[userId] = name.trim();
            _userNamesCache[userId] = name.trim(); // Mettre à jour le cache
          }
        }
      }
    }

    return result;
  }

  Stream<Map<String, dynamic>> getMarginReportStream(
    DateTime selectedMonth, {
    String? storeIdOverride,
  }) {
    final storeId = (storeIdOverride ?? _sessionService.currentUserStoreId);
    if (storeId == null || storeId.isEmpty) {
      return Stream.value(_empty());
    }

    final start = DateTime.utc(selectedMonth.year, selectedMonth.month, 1);
    final end = DateTime.utc(selectedMonth.year, selectedMonth.month + 1, 1);

    final saleItemsQuery = _firestore
        .collection('sale_items')
        .where('storeId', isEqualTo: storeId)
        .where('createdAt', isGreaterThanOrEqualTo: Timestamp.fromDate(start))
        .where('createdAt', isLessThan: Timestamp.fromDate(end));

    final debtsQuery = _firestore
        .collection('debts')
        .where('storeId', isEqualTo: storeId)
        .where('createdAt', isGreaterThanOrEqualTo: Timestamp.fromDate(start))
        .where('createdAt', isLessThan: Timestamp.fromDate(end));

    return saleItemsQuery
        .snapshots()
        .asyncMap((saleSnap) async {
          final byCommercial = <String, Map<String, double>>{};
          double totalRevenue = 0.0;
          double totalCost = 0.0;

          final Set<String> commercialIds = {};

          for (final doc in saleSnap.docs) {
            final d = doc.data();
            final commercialId = (d['commercialId'] ?? '').toString();
            commercialIds.add(commercialId.isEmpty ? 'unknown' : commercialId);
            final qty = (d['quantity'] is num)
                ? (d['quantity'] as num).toDouble()
                : 0.0;
            final unitPrice = (d['unitPrice'] is num)
                ? (d['unitPrice'] as num).toDouble()
                : 0.0;
            final costPrice = (d['costPrice'] is num)
                ? (d['costPrice'] as num).toDouble()
                : 0.0;

            final revenue = qty * unitPrice;
            final cost = qty * costPrice;

            totalRevenue += revenue;
            totalCost += cost;

            final bucket = byCommercial.putIfAbsent(
              commercialId.isEmpty ? 'unknown' : commercialId,
              () => {
                'revenue': 0.0,
                'cost': 0.0,
                'margin': 0.0,
                'marginPercentage': 0.0,
              },
            );
            bucket['revenue'] = (bucket['revenue'] ?? 0.0) + revenue;
            bucket['cost'] = (bucket['cost'] ?? 0.0) + cost;
            bucket['margin'] =
                (bucket['revenue'] ?? 0.0) - (bucket['cost'] ?? 0.0);
            // Calculer le pourcentage de marge
            final currentRevenue = bucket['revenue'] ?? 0.0;
            final currentCost = bucket['cost'] ?? 0.0;
            if (currentRevenue > 0) {
              bucket['marginPercentage'] =
                  ((currentRevenue - currentCost) / currentRevenue) * 100;
            } else {
              bucket['marginPercentage'] = 0.0;
            }
          }

          final debtsSnap = await debtsQuery.get();
          final debtByCommercial = <String, double>{};
          double totalDebt = 0.0;

          for (final doc in debtsSnap.docs) {
            final d = doc.data();
            final commercialId = (d['commercialId'] ?? '').toString();
            commercialIds.add(commercialId.isEmpty ? 'unknown' : commercialId);
            final amount = (d['totalAmount'] is num)
                ? (d['totalAmount'] as num).toDouble()
                : 0.0;
            final status = (d['status'] ?? '').toString();
            if (status.isNotEmpty && status != 'open') {
              continue;
            }

            totalDebt += amount;
            final key = commercialId.isEmpty ? 'unknown' : commercialId;
            debtByCommercial[key] = (debtByCommercial[key] ?? 0.0) + amount;
          }

          final commercialNames = await _fetchUserNames(commercialIds);

          return {
            'storeId': storeId,
            'start': start,
            'end': end,
            'totalRevenue': totalRevenue,
            'totalCost': totalCost,
            'totalMargin': totalRevenue - totalCost,
            'byCommercial': byCommercial,
            'totalDebt': totalDebt,
            'debtByCommercial': debtByCommercial,
            'commercialNames': commercialNames,
          };
        })
        .handleError((e) {
          debugPrint('❌ MarginReportService: $e');
          return _empty();
        });
  }

  Map<String, dynamic> _empty() {
    return {
      'totalRevenue': 0.0,
      'totalCost': 0.0,
      'totalMargin': 0.0,
      'byCommercial': <String, Map<String, double>>{},
      'totalDebt': 0.0,
      'debtByCommercial': <String, double>{},
      'commercialNames': <String, String>{},
    };
  }
}
