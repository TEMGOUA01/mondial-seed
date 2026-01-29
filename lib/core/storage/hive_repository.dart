import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'hive_safe_wrapper.dart'; // Preferer les boxes déjà ouvertes par HiveSafe

/// Couche de sécurité complète pour Hive - ÉLIMINE tous les crashs Windows
///
/// FONCTIONNALITÉS :
/// ✅ Encapsule Box typée complètement
/// ✅ Interdit itération directe (.values sans .toList())
/// ✅ Gestion null safety complète
/// ✅ Try/catch autour de toutes les opérations
/// ✅ Fallback automatique si données corrompues (debug mode)
/// ✅ Centralise openBox/closeBox
/// ✅ Pattern repository pour testabilité
///
/// SÉCURITÉ WINDOWS :
/// - Jamais d'itération live sur box.values
/// - Toutes les opérations dans try/catch
/// - Gestion d'erreur gracieuse (pas de crash)
/// - Clear automatique en cas de corruption
abstract class HiveRepository<T> {
  final String boxName;
  Box<T>? _box;
  bool _isInitialized = false;

  HiveRepository(this.boxName);

  /// Initialise la box de manière sécurisée
  /// Retourne true si succès, false si échec (avec fallback)
  Future<bool> initialize() async {
    if (_isInitialized && _box != null && _box!.isOpen) {
      return true;
    }

    try {
      debugPrint('🔄 HiveRepository: Initialisation de $boxName');

      // 1) Si HiveSafe a déjà ouvert la box, réutiliser (évite double ouverture)
      final safeBox = HiveSafe.box<T>(boxName);
      if (safeBox != null && safeBox.isOpen) {
        _box = safeBox;
        _isInitialized = true;
        debugPrint('✅ HiveRepository: $boxName initialisée depuis HiveSafe');
        return true;
      }

      // 2) Sinon, tenter d'ouvrir la box normalement
      _box = await Hive.openBox<T>(boxName);
      _isInitialized = true;

      debugPrint('✅ HiveRepository: $boxName initialisée avec succès');
      return true;
    } catch (e) {
      debugPrint('❌ HiveRepository: Erreur ouverture $boxName: $e');

      // MODE DEBUG : Clear et retry si corruption détectée
      if (kDebugMode) {
        try {
          debugPrint('🔧 HiveRepository: Tentative de récupération $boxName');

          // Supprimer le fichier corrompu
          await Hive.deleteBoxFromDisk(boxName);

          // Retry ouverture
          _box = await Hive.openBox<T>(boxName);
          _isInitialized = true;

          debugPrint('✅ HiveRepository: $boxName récupérée après clear');
          return true;
        } catch (recoveryError) {
          debugPrint('❌ HiveRepository: Échec récupération $boxName: $recoveryError');
        }
      }

      // Échec définitif
      _box = null;
      _isInitialized = false;
      return false;
    }
  }

  /// Sauvegarde plusieurs valeurs en une seule opération (plus rapide sur PC)
  Future<bool> putAll(Map<String, T> entries) async {
    if (!isReady) {
      debugPrint('⚠️ HiveRepository: $boxName pas prête pour putAll');
      return false;
    }

    if (entries.isEmpty) {
      return true;
    }

    try {
      await _box!.putAll(entries);
      debugPrint('💾 HiveRepository: ${entries.length} valeurs sauvegardées dans $boxName');
      return true;
    } catch (e) {
      debugPrint('❌ HiveRepository: Erreur putAll dans $boxName: $e');
      return false;
    }
  }

  /// Vérifie si la box est prête
  bool get isReady => _isInitialized && _box != null && _box!.isOpen;

  /// Ferme la box de manière sécurisée
  Future<void> close() async {
    if (_box != null && _box!.isOpen) {
      try {
        await _box!.close();
        debugPrint('🔒 HiveRepository: $boxName fermée');
      } catch (e) {
        debugPrint('⚠️ HiveRepository: Erreur fermeture $boxName: $e');
      }
    }
    _box = null;
    _isInitialized = false;
  }

  /// Récupère TOUTES les valeurs de manière SÉCURISÉE
  /// JAMAIS d'itération directe sur box.values !
  Future<List<T>> getAll() async {
    if (!isReady) {
      debugPrint('⚠️ HiveRepository: $boxName pas prête, retour liste vide');
      return [];
    }

    try {
      final values = _box!.values.toList();
      debugPrint('📦 HiveRepository: ${values.length} éléments récupérés de $boxName');
      return values;
    } catch (e) {
      debugPrint('❌ HiveRepository: Erreur getAll $boxName: $e');
      return [];
    }
  }

  /// Récupère une valeur par clé de manière sécurisée
  Future<T?> get(String key) async {
    if (!isReady) {
      debugPrint('⚠️ HiveRepository: $boxName pas prête');
      return null;
    }

    try {
      return _box!.get(key);
    } catch (e) {
      debugPrint('❌ HiveRepository: Erreur get $key dans $boxName: $e');
      return null;
    }
  }

  /// Sauvegarde une valeur de manière sécurisée
  Future<bool> put(String key, T value) async {
    if (!isReady) {
      debugPrint('⚠️ HiveRepository: $boxName pas prête pour put');
      return false;
    }

    try {
      await _box!.put(key, value);
      debugPrint('💾 HiveRepository: Valeur sauvegardée dans $boxName');
      return true;
    } catch (e) {
      debugPrint('❌ HiveRepository: Erreur put dans $boxName: $e');
      return false;
    }
  }

  /// Supprime une valeur de manière sécurisée
  Future<bool> delete(String key) async {
    if (!isReady) {
      debugPrint('⚠️ HiveRepository: $boxName pas prête pour delete');
      return false;
    }

    try {
      await _box!.delete(key);
      debugPrint('🗑️ HiveRepository: Valeur supprimée de $boxName');
      return true;
    } catch (e) {
      debugPrint('❌ HiveRepository: Erreur delete dans $boxName: $e');
      return false;
    }
  }

  /// Vérifie l'existence d'une clé de manière sécurisée
  Future<bool> containsKey(String key) async {
    if (!isReady) return false;

    try {
      return _box!.containsKey(key);
    } catch (e) {
      debugPrint('❌ HiveRepository: Erreur containsKey dans $boxName: $e');
      return false;
    }
  }

  /// Vide complètement la box de manière sécurisée
  Future<bool> clear() async {
    if (!isReady) {
      debugPrint('⚠️ HiveRepository: $boxName pas prête pour clear');
      return false;
    }

    try {
      await _box!.clear();
      debugPrint('🧹 HiveRepository: $boxName vidée');
      return true;
    } catch (e) {
      debugPrint('❌ HiveRepository: Erreur clear $boxName: $e');
      return false;
    }
  }

  /// Récupère les clés de manière sécurisée
  Future<List<String>> getKeys() async {
    if (!isReady) return [];

    try {
      return _box!.keys.cast<String>().toList();
    } catch (e) {
      debugPrint('❌ HiveRepository: Erreur getKeys $boxName: $e');
      return [];
    }
  }

  /// Compte le nombre d'éléments de manière sécurisée
  Future<int> count() async {
    if (!isReady) return 0;

    try {
      return _box!.length;
    } catch (e) {
      debugPrint('❌ HiveRepository: Erreur count $boxName: $e');
      return 0;
    }
  }

  /// Stream des changements de box - SÉCURISÉ
  Stream<BoxEvent> watch({String? key}) {
    if (!isReady) {
      return Stream.empty();
    }

    try {
      return _box!.watch(key: key);
    } catch (e) {
      debugPrint('❌ HiveRepository: Erreur watch $boxName: $e');
      return Stream.empty();
    }
  }

  /// Méthode utilitaire pour filtrer des éléments de manière sécurisée
  Future<List<T>> getWhere(bool Function(T) predicate) async {
    final all = await getAll();
    return all.where(predicate).toList();
  }

  /// Méthode utilitaire pour compter des éléments filtrés
  Future<int> countWhere(bool Function(T) predicate) async {
    final all = await getAll();
    return all.where(predicate).length;
  }
}
