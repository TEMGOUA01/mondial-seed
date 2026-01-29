import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_theme.dart';
import '../../core/services/session_service.dart';
import '../../core/services/connectivity_service.dart';
import '../../features/auth/account_screen.dart'; // Import du SessionService
import '../../features/inventory/inventory_screen.dart'; // Import de InventoryScreen
import '../../features/debug/services/debug_access_helper.dart';
import '../../app/routes/app_routes.dart';
import '../../features/stores/services/store_service.dart';
import '../inventory/services/product_service.dart';
import '../sales/services/hybrid_sale_service.dart';
import '../invoices/screens/invoices_screen.dart';
import '../sales/pos_screen.dart';

class MobileDashboard extends StatefulWidget {
  const MobileDashboard({super.key});

  @override
  State<MobileDashboard> createState() => _MobileDashboardState();
}

class _MobileDashboardState extends State<MobileDashboard> {
  int _selectedIndex = 0; // 0=POS, 1=Factures, 2=Inventaire, 3=Compte
  final DebugAccessHelper _debugHelper = DebugAccessHelper.instance;
  bool _dashboardBootstrapped = false;
  String? _bootstrappedStoreId;

  @override
  void initState() {
    super.initState();
    _debugHelper.setupKeyboardShortcuts(context, _navigateToDebug);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    final storeId = Provider.of<SessionService>(context, listen: false)
        .currentUserStoreId;
    if (storeId == null || storeId.isEmpty) return;

    // Le storeId peut arriver après le premier build: on bootstrap dès qu'il est disponible.
    if (_bootstrappedStoreId != storeId) {
      _dashboardBootstrapped = false;
      _bootstrappedStoreId = storeId;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(_bootstrapDashboard(storeId));
      });
    }
  }

  Future<void> _bootstrapDashboard(String storeId) async {
    if (_dashboardBootstrapped) return;
    _dashboardBootstrapped = true;

    try {
      if (storeId.isEmpty) return;

      // Met à jour la liste des magasins au démarrage (offline-first)
      unawaited(() async {
        try {
          await context.read<StoreService>().syncStoresOnce();
        } catch (_) {
          // ignore
        }
      }());

      // Démarre l'écoute des ventes du jour (écrit dans dashboard_box)
      context.read<HybridSaleService>().getTodaySalesTotal();

      // Met à jour valeur stock + alertes (écrit dans dashboard_box)
      await context.read<ProductService>().updateDashboardMetrics(storeId);
    } catch (e) {
      // Pas de crash sur mobile si un service n'est pas prêt
    }
  }

  @override
  void dispose() {
    _debugHelper.disposeKeyboardShortcuts();
    super.dispose();
  }

  void _navigateToDebug() {
    if (!kDebugMode) return;
    Navigator.of(context).pushNamed(AppRoutes.debugHive); 
  }

  // Gère le contenu principal en fonction de l'index sélectionné
  Widget _buildBodyContent() {
    switch (_selectedIndex) {
      case 0:
        return const PosScreen();
      case 1:
        return const InvoicesScreen();
      case 2:
        return const InventoryScreen();
      case 3:
        return const AccountScreen();
      default:
        return const PosScreen();
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = switch (_selectedIndex) {
      0 => 'Point de Vente',
      1 => 'Factures',
      2 => 'Inventaire',
      3 => 'Mon Compte',
      _ => 'Mondial Seed',
    };

    return Scaffold(
      appBar: AppBar(
        title: Consumer<SessionService>(
          builder: (context, sessionService, child) {
            return _debugHelper.wrapWithSecretGesture(
              context: context,
              snackBarMessage: '🐛 Debug Hive activé',
              onDebugActivated: _navigateToDebug,
              child: Text(title),
            );
          },
        ),
        backgroundColor: AppTheme.emeraldGreen,
        foregroundColor: Colors.white,
        actions: [
          Consumer<ConnectivityService>(
            builder: (context, connectivityService, child) {
              final isOnline = connectivityService.isOnline;
              return Container(
                margin: const EdgeInsets.only(right: 8),
                child: Tooltip(
                  message: isOnline ? 'Connecté' : 'Hors ligne',
                  child: Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isOnline ? Colors.white : Colors.red,
                      border: Border.all(
                        color: isOnline ? AppTheme.emeraldGreen : Colors.red,
                        width: 2,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
      body: _buildBodyContent(), // Le contenu est géré ici
      bottomNavigationBar: _buildBottomNavigationBar(),
    );
  }

  Widget _buildBottomNavigationBar() {
    return BottomAppBar(
      color: AppTheme.richPurple,
      shape: const CircularNotchedRectangle(),
      notchMargin: 8,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _buildNavItem(
            icon: FontAwesomeIcons.cashRegister,
            label: 'POS',
            index: 0,
          ),
          _buildNavItem(
            icon: FontAwesomeIcons.receipt,
            label: 'Factures',
            index: 1,
          ),
          _buildNavItem(icon: FontAwesomeIcons.box, label: 'Stock', index: 2),
          _buildNavItem(icon: FontAwesomeIcons.user, label: 'Compte', index: 3),
        ],
      ),
    );
  }

  Widget _buildNavItem({
    required IconData icon,
    required String label,
    required int index,
  }) {
    final isSelected = _selectedIndex == index;

    return InkWell(
      onTap: () {
        setState(() {
          _selectedIndex = index;
        });
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FaIcon(
            icon,
            color: isSelected ? Colors.white : Colors.white70,
            size: 20,
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              color: isSelected ? Colors.white : Colors.white70,
              fontSize: 10,
              fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }
}
