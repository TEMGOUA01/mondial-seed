import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/services/session_service.dart';
import '../dashboard/desktop_dashboard.dart';
import '../dashboard/mobile_dashboard.dart';
import '../../core/responsive/responsive_layout.dart';

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  bool _isLoading = true;
  bool _hasSession = false;

  @override
  void initState() {
    super.initState();
    _checkSession();
  }

  /// Vérifie si une session utilisateur existe dans Hive
  Future<void> _checkSession() async {
    try {
      final sessionService = context.read<SessionService>();
      // No need to call sessionService.init() here as it's already called in main.dart
      // await sessionService.init();

      setState(() {
        _hasSession = sessionService.hasSession();
        _isLoading = false;
      });
    } catch (e) {
      // En cas d'erreur, considérer qu'il n'y a pas de session
      setState(() {
        _hasSession = false;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const MaterialApp(
        home: Scaffold(
          body: Center(
            child: CircularProgressIndicator(),
          ),
        ),
      );
    }

    // Si session existe → Dashboard (même offline)
    if (_hasSession) {
      return ResponsiveLayout(
        mobileBody: const MobileDashboard(),
        desktopBody: const DesktopDashboardWrapper(),
      );
    } else {
      // Pas de session → Navigation vers LoginScreen
      // ✅ Maintenant on peut naviguer normalement car les routes ont accès aux providers
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && context.mounted) {
          Navigator.of(context).pushReplacementNamed('/login');
        }
      });

      // Affichage temporaire pendant la navigation
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(),
        ),
      );
    }
  }
}
