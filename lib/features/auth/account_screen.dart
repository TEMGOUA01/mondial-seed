import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_theme.dart';
import '../../core/services/session_service.dart';
import '../../core/services/auth_service.dart';
import '../../app/routes/app_routes.dart';

/// Écran du compte utilisateur
/// Affiche les informations et permet la déconnexion
class AccountScreen extends StatelessWidget {
  const AccountScreen({super.key});

  String _getRoleDisplayName(String role) {
    switch (role.toLowerCase()) {
      case 'patronne':
        return 'Directrice';
      case 'comptable':
        return 'Comptable';
      case 'caissiere':
        return 'Caissière';
      case 'stock':
        return 'Magasinier';
      default:
        return role;
    }
  }

  Future<void> _logout(BuildContext context) async {
    final navigator = Navigator.of(context, rootNavigator: true);
    final sessionService = context.read<SessionService>();
    final authService = context.read<AuthService>();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirmation'),
        content: const Text('Voulez-vous vraiment vous déconnecter ?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Déconnexion'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        // Supprimer la session Hive
        await sessionService.clearSession();

        // Déconnexion Firebase (si online)
        await authService.signOut();

        if (context.mounted) {
          // L'UI bascule automatiquement via AuthGate (réactif).
          // On reset quand même la stack root pour éviter les restes de navigators imbriqués.
          navigator.pushNamedAndRemoveUntil(
            AppRoutes.authGate,
            (route) => false,
          );
        }
      } catch (e) {
        if (context.mounted) {
          final messenger = ScaffoldMessenger.of(context);
          messenger.showSnackBar(
            SnackBar(content: Text('Erreur lors de la déconnexion: $e')),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final sessionService = context.read<SessionService>();
    final userData = sessionService.getCurrentUser();

    if (userData == null) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Mon Compte'),
          backgroundColor: AppTheme.emeraldGreen,
          foregroundColor: Colors.white,
        ),
        body: const Center(
          child: Text('Utilisateur non trouvé'),
        ),
      );
    }

    final roleDisplayName = _getRoleDisplayName(userData['role'] ?? '');

    return Scaffold(
      appBar: AppBar(
        title: const Text('Mon Compte'),
        backgroundColor: AppTheme.emeraldGreen,
        foregroundColor: Colors.white,
      ),
      body: Padding(
        padding: const EdgeInsets.all(AppTheme.spacingL),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // En-tête avec avatar
            Center(
              child: Column(
                children: [
                  CircleAvatar(
                    radius: 50,
                    backgroundColor: AppTheme.emeraldGreen,
                    child: const Icon(
                      Icons.person,
                      size: 50,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: AppTheme.spacingM),
                  Text(
                    userData['name'] ?? 'Utilisateur',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: AppTheme.spacingXL),

            // Informations utilisateur
            const Text(
              'Informations',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: AppTheme.emeraldGreen,
              ),
            ),

            const SizedBox(height: AppTheme.spacingM),

            // Carte d'informations
            Card(
              elevation: 2,
              shape: RoundedRectangleBorder(
                borderRadius: AppTheme.mediumRadius,
              ),
              child: Padding(
                padding: const EdgeInsets.all(AppTheme.spacingM),
                child: Column(
                  children: [
                    _buildInfoRow('Nom complet', userData['name'] ?? ''),
                    const Divider(),
                    _buildInfoRow('Rôle', roleDisplayName),
                    const Divider(),
                    _buildInfoRow('Magasin', userData['storeId'] ?? ''),
                    const Divider(),
                    _buildInfoRow('ID Utilisateur', userData['uid'] ?? ''),
                  ],
                ),
              ),
            ),

            const Spacer(),

            // Bouton de déconnexion
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () => _logout(context),
                icon: const Icon(Icons.logout),
                label: const Text('Se déconnecter'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: AppTheme.spacingM),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppTheme.spacingS),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontWeight: FontWeight.w500,
              color: Colors.grey,
            ),
          ),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}