import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:untitled/core/theme/app_theme.dart';
import 'package:untitled/features/reports/services/reports_service.dart';
import 'package:untitled/core/services/session_service.dart';
import 'package:untitled/core/widgets/sync_status_indicator.dart';
import 'package:fl_chart/fl_chart.dart';

/// Écran des rapports et statistiques
/// Affiche les métriques importantes du magasin avec graphiques
class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  Map<String, dynamic>? _reportData;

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

  @override
  void initState() {
    super.initState();
    _initHiveBox();
  }

  Future<void> _initHiveBox() async {
    // Charger les données initiales directement
    _loadInitialData();
  }

  void _loadInitialData() async {
    try {
      final reportsService = ReportsService(SessionService());
      // On récupère les données (qui combinent Hive + Firebase avec timeout)
      final data = await reportsService.getInstantReport();
      if (mounted) {
        setState(() => _reportData = data);
      }
    } catch (e) {
      debugPrint('❌ Erreur chargement données rapport: $e');
      if (mounted) {
        setState(() => _reportData = {
          'totalSales': 0.0,
          'totalOrders': 0,
          'inventory': {'total': 0, 'lowStock': 0}
        });
      }
    }
  }

  Widget _buildReportContent() {
    // Si _reportData est nul, on affiche des squelettes ou des 0, pas un gros loader
    final displayData = _reportData ?? {
      'totalSales': 0.0,
      'totalOrders': 0,
      'inventory': {'total': 0, 'lowStock': 0}
    };

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Métriques principales avec données par défaut
          _buildMetricsGridWithData(displayData),

          const SizedBox(height: 24),

          // Graphiques avec données par défaut
          _buildChartsSectionWithData(displayData),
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
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () {
              // Forcer le refresh du StreamBuilder
              setState(() {});
            },
            tooltip: 'Actualiser',
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async => _loadInitialData(),
        child: _buildReportContent(),
      ),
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
                      color: Colors.green.withOpacity(0.1),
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
            color: AppTheme.emeraldGreen.withOpacity(0.1),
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

