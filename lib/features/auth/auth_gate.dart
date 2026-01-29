import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/services/session_service.dart';
import 'login_screen.dart';
import '../dashboard/desktop_dashboard.dart';
import '../dashboard/mobile_dashboard.dart';
import '../../core/responsive/responsive_layout.dart';

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    final sessionService = context.read<SessionService>();

    return ValueListenableBuilder<SessionState>(
      valueListenable: sessionService.session,
      builder: (context, state, _) {
        if (state.hasSession) {
          return ResponsiveLayout(
            mobileBody: const MobileDashboard(),
            desktopBody: const DesktopDashboardWrapper(),
          );
        }

        return const LoginScreen();
      },
    );
  }
}
