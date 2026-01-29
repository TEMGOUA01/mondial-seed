import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:untitled/core/theme/app_theme.dart';
import 'package:untitled/features/reports/services/reports_service.dart';
import 'package:untitled/core/services/session_service.dart';
import 'package:untitled/core/services/connectivity_service.dart';
import 'package:untitled/core/widgets/sync_status_indicator.dart';
import 'package:untitled/features/inventory/services/product_service.dart';
import 'package:untitled/features/stores/models/store.dart';
import 'package:untitled/features/stores/services/store_service.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:untitled/app/routes/app_routes.dart';

/// Écran des rapports et statistiques
/// Affiche les métriques importantes du magasin avec graphiques
class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  static const bool _verboseLogs = false;
  /// Mois sélectionné pour les rapports (défaut : mois actuel)
  late DateTime _selectedMonth;

  String? _selectedStoreId;

  /// Formate un montant en CFA avec séparateur de milliers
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

  /// Ouvre le sélecteur de mois
  Future<void> _selectMonth(BuildContext context) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _selectedMonth,
      firstDate: DateTime(2024, 1), // Date de début arbitraire
      lastDate: DateTime.now(),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: Color(0xFF22C55E), // AppTheme.emeraldGreen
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
        // Garder seulement l'année et le mois, pas le jour
        _selectedMonth = DateTime(picked.year, picked.month, 1);
        debugPrint('📅 [SCREEN] Nouveau mois sélectionné: $_selectedMonth');
      });
    }
  }

  @override
  void initState() {
    super.initState();
    // Initialiser avec le mois actuel
    final now = DateTime.now();
    _selectedMonth = DateTime(now.year, now.month, 1);
    if (_verboseLogs) {
      debugPrint('📅 [SCREEN] Mois initial sélectionné: $_selectedMonth');
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final session = context.read<SessionService>();
      if (!session.canViewGlobalStock) {
        setState(() {
          _selectedStoreId = session.currentUserStoreId;
        });
      } else {
        // Assurer que la liste des magasins est disponible + pré-sélectionner un magasin
        // pour que le Stream des rapports démarre immédiatement.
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
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: StreamBuilder<List<Store>>(
        stream: storeService.watchStores(activeOnly: false),
        initialData: const <Store>[],
        builder: (context, snapshot) {
          final stores = snapshot.data ?? const <Store>[];
          final items = stores
              .map(
                (s) => DropdownMenuItem<String>(
                  value: s.id,
                  child: Text(s.isActive ? s.name : '${s.name} (inactif)'),
                ),
              )
              .toList();

          final selectedId = _selectedStoreId;
          final canUseSelected = selectedId != null &&
              selectedId.isNotEmpty &&
              items.any((e) => e.value == selectedId);

          // Auto-sélection du 1er magasin actif si rien n'est choisi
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
            key: ValueKey<String>('report_store_${canUseSelected ? selectedId : 'none'}'),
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

  Widget _buildQuickActions() {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          OutlinedButton.icon(
            onPressed: () => Navigator.of(context).pushNamed(AppRoutes.debts),
            icon: const Icon(Icons.payments),
            label: const Text('Dettes'),
          ),
          if (context.read<SessionService>().canViewMargins)
            OutlinedButton.icon(
              onPressed: () =>
                  Navigator.of(context).pushNamed(AppRoutes.marginReports),
              icon: const Icon(Icons.pie_chart),
              label: const Text('Marges'),
            ),
          Builder(
            builder: (context) {
              final session = context.read<SessionService>();
              final canSee = session.canManageStores || session.canViewGlobalStock;
              if (!canSee) return const SizedBox.shrink();
              return OutlinedButton.icon(
                onPressed: () => Navigator.of(context)
                    .pushNamed(AppRoutes.consignmentRegularization),
                icon: const Icon(Icons.rule_folder),
                label: const Text('Régularisation'),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildReportContent() {
    final reportsService = context.read<ReportsService>();

    final sessionService = context.read<SessionService>();
    final effectiveStoreId = _effectiveStoreId(sessionService);

    if (sessionService.canViewGlobalStock &&
        (effectiveStoreId == null || effectiveStoreId.isEmpty)) {
      return Column(
        children: [
          _buildStoreSelectorIfBoss(),
          const Expanded(
            child: Center(child: Text('Sélectionnez un magasin pour voir les rapports')),
          ),
        ],
      );
    }

    // SYNCHRONISATION DES PRODUITS AU DÉMARRAGE DES RAPPORTS
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        final connectivity = context.read<ConnectivityService>();
        final storeId = effectiveStoreId;

        if (storeId != null && storeId.isNotEmpty && connectivity.isOnline) {
          if (_verboseLogs) {
            debugPrint('🔄 [SCREEN] Synchronisation produits (background) au démarrage des rapports');
          }
          final productService = context.read<ProductService>();
          unawaited(productService.syncProductsOnce(storeId));
        }
      } catch (e) {
        if (_verboseLogs) {
          debugPrint('❌ [SCREEN] Erreur synchronisation produits: $e');
        }
      }
    });

    return StreamBuilder<Map<String, dynamic>>(
      stream: reportsService.getReportStream(
        _selectedMonth,
        storeIdOverride: effectiveStoreId,
      ),
      builder: (context, snapshot) {
        if (_verboseLogs) {
          debugPrint('🔄 [SCREEN] StreamBuilder Reports - State: ${snapshot.connectionState}');
        }

        if (snapshot.hasError) {
          if (_verboseLogs) {
            debugPrint('❌ [SCREEN] Erreur dans stream rapports: ${snapshot.error}');
          }
          return _buildErrorWidget(snapshot.error.toString());
        }

        if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
          if (_verboseLogs) {
            debugPrint('⏳ [SCREEN] En attente des données rapports...');
          }
          return _buildLoadingWidget();
        }

        // Utiliser les données du stream ou des valeurs par défaut
        final reportData = snapshot.data ?? {
          'salesToday': 0.0,
          'salesMonth': 0.0,
          'totalOrders': 0,
          'totalStockValue': 0.0,
          'criticalProductsCount': 0,
          'deliveriesPending': 0,
          'deliveriesInTransit': 0,
          'deliveriesCompleted': 0,
        };

        if (_verboseLogs) {
          debugPrint('📊 [SCREEN] Données reçues du stream: ${reportData['totalOrders']} commandes, ${reportData['salesMonth']} CFA mensuel');
          debugPrint('💰 [SCREEN] Valeur stock affichée: ${reportData['totalStockValue']} CFA');
        }

        // Log spécial si la valeur du stock change
        if (_verboseLogs && reportData['totalStockValue'] != 8042430) {
          debugPrint('🎉 [SCREEN] VALEUR STOCK CHANGÉE: ${reportData['totalStockValue']} CFA (au lieu de 8042430)');
        }

        return SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildStoreSelectorIfBoss(),
              _buildQuickActions(),
              // Métriques principales mises à jour automatiquement
              _buildMetricsGridWithData(reportData),

              const SizedBox(height: 24),

              // Graphiques mis à jour automatiquement
              _buildChartsSectionWithData(reportData),
            ],
          ),
        );
      },
    );
  }

  Widget _buildLoadingWidget() {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircularProgressIndicator(),
          SizedBox(height: 16),
          Text('Chargement des rapports...'),
        ],
      ),
    );
  }

  Widget _buildErrorWidget(String error) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.error, size: 48, color: Colors.red),
          const SizedBox(height: 16),
          Text('Erreur de chargement: $error'),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: () => setState(() {}),
            child: const Text('Réessayer'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sessionService = context.read<SessionService>();
    final storeId = sessionService.currentUserStoreId;

    if (storeId == null) {
      return Scaffold(
        appBar: AppBar(
          title: const Row(
            children: [
              Icon(Icons.analytics, size: 24),
              SizedBox(width: 12),
              Text('Rapports'),
            ],
          ),
          backgroundColor: AppTheme.emeraldGreen,
          foregroundColor: Colors.white,
        ),
        body: const Center(
          child: Text('Magasin non défini'),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.analytics, size: 24),
            SizedBox(width: 12),
            Text('Rapports'),
          ],
        ),
        backgroundColor: AppTheme.emeraldGreen,
        foregroundColor: Colors.white,
        elevation: 0,
        leading: const SyncStatusIndicator(),
        actions: [
          TextButton.icon(
            onPressed: () => Navigator.of(context).pushNamed(AppRoutes.debts),
            icon: const Icon(Icons.payments, color: Colors.white),
            label: const Text('Dettes', style: TextStyle(color: Colors.white)),
          ),
          if (context.read<SessionService>().canViewMargins)
            TextButton.icon(
              onPressed: () =>
                  Navigator.of(context).pushNamed(AppRoutes.marginReports),
              icon: const Icon(Icons.pie_chart, color: Colors.white),
              label:
                  const Text('Marges', style: TextStyle(color: Colors.white)),
            ),
          Builder(
            builder: (context) {
              final session = context.read<SessionService>();
              final canSee = session.canManageStores || session.canViewGlobalStock;
              if (!canSee) return const SizedBox.shrink();
              return TextButton.icon(
                onPressed: () => Navigator.of(context)
                    .pushNamed(AppRoutes.consignmentRegularization),
                icon: const Icon(Icons.rule_folder, color: Colors.white),
                label: const Text(
                  'Régularisation',
                  style: TextStyle(color: Colors.white),
                ),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.calendar_month),
            onPressed: () => _selectMonth(context),
            tooltip: 'Changer de mois',
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () {
              debugPrint('🔄 [SCREEN] Bouton refresh appuyé - reconstruction du stream');
              // Forcer la reconstruction du StreamBuilder
              setState(() {});
            },
            tooltip: 'Actualiser',
          ),
        ],
      ),
      body: _buildReportContent(),
    );
  }

  Widget _buildMetricsGridWithData(Map<String, dynamic> reportData) {
    return GridView.count(
      crossAxisCount: MediaQuery.of(context).size.width > 600 ? 4 : 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 16,
      mainAxisSpacing: 16,
      children: [
        _buildMetricCard(
          title: 'Ventes du jour',
          value: _formatCFA(reportData['salesToday'] as double? ?? 0),
          icon: Icons.attach_money,
          color: Colors.green,
          trend: '+12%',
        ),
        _buildMetricCard(
          title: 'Ventes du mois',
          value: _formatCFA(reportData['salesMonth'] as double? ?? 0),
          icon: Icons.calendar_today,
          color: Colors.blue,
          trend: '+8%',
        ),
        _buildMetricCard(
          title: 'Commandes',
          value: '${reportData['totalOrders'] ?? 0}',
          icon: Icons.shopping_cart,
          color: Colors.orange,
          trend: '+5',
        ),
        _buildMetricCard(
          title: 'Valeur stock',
          value: _formatCFA(reportData['totalStockValue'] as double? ?? 0),
          icon: Icons.inventory,
          color: Colors.purple,
        ),
        _buildMetricCard(
          title: 'Livraisons en attente',
          value: '${reportData['deliveriesPending'] ?? 0}',
          icon: Icons.schedule,
          color: Colors.orange,
        ),
        _buildMetricCard(
          title: 'En cours',
          value: '${reportData['deliveriesInTransit'] ?? 0}',
          icon: Icons.delivery_dining,
          color: Colors.blue,
        ),
        _buildMetricCard(
          title: 'Livrées',
          value: '${reportData['deliveriesCompleted'] ?? 0}',
          icon: Icons.check_circle,
          color: Colors.green,
        ),
        _buildMetricCard(
          title: 'Alertes stock',
          value: '${reportData['criticalProductsCount'] ?? 0}',
          icon: Icons.warning,
          color: Colors.red,
        ),
      ],
    );
  }

  Widget _buildMetricCard({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
    String? trend,
  }) {
    return Card(
      elevation: 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8.0),
        ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Icon(icon, size: 28, color: color),
                if (trend != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.green.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      trend,
                      style: const TextStyle(
                        color: Colors.green,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              title,
              style: const TextStyle(
                fontSize: 12,
                color: Colors.grey,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChartsSectionWithData(Map<String, dynamic> reportData) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Évolution des ventes',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 16),
        Card(
          elevation: 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8.0),
        ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: SizedBox(
              height: 200,
              child: LineChart(
                _buildSalesChartData(),
              ),
            ),
          ),
        ),

        const SizedBox(height: 24),

        const Text(
          'Répartition des livraisons',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 16),
        Card(
          elevation: 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8.0),
        ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: SizedBox(
              height: 200,
              child: PieChart(
                _buildDeliveryChartData(reportData),
              ),
            ),
          ),
        ),
      ],
    );
  }

  LineChartData _buildSalesChartData() {
    // Données fictives pour le graphique - à remplacer par des vraies données
    final spots = [
      const FlSpot(0, 100000),
      const FlSpot(1, 120000),
      const FlSpot(2, 110000),
      const FlSpot(3, 140000),
      const FlSpot(4, 130000),
      const FlSpot(5, 160000),
      const FlSpot(6, 150000),
    ];

    return LineChartData(
      gridData: FlGridData(show: false),
      titlesData: FlTitlesData(
        bottomTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            interval: 1,
            getTitlesWidget: (value, meta) {
              const days = ['Lun', 'Mar', 'Mer', 'Jeu', 'Ven', 'Sam', 'Dim'];
              if (value.toInt() >= 0 && value.toInt() < days.length) {
                return Text(days[value.toInt()], style: const TextStyle(fontSize: 12));
              }
              return const Text('');
            },
          ),
        ),
        leftTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            getTitlesWidget: (value, meta) {
              return Text('${(value / 1000).toInt()}k', style: const TextStyle(fontSize: 12));
            },
          ),
        ),
        topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
        rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
      ),
      borderData: FlBorderData(show: false),
      lineBarsData: [
        LineChartBarData(
          spots: spots,
          isCurved: true,
          color: AppTheme.emeraldGreen,
          barWidth: 3,
          belowBarData: BarAreaData(
            show: true,
            color: AppTheme.emeraldGreen.withValues(alpha: 0.1),
          ),
          dotData: FlDotData(show: false),
        ),
      ],
    );
  }

  PieChartData _buildDeliveryChartData(Map<String, dynamic> reportData) {
    final pending = reportData['deliveriesPending'] ?? 0;
    final inTransit = reportData['deliveriesInTransit'] ?? 0;
    final completed = reportData['deliveriesCompleted'] ?? 0;
    final total = pending + inTransit + completed;

    if (total == 0) {
      return PieChartData(sections: []);
    }

    return PieChartData(
      sections: [
        PieChartSectionData(
          value: pending.toDouble(),
          title: '$pending',
          color: Colors.orange,
          radius: 60,
        ),
        PieChartSectionData(
          value: inTransit.toDouble(),
          title: '$inTransit',
          color: Colors.blue,
          radius: 60,
        ),
        PieChartSectionData(
          value: completed.toDouble(),
          title: '$completed',
          color: Colors.green,
          radius: 60,
        ),
      ],
      sectionsSpace: 2,
      centerSpaceRadius: 40,
    );
  }
}

