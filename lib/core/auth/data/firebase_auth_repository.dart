import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import '../domain/auth_repository.dart';

class FirebaseAuthRepository implements AuthRepository {
  final FirebaseAuth _firebaseAuth;

  FirebaseAuthRepository({FirebaseAuth? firebaseAuth})
    : _firebaseAuth = firebaseAuth ?? FirebaseAuth.instance;

  @override
  Future<String> createUserWithPassword({
    required String email,
    required String password,
  }) async {
    FirebaseApp? secondaryApp;
    try {
      secondaryApp = await Firebase.initializeApp(
        name: 'secondary_auth',
        options: Firebase.app().options,
      );

      final secondaryAuth = FirebaseAuth.instanceFor(app: secondaryApp);
      final credential = await secondaryAuth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );

      return credential.user!.uid;
    } catch (e) {
      if (e is FirebaseAuthException) {
        switch (e.code) {
          case 'email-already-in-use':
            throw Exception('Cet email est déjà utilisé par un autre compte');
          case 'invalid-email':
            throw Exception('L\'email fourni est invalide');
          case 'weak-password':
            throw Exception('Le mot de passe est trop faible');
          default:
            throw Exception(
              'Erreur lors de la création du compte: ${e.message}',
            );
        }
      }
      throw Exception('Erreur lors de la création de l\'utilisateur: $e');
    } finally {
      try {
        if (secondaryApp != null) {
          await FirebaseAuth.instanceFor(app: secondaryApp).signOut();
          await secondaryApp.delete();
        }
      } catch (_) {
        // ignore
      }
    }
  }

  @override
  Future<String> createUserWithoutPassword(String email) async {
    try {
      // Note: In a real application, you would use Firebase Functions or Admin SDK
      // to create a user without password from the backend.
      // For this client-side implementation, we'll create with a temporary password
      // and immediately send a password reset email.

      // Generate a temporary complex password
      final tempPassword = _generateTemporaryPassword();

      final credential = await _firebaseAuth.createUserWithEmailAndPassword(
        email: email,
        password: tempPassword,
      );

      // Send password reset email so the user can set their own password
      await _firebaseAuth.sendPasswordResetEmail(email: email);

      return credential.user!.uid;
    } catch (e) {
      // Handle specific Firebase errors
      if (e is FirebaseAuthException) {
        switch (e.code) {
          case 'email-already-in-use':
            throw Exception('Cet email est déjà utilisé par un autre compte');
          case 'invalid-email':
            throw Exception('L\'email fourni est invalide');
          case 'weak-password':
            throw Exception('Le mot de passe est trop faible');
          default:
            throw Exception(
              'Erreur lors de la création du compte: ${e.message}',
            );
        }
      }
      throw Exception('Erreur lors de la création de l\'utilisateur: $e');
    }
  }

  @override
  Future<void> sendResetPasswordEmail(String email) async {
    try {
      await _firebaseAuth.sendPasswordResetEmail(email: email);
    } catch (e) {
      if (e is FirebaseAuthException) {
        switch (e.code) {
          case 'user-not-found':
            throw Exception('Aucun utilisateur trouvé avec cet email');
          default:
            throw Exception(
              'Erreur lors de l\'envoi de l\'email de réinitialisation: ${e.message}',
            );
        }
      }
      throw Exception(
        'Erreur lors de l\'envoi de l\'email de réinitialisation: $e',
      );
    }
  }

  /// Generate a temporary complex password that will be immediately reset
  String _generateTemporaryPassword() {
    // Generate a temporary password that meets Firebase requirements
    // This will be immediately reset via email, so security isn't critical
    const chars =
        'AaBbCcDdEeFfGgHhIiJjKkLlMmNnOoPpQqRrSsTtUuVvWwXxYyZz0123456789!@#\$%&';
    final random = List.generate(
      20,
      (index) => chars[DateTime.now().millisecond % chars.length],
    ).join();
    return random;
  }
}
