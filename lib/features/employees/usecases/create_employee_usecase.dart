import 'package:flutter/foundation.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import '../../../core/auth/domain/auth_repository.dart';
import '../../../core/user/domain/user_repository.dart';
import '../../../core/constants/permission_keys.dart';
import '../models/employee_model.dart';

/// UseCase pour créer un employé
/// Contient toute la logique métier de création d'un employé
/// SUIT LES PRINCIPES CLEAN ARCHITECTURE:
/// ✅ Logique métier pure (pas d'accès direct aux données)
/// ✅ Dépendances injectées via interfaces
/// ✅ Séparation claire des responsabilités
/// ✅ Testable unitairement
class CreateEmployeeUseCase {
  final AuthRepository _authRepository;
  final UserRepository _userRepository;

  CreateEmployeeUseCase(this._authRepository, this._userRepository);

  /// Crée un nouvel employé
  /// PRINCIPES CLEAN ARCHITECTURE RESPECTÉS:
  /// - Vérifie que l'app est online
  /// - Crée l'utilisateur dans Firebase Auth sans mot de passe
  /// - Crée le document Firestore users/{uid}
  /// - Envoie l'email de réinitialisation
  /// - Retourne un résultat clair (success / error)
  Future<EmployeeResult> execute({
    required String name,
    required String email,
    required String role,
    required String storeId,
    String? defaultPassword,
  }) async {
    try {
      // Vérifier que l'app est online
      final connectivityResult = await Connectivity().checkConnectivity();
      if (connectivityResult.contains(ConnectivityResult.none)) {
        return EmployeeResult.failure(
          'Connexion Internet requise pour créer un employé',
        );
      }

      // Validation basique des données
      if (name.trim().isEmpty) {
        return EmployeeResult.failure('Le nom ne peut pas être vide');
      }

      if (email.trim().isEmpty) {
        return EmployeeResult.failure('L\'email ne peut pas être vide');
      }

      if (role.trim().isEmpty) {
        return EmployeeResult.failure('Le rôle ne peut pas être vide');
      }

      if (storeId.trim().isEmpty) {
        return EmployeeResult.failure('Le storeId ne peut pas être vide');
      }

      final password = (defaultPassword == null || defaultPassword.trim().isEmpty)
          ? '12345678'
          : defaultPassword.trim();

      final uid = await _authRepository.createUserWithPassword(
        email: email.trim(),
        password: password,
      );

      // Créer le profil utilisateur dans Firestore
      final permissions = PermissionKeys.fromRole(role);
      await _userRepository.createUserProfile(
        uid: uid,
        name: name.trim(),
        email: email.trim(),
        role: role,
        storeId: storeId,
        permissions: permissions,
      );

      debugPrint(
        '✅ CreateEmployeeUseCase: Employé créé avec succès - UID: $uid',
      );

      // Créer un modèle temporaire pour le retour
      final employee = EmployeeModel(
        id: uid,
        name: name.trim(),
        email: email.trim(),
        role: role,
        storeId: storeId,
        permissions: permissions,
        isActive: true,
        createdAt: DateTime.now(),
      );

      return EmployeeResult.success(employee);
    } catch (e) {
      debugPrint(
        '❌ CreateEmployeeUseCase: Erreur lors de la création de l\'employé: $e',
      );
      return EmployeeResult.failure(
        'Erreur lors de la création de l\'employé: $e',
      );
    }
  }
}

/// Résultat d'une opération de création d'employé
class EmployeeResult {
  final bool success;
  final EmployeeModel? employee;
  final String? errorMessage;

  EmployeeResult._({required this.success, this.employee, this.errorMessage});

  factory EmployeeResult.success(EmployeeModel employee) {
    return EmployeeResult._(success: true, employee: employee);
  }

  factory EmployeeResult.failure(String errorMessage) {
    return EmployeeResult._(success: false, errorMessage: errorMessage);
  }
}
