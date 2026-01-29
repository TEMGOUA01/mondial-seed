abstract class AuthRepository {
  /// Crée un utilisateur dans Firebase Auth sans mot de passe
  /// Retourne l'ID de l'utilisateur créé
  Future<String> createUserWithoutPassword(String email);

  /// Crée un utilisateur dans Firebase Auth avec un mot de passe prédéfini
  /// Retourne l'ID de l'utilisateur créé
  Future<String> createUserWithPassword({
    required String email,
    required String password,
  });

  /// Envoie un email de réinitialisation de mot de passe à l'utilisateur
  Future<void> sendResetPasswordEmail(String email);
}
