import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';

/// Service pour déboguer les boxes Hive
/// Accessible uniquement en mode debug
class DebugHiveService {
  DebugHiveService._();

  static final DebugHiveService instance = DebugHiveService._();

  /// Liste des noms de boxes connues dans l'application
  /// Seules les boxes ouvertes au démarrage dans main.dart
  static const List<String> knownBoxNames = [
    'pending_sales',      // Ouverte dans main.dart
    'local_products',     // Ouverte dans main.dart
    'orders_pending',     // Ouverte dans main.dart
  ];

  /// Boxes qui peuvent être ouvertes à la demande
  static const List<String> optionalBoxNames = [
    'dashboard_data',     // Repository dashboard - ouverte automatiquement
    'reports_box',        // Ouverte dans ReportsScreen
    'current_user',       // Potentiellement ouverte par SessionService
    'daily_sales',        // Pas encore utilisée
    'session',           // Pas encore utilisée
  ];

  /// Obtient toutes les boxes ouvertes
  List<Box> getOpenedBoxes() {
    final openedBoxes = <Box>[];

    debugPrint('🔍 DebugHiveService: Recherche des boxes ouvertes...');

    // Lister toutes les boxes enregistrées dans Hive
    final registeredBoxes = <String>[];
    registeredBoxes.addAll(knownBoxNames);
    registeredBoxes.addAll(optionalBoxNames);

    debugPrint('📦 Recherche de ${registeredBoxes.length} boxes enregistrées');

    for (final boxName in registeredBoxes) {
      if (Hive.isBoxOpen(boxName)) {
        try {
          final box = Hive.box(boxName);
          openedBoxes.add(box);
          debugPrint('✅ Box $boxName trouvée (${box.length} éléments)');
        } catch (e) {
          debugPrint('⚠️ Box $boxName ouverte mais inaccessible: $e');
        }
      } else {
        debugPrint('ℹ️ Box $boxName non ouverte');
      }
    }

    debugPrint('📊 Total: ${openedBoxes.length} boxes ouvertes trouvées');

    return openedBoxes;
  }

  /// Obtient les informations d'une box
  HiveBoxInfo getBoxInfo(Box box) {
    final entries = <HiveBoxEntry>[];

    for (final key in box.keys) {
      try {
        final value = box.get(key);
        entries.add(HiveBoxEntry(
          key: key,
          value: value,
          jsonValue: _valueToJson(value),
        ));
      } catch (e) {
        entries.add(HiveBoxEntry(
          key: key,
          value: 'Erreur: $e',
          jsonValue: '{"error": "$e"}',
        ));
      }
    }

    return HiveBoxInfo(
      name: box.name,
      length: box.length,
      isOpen: box.isOpen,
      entries: entries,
    );
  }

  /// Vide une box (uniquement en mode debug)
  Future<void> clearBox(String boxName) async {
    assert(kDebugMode, 'Cette méthode ne doit être utilisée qu\'en mode debug');

    try {
      final box = Hive.box(boxName);
      await box.clear();
      debugPrint('Box $boxName vidée avec succès');
    } catch (e) {
      debugPrint('Erreur lors de la vidange de la box $boxName: $e');
      rethrow;
    }
  }

  /// Convertit une valeur en JSON lisible
  String _valueToJson(dynamic value) {
    try {
      if (value == null) return 'null';

      // Si c'est déjà une string, on essaie de la parser comme JSON
      if (value is String) {
        try {
          final parsed = json.decode(value);
          return const JsonEncoder.withIndent('  ').convert(parsed);
        } catch (_) {
          return value;
        }
      }

      // Pour les objets complexes (models Hive), on utilise toJson si disponible
      if (value != null && value.toJson != null) {
        final jsonMap = value.toJson();
        return const JsonEncoder.withIndent('  ').convert(jsonMap);
      }

      // Pour les maps et listes
      if (value is Map || value is List) {
        return const JsonEncoder.withIndent('  ').convert(value);
      }

      // Valeurs primitives
      return value.toString();
    } catch (e) {
      return 'Erreur de conversion: $e';
    }
  }
}

/// Informations sur une box Hive
class HiveBoxInfo {
  final String name;
  final int length;
  final bool isOpen;
  final List<HiveBoxEntry> entries;

  const HiveBoxInfo({
    required this.name,
    required this.length,
    required this.isOpen,
    required this.entries,
  });

  bool get isEmpty => length == 0;
}

/// Entrée d'une box Hive
class HiveBoxEntry {
  final dynamic key;
  final dynamic value;
  final String jsonValue;

  const HiveBoxEntry({
    required this.key,
    required this.value,
    required this.jsonValue,
  });
}

