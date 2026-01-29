import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/services/session_service.dart';
import '../stores/models/store.dart';
import '../stores/services/store_service.dart';
import 'services/margin_report_service.dart';

class MarginReportScreen extends StatefulWidget {
  const MarginReportScreen({super.key});

  @override
  State<MarginReportScreen> createState() => _MarginReportScreenState();
}

class _MarginReportScreenState extends State<MarginReportScreen> {
  late DateTime _selectedMonth;

  String? _selectedStoreId;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedMonth = DateTime(now.year, now.month, 1);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final session = context.read<SessionService>();
      if (!session.canViewGlobalStock) {
        setState(() {
          _selectedStoreId = session.currentUserStoreId;
        });
      } else {
        unawaited(() async {
          try {
            final storeService = context.read<StoreService>();
            await storeService.syncStoresOnce();
            final stores = await storeService.watchStores(activeOnly: true).first;
            if (!mounted) return;
            if ((_selectedStoreId == null || _selectedStoreId!.trim().isEmpty) &&
                stores.isNotEmpty) {
              setState(() {
                _selectedStoreId = stores.first.id;
              });
            }
          } catch (_) {
            // ignore
          }
        }());
      }
    });
  }

  String? _effectiveStoreId(SessionService session) {
    if (!session.canViewGlobalStock) return session.currentUserStoreId;
    final s = (_selectedStoreId ?? '').trim();
    return s.isEmpty ? null : s;
  }

  Widget _buildStoreSelectorIfBoss() {
    final session = context.watch<SessionService>();
    if (!session.canViewGlobalStock) {
      return const SizedBox.shrink();
    }

    final storeService = context.read<StoreService>();

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppTheme.spacingL,
        AppTheme.spacingL,
        AppTheme.spacingL,
        0,
      ),
      child: StreamBuilder<List<Store>>(
        stream: storeService.watchStores(activeOnly: true),
        initialData: const <Store>[],
        builder: (context, snapshot) {
          final stores = snapshot.data ?? const <Store>[];
          final items = stores
              .map(
                (s) => DropdownMenuItem<String>(
                  value: s.id,
                  child: Text(s.name),
                ),
              )
              .toList();

          final selectedId = _selectedStoreId;
          final canUseSelected = selectedId != null &&
              selectedId.isNotEmpty &&
              items.any((e) => e.value == selectedId);

          if ((_selectedStoreId == null || _selectedStoreId!.trim().isEmpty) &&
              stores.isNotEmpty) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              if (_selectedStoreId != null && _selectedStoreId!.trim().isNotEmpty) {
                return;
              }
              setState(() {
                _selectedStoreId = stores.first.id;
              });
            });
          }

          return DropdownButtonFormField<String>(
            key: ValueKey<String>('margin_store_${canUseSelected ? selectedId : 'none'}'),
            initialValue: canUseSelected ? selectedId : null,
            decoration: const InputDecoration(
              labelText: 'Magasin',
              border: OutlineInputBorder(),
            ),
            items: items,
            onChanged: (v) {
              setState(() {
                _selectedStoreId = v;
              });
            },
          );
        },
      ),
    );
  }

  String _formatCFA(double amount) {
    final formatted = amount.toStringAsFixed(0);
    final buffer = StringBuffer();
    final length = formatted.length;

    for (int i = 0; i < length; i++) {
      if (i > 0 && (length - i) % 3 == 0) {
        buffer.write(' ');
      }
      buffer.write(formatted[i]);
    }

    return '${buffer.toString()} CFA';
  }

  String _formatMonthYear(DateTime date) {
    final months = [
      'Janvier',
      'Février',
      'Mars',
      'Avril',
      'Mai',
      'Juin',
      'Juillet',
      'Août',
      'Septembre',
      'Octobre',
      'Novembre',
      'Décembre',
    ];
    return '${months[date.month - 1]} ${date.year}';
  }

  Future<void> _selectMonth(BuildContext context) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _selectedMonth,
      firstDate: DateTime(2024, 1),
      lastDate: DateTime.now(),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: AppTheme.emeraldGreen,
              onPrimary: Colors.white,
              surface: Colors.white,
              onSurface: Colors.black,
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null && picked != _selectedMonth) {
      setState(() {
        _selectedMonth = DateTime(picked.year, picked.month, 1);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionService>();
    final storeId = _effectiveStoreId(session);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Rapport Marges'),
        backgroundColor: AppTheme.emeraldGreen,
        foregroundColor: Colors.white,
        actions: [
          TextButton.icon(
            onPressed: () => _selectMonth(context),
            icon: const Icon(Icons.calendar_month, color: Colors.white),
            label: Text(
              _formatMonthYear(_selectedMonth),
              style: const TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
      body: storeId == null || storeId.isEmpty
          ? Column(
              children: [
                _buildStoreSelectorIfBoss(),
                const Expanded(
                  child: Center(child: Text('Sélectionnez un magasin pour voir le rapport')),
                ),
              ],
            )
          : Column(
              children: [
                _buildStoreSelectorIfBoss(),
                Expanded(
                  child: StreamBuilder<Map<String, dynamic>>(
                    stream: context.read<MarginReportService>().getMarginReportStream(
                      _selectedMonth,
                      storeIdOverride: storeId,
                    ),
                    builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(child: Text('Erreur: ${snapshot.error}'));
                }

                if (snapshot.connectionState == ConnectionState.waiting &&
                    !snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }

                final data = snapshot.data ?? const <String, dynamic>{};
                final totalRevenue = (data['totalRevenue'] is num)
                    ? (data['totalRevenue'] as num).toDouble()
                    : 0.0;
                final totalCost = (data['totalCost'] is num)
                    ? (data['totalCost'] as num).toDouble()
                    : 0.0;
                final totalMargin = (data['totalMargin'] is num)
                    ? (data['totalMargin'] as num).toDouble()
                    : 0.0;
                final totalDebt = (data['totalDebt'] is num)
                    ? (data['totalDebt'] as num).toDouble()
                    : 0.0;

                final byCommercial =
                    (data['byCommercial'] is Map<String, dynamic>)
                    ? (data['byCommercial'] as Map<String, dynamic>)
                    : <String, dynamic>{};

                final debtByCommercial =
                    (data['debtByCommercial'] is Map<String, dynamic>)
                    ? (data['debtByCommercial'] as Map<String, dynamic>)
                    : <String, dynamic>{};

                final commercialNames =
                    (data['commercialNames'] is Map<String, dynamic>)
                    ? (data['commercialNames'] as Map<String, dynamic>).map(
                        (k, v) => MapEntry(k, v.toString()),
                      )
                    : <String, String>{};

                final commercialRows = byCommercial.entries.map((e) {
                  final id = e.key;
                  final v = e.value;
                  final map = (v is Map) ? Map<String, dynamic>.from(v) : {};
                  final revenue = (map['revenue'] is num)
                      ? (map['revenue'] as num).toDouble()
                      : 0.0;
                  final cost = (map['cost'] is num)
                      ? (map['cost'] as num).toDouble()
                      : 0.0;
                  final margin = (map['margin'] is num)
                      ? (map['margin'] as num).toDouble()
                      : (revenue - cost);
                  final marginPercentage = (map['marginPercentage'] is num)
                      ? (map['marginPercentage'] as num).toDouble()
                      : 0.0;
                  final debt = (debtByCommercial[id] is num)
                      ? (debtByCommercial[id] as num).toDouble()
                      : 0.0;

                  final displayName = commercialNames[id];
                  final title = displayName == null || displayName.isEmpty
                      ? (id.isEmpty ? 'unknown' : id)
                      : '$displayName ($id)';

                  return (
                    id: id,
                    title: title,
                    revenue: revenue,
                    cost: cost,
                    margin: margin,
                    marginPercentage: marginPercentage,
                    debt: debt,
                  );
                }).toList();

                commercialRows.sort((a, b) {
                  final aUnknown = a.id.isEmpty || a.id == 'unknown';
                  final bUnknown = b.id.isEmpty || b.id == 'unknown';
                  if (aUnknown != bUnknown) return aUnknown ? 1 : -1;
                  return b.margin.compareTo(a.margin);
                });

                return ListView(
                  padding: const EdgeInsets.all(AppTheme.spacingL),
                  children: [
                    _MetricCard(
                      title: 'Chiffre d\'affaires',
                      value: _formatCFA(totalRevenue),
                      color: AppTheme.emeraldGreen,
                    ),
                    const SizedBox(height: AppTheme.spacingM),
                    _MetricCard(
                      title: 'Coût total',
                      value: _formatCFA(totalCost),
                      color: Colors.orange,
                    ),
                    const SizedBox(height: AppTheme.spacingM),
                    _MetricCard(
                      title: 'Marge',
                      value: _formatCFA(totalMargin),
                      color: totalMargin >= 0 ? Colors.blue : Colors.red,
                    ),
                    const SizedBox(height: AppTheme.spacingM),
                    _MetricCard(
                      title: 'Dettes (open)',
                      value: _formatCFA(totalDebt),
                      color: Colors.purple,
                    ),
                    const SizedBox(height: AppTheme.spacingL),
                    const Text(
                      'Par commercial',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: AppTheme.spacingM),
                    ...commercialRows.map((row) {
                      return Card(
                        child: ListTile(
                          title: Text(row.title),
                          trailing: row.debt > 0
                              ? Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.purple.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    'Dette: ${_formatCFA(row.debt)}',
                                    style: const TextStyle(
                                      color: Colors.purple,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                )
                              : null,
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('CA: ${_formatCFA(row.revenue)}'),
                              Text('Coût: ${_formatCFA(row.cost)}'),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'Marge: ${_formatCFA(row.margin)}',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        color: row.margin >= 0
                                            ? Colors.blue
                                            : Colors.red,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    '(${row.marginPercentage.toStringAsFixed(1)}%)',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: row.marginPercentage >= 0
                                          ? Colors.green
                                          : Colors.red,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                  ],
                );
                    },
                  ),
                ),
              ],
            ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  final String title;
  final String value;
  final Color color;

  const _MetricCard({
    required this.title,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppTheme.spacingL),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(color: Colors.grey)),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
