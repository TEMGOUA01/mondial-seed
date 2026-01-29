import 'package:hive_flutter/hive_flutter.dart';
import 'package:flutter/foundation.dart';

/// WRAPPER SÉCURISÉ POUR HIVE - ANTI-CRASH WINDOWS
///
/// OBJECTIF : Éliminer tous les crashs sans modifier la logique métier
///
/// RÈGLES IMPLÉMENTÉES :
/// ✅ .values.toList() sur TOUTES les itérations
/// ✅ Casts sécurisés pour Map/List
/// ✅ Protection contre les modifications pendant itération
/// ✅ Logs détaillés pour diagnostiquer les problèmes
/// ✅ Compatibilité totale avec le code existant
///
/// USAGE : Remplacer Hive.box() par HiveSafe.box()
class HiveSafe {
  static final Map<String, Box> _openBoxes = {};

  static const bool _verboseLogs = false;

  /// Ouvre une box de manière sécurisée (une seule fois)
  static Future<Box<T>> openBox<T>(String name) async {
    if (_openBoxes.containsKey(name)) {
      if (_verboseLogs) {
        debugPrint('🔄 HiveSafe: Box $name déjà ouverte, réutilisation');
      }
      return _openBoxes[name] as Box<T>;
    }

    try {
      if (_verboseLogs) {
        debugPrint('🔓 HiveSafe: Ouverture sécurisée de $name');
      }
      final box = await Hive.openBox<T>(name);
      _openBoxes[name] = box;
      if (_verboseLogs) {
        debugPrint(
          '✅ HiveSafe: Box $name ouverte avec succès - ${box.length} éléments',
        );
      }
      return box;
    } catch (e) {
      debugPrint('❌ HiveSafe: Erreur ouverture box $name: $e');
      rethrow;
    }
  }

  /// Récupère une box déjà ouverte de manière sécurisée
  static Box<T>? box<T>(String name) {
    if (_openBoxes.containsKey(name)) {
      if (_verboseLogs) {
        debugPrint('✅ HiveSafe: Récupération de la box $name depuis le cache');
      }
      return _openBoxes[name] as Box<T>;
    }
    if (_verboseLogs) {
      debugPrint('⚠️ HiveSafe: Box $name pas encore ouverte');
    }
    return null;
  }

  /// Ferme toutes les boxes de manière sécurisée
  static Future<void> closeAll() async {
    for (final entry in _openBoxes.entries) {
      try {
        await entry.value.close();
        if (_verboseLogs) {
          debugPrint('🔒 HiveSafe: Box ${entry.key} fermée');
        }
      } catch (e) {
        debugPrint('⚠️ HiveSafe: Erreur fermeture ${entry.key}: $e');
      }
    }
    _openBoxes.clear();
  }
}

/// EXTENSIONS SÉCURISÉES POUR Box typée
extension HiveSafeBox<T> on Box<T> {
  /// Itération SÉCURISÉE - Utilise toujours .toList()
  List<T> get valuesSafe {
    try {
      return values.toList(); // ✅ CRITIQUE : .toList() anti-crash Windows
    } catch (e) {
      debugPrint('❌ HiveSafe: Erreur valuesSafe sur $name: $e');
      return [];
    }
  }

  /// Get sécurisé avec gestion d'erreur
  T? getSafe(dynamic key) {
    try {
      final result = get(key);
      if (HiveSafe._verboseLogs) {
        debugPrint(
          '🔍 HiveSafe: getSafe appelé pour clé $key dans $name, résultat: ${result?.runtimeType}',
        );
      }
      return result;
    } catch (e) {
      debugPrint('❌ HiveSafe: Erreur getSafe $key dans $name: $e');
      return null;
    }
  }

  /// Get sécurisé pour les Maps avec conversion vers Map String-dynamic
  Map<String, dynamic>? getSafeMap(dynamic key) {
    try {
      final rawData = get(key);
      if (rawData == null) return null;
      if (rawData is Map) {
        // Reconstruit manuellement le Map pour forcer le type String-dynamic
        return rawData.map((k, v) => MapEntry(k.toString(), v));
      }
      return null;
    } catch (e) {
      debugPrint('❌ Erreur fatale Hive : $e');
      return null;
    }
  }

  /// Put sécurisé avec gestion d'erreur
  Future<bool> putSafe(dynamic key, T value) async {
    try {
      await put(key, value);
      return true;
    } catch (e) {
      debugPrint('❌ HiveSafe: Erreur putSafe $key dans $name: $e');
      return false;
    }
  }

  /// Delete sécurisé avec gestion d'erreur
  Future<bool> deleteSafe(dynamic key) async {
    try {
      await delete(key);
      return true;
    } catch (e) {
      debugPrint('❌ HiveSafe: Erreur deleteSafe $key dans $name: $e');
      return false;
    }
  }
}

/// CASTERS SÉCURISÉS POUR LES DONNÉES FIRESTORE ET HIVE
class SafeCast {
  /// Cast sécurisé en Map String-dynamic
  static Map<String, dynamic>? toMap(dynamic value) {
    if (value == null) return null;
    if (value is Map<String, dynamic>) return value;
    if (value is Map) {
      try {
        return Map<String, dynamic>.fromEntries(
          value.entries.map((e) => MapEntry(e.key.toString(), e.value)),
        );
      } catch (e) {
        debugPrint('❌ HiveSafeCast: Erreur conversion Map: $e');
        return null;
      }
    }
    debugPrint(
      '⚠️ HiveSafeCast: Valeur non convertible en Map: ${value.runtimeType}',
    );
    return null;
  }

  /// Cast sécurisé en List typée
  static List<T>? toList<T>(dynamic value) {
    if (value == null) return null;
    if (value is List<T>) return value;
    if (value is List) {
      try {
        return value.cast<T>();
      } catch (e) {
        debugPrint('❌ HiveSafeCast: Erreur conversion List<$T>: $e');
        return null;
      }
    }
    debugPrint(
      '⚠️ HiveSafeCast: Valeur non convertible en List<$T>: ${value.runtimeType}',
    );
    return [];
  }

  /// Cast sécurisé en double
  static double? toDouble(dynamic value) {
    if (value == null) return null;
    if (value is double) return value;
    if (value is int) return value.toDouble();
    if (value is String) {
      try {
        return double.parse(value);
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  /// Cast sécurisé en int
  static int? toInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is double) return value.toInt();
    if (value is String) {
      try {
        return int.parse(value);
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  /// Cast sécurisé en String
  static String? toStringValue(dynamic value) {
    if (value == null) return null;
    if (value is String) return value;
    return value.toString();
  }

  /// Cast sécurisé en String (avec valeur par défaut)
  static String toStringDefault(dynamic value, [String defaultValue = '']) {
    return toStringValue(value) ?? defaultValue;
  }

  /// Cast sécurisé en double (avec valeur par défaut)
  static double toDoubleDefault(dynamic value, [double defaultValue = 0.0]) {
    return toDouble(value) ?? defaultValue;
  }

  /// Cast sécurisé en int (avec valeur par défaut)
  static int toIntDefault(dynamic value, [int defaultValue = 0]) {
    return toInt(value) ?? defaultValue;
  }

  /// Cast sécurisé en bool
  static bool? toBool(dynamic value) {
    if (value == null) return null;
    if (value is bool) return value;
    if (value is String) {
      return value.toLowerCase() == 'true' || value == '1';
    }
    if (value is num) return value != 0;
    return null;
  }

  /// Cast sécurisé en bool (avec valeur par défaut)
  static bool toBoolDefault(dynamic value, [bool defaultValue = false]) {
    return toBool(value) ?? defaultValue;
  }

  /// Cast sécurisé en DateTime
  static DateTime? toDateTime(dynamic value) {
    if (value == null) return null;
    if (value is DateTime) return value;
    if (value is String) {
      try {
        return DateTime.tryParse(value);
      } catch (_) {
        return null;
      }
    }
    // Gérer Timestamp de Firestore si nécessaire
    // if (value is Timestamp) return value.toDate();
    return null;
  }

  /// Cast sécurisé en DateTime (avec valeur par défaut)
  static DateTime toDateTimeDefault(dynamic value, [DateTime? defaultValue]) {
    return toDateTime(value) ?? defaultValue ?? DateTime.now();
  }
}
