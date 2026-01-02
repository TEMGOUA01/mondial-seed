import 'package:flutter/material.dart';
import '../../core/responsive/responsive_layout.dart';
import '../../features/dashboard/desktop_dashboard.dart';
import '../../features/dashboard/mobile_dashboard.dart';
import 'models/app_user.dart';

class RoleRouter extends StatelessWidget {
  final AppUser user;

  const RoleRouter({super.key, required this.user});

  @override
  Widget build(BuildContext context) {
    // Pour le développement initial, tous les utilisateurs ont accès aux dashboards
    return const ResponsiveLayout(
      mobileBody: MobileDashboard(),
      desktopBody: DesktopDashboardWrapper(),
      );
  }
}
