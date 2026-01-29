import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../core/theme/app_theme.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/session_service.dart';
import '../inventory/services/product_service.dart';
import '../sales/services/hybrid_sale_service.dart';
import '../../core/widgets/sync_status_indicator.dart';
import '../../app/routes/app_routes.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _isLoading = false;
  bool _isOfflineMode = false;
  bool _isPasswordVisible = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) return;

    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final authService = context.read<AuthService>();
    final sessionService = context.read<SessionService>();
    final productService = context.read<ProductService>();
    final hybridSaleService = context.read<HybridSaleService>();

    setState(() {
      _isLoading = true;
      _isOfflineMode = false;
    });

    try {
      debugPrint(
        '🔐 LoginScreen: tentative login email=${_emailController.text.trim()}',
      );

      // Tenter l'authentification Firebase (mode online)
      final userCredential = await authService.signInWithEmailAndPassword(
        _emailController.text.trim(),
        _passwordController.text,
      );

      if (userCredential.user != null && mounted) {
        final uid = userCredential.user!.uid;

        debugPrint('✅ LoginScreen: signIn OK uid=$uid');

        // Récupérer les données utilisateur depuis Firestore
        final userData = await authService.getUserData(uid);

        if (userData != null) {
          debugPrint(
            '✅ LoginScreen: userData OK storeId=${userData['storeId']} role=${userData['role']}',
          );

          // Sauvegarder UNIQUEMENT la Map dans Hive (pas d'objet Dart)
          await sessionService.saveUserSession(userData);

          final sid = sessionService.currentUserStoreId;
          if (sid != null && sid.trim().isNotEmpty) {
            try {
              await productService.updateDashboardMetrics(sid);
              await hybridSaleService.refreshTodaySalesOnce();
            } catch (e) {
              debugPrint('⚠️ LoginScreen: bootstrap dashboard échoué: $e');
            }
          }

          debugPrint('💾 LoginScreen: session enregistrée (storeId=${sessionService.currentUserStoreId})');

          // L'UI bascule automatiquement via AuthGate (réactif).
          // Si l'écran Login a été ouvert via la route /login, on revient sur '/'
          // pour normaliser la stack.
          if (mounted) {
            navigator.pushNamedAndRemoveUntil(
              AppRoutes.authGate,
              (route) => false,
            );
          }
        } else {
          if (mounted) {
            messenger.showSnackBar(
              const SnackBar(content: Text('Profil utilisateur non trouvé.')),
            );
          }
        }
      }
    } on FirebaseAuthException catch (e) {
      // Gestion des erreurs Firebase
      String errorMessage;

      debugPrint(
        '❌ LoginScreen: FirebaseAuthException code=${e.code} message=${e.message}',
      );

      switch (e.code) {
        case 'user-not-found':
          errorMessage = 'Aucun utilisateur trouvé pour cet email.';
          break;
        case 'wrong-password':
          errorMessage = 'Mot de passe incorrect.';
          break;
        case 'invalid-email':
        case 'invalid-credential':
        case 'user-disabled':
          errorMessage = 'Identifiants invalides ou accès désactivé.';
          break;
        case 'network-request-failed':
          // MODE OFFLINE : Vérifier si session existe dans Hive
          if (sessionService.hasSession()) {
            setState(() {
              _isOfflineMode = true;
            });
            // Attendre un peu pour montrer le message offline
            await Future.delayed(const Duration(seconds: 1));
            if (mounted) {
              navigator.pushNamedAndRemoveUntil(
                AppRoutes.authGate,
                (route) => false,
              );
            }
            return;
          } else {
            errorMessage = 'Connexion réseau requise pour la première connexion.';
          }
          break;
        default:
          errorMessage = 'Erreur d\'authentification: ${e.message}';
      }

      if (mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text(errorMessage)),
        );
      }
    } on FirebaseException catch (e) {
      // Erreurs Firestore (ex: permission-denied)
      debugPrint(
        '❌ LoginScreen: FirebaseException code=${e.code} message=${e.message}',
      );

      final isPermissionDenied = e.code == 'permission-denied';
      final msg = isPermissionDenied
          ? 'Accès refusé (permissions Firestore). Vérifiez les règles et le storeId.'
          : 'Erreur Firebase: ${e.code}';

      if (mounted) {
        messenger.showSnackBar(SnackBar(content: Text(msg)));
      }
    } catch (e) {
      debugPrint('❌ LoginScreen: erreur inattendue: $e');
      if (mounted) {
        messenger.showSnackBar(SnackBar(content: Text('Erreur inattendue: $e')));
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: const SyncStatusIndicator(),
        actions: const [],
      ),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              AppTheme.emeraldGreen,
              AppTheme.emeraldGreen.withValues(alpha: 0.8),
            ],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppTheme.spacingL),
              child: Card(
                elevation: 8,
                shape: RoundedRectangleBorder(
                  borderRadius: AppTheme.largeRadius,
                ),
                child: Padding(
                  padding: const EdgeInsets.all(AppTheme.spacingL),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Logo personnalisé
                        Image.asset(
                          'assets/images/LOGO.png',
                          width: 80,
                          height: 80,
                          fit: BoxFit.contain,
                          errorBuilder: (context, error, stackTrace) {
                            // Fallback vers l'icône par défaut si l'image n'existe pas
                            return const Icon(
                              Icons.store,
                              size: 64,
                              color: AppTheme.emeraldGreen,
                            );
                          },
                        ),
                        const SizedBox(height: AppTheme.spacingM),

                        // Title
                        Text(
                          'Connexion',
                          style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: AppTheme.spacingS),
                        Text(
                          'Mondial Seed',
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            color: Colors.grey,
                          ),
                        ),
                        const SizedBox(height: AppTheme.spacingXL),

                        // Email field
                        TextFormField(
                          controller: _emailController,
                          decoration: const InputDecoration(
                            labelText: 'Email',
                            prefixIcon: Icon(Icons.email),
                          ),
                          keyboardType: TextInputType.emailAddress,
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return 'L\'email est obligatoire';
                            }
                            if (!RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$').hasMatch(value)) {
                              return 'Format d\'email invalide';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: AppTheme.spacingM),

                        // Password field
                        TextFormField(
                          controller: _passwordController,
                          decoration: InputDecoration(
                            labelText: 'Mot de passe',
                            prefixIcon: const Icon(Icons.lock),
                            suffixIcon: IconButton(
                              icon: Icon(
                                _isPasswordVisible
                                    ? Icons.visibility_off
                                    : Icons.visibility,
                              ),
                              onPressed: () {
                                setState(() {
                                  _isPasswordVisible = !_isPasswordVisible;
                                });
                              },
                            ),
                          ),
                          obscureText: !_isPasswordVisible,
                          validator: (value) {
                            if (value == null || value.isEmpty) {
                              return 'Le mot de passe est obligatoire';
                            }
                            return null;
                          },
                        ),

                        const SizedBox(height: AppTheme.spacingL),

                        // Mode offline indicator
                        if (_isOfflineMode)
                          Container(
                            padding: const EdgeInsets.all(AppTheme.spacingS),
                            margin: const EdgeInsets.only(bottom: AppTheme.spacingM),
                            decoration: BoxDecoration(
                              color: Colors.orange.withValues(alpha: 0.1),
                              border: Border.all(color: Colors.orange),
                              borderRadius: AppTheme.mediumRadius,
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.wifi_off, color: Colors.orange),
                                const SizedBox(width: AppTheme.spacingS),
                                Expanded(
                                  child: Text(
                                    'Mode hors ligne activé',
                                    style: TextStyle(color: Colors.orange.shade700),
                                  ),
                                ),
                              ],
                            ),
                          ),

                        // Login button
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: _isLoading ? null : _login,
                            child: _isLoading
                                ? const CircularProgressIndicator(color: Colors.white)
                                : Text(_isOfflineMode ? 'Continuer hors ligne' : 'Se connecter'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
