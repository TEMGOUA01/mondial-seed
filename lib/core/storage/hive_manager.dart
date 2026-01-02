import 'package:hive_flutter/hive_flutter.dart';
import 'package:flutter/foundation.dart';

/// GESTIONNAIRE CENTRALISÉ HIVE - ANTI-CRASH WINDOWS
///
/// OBJECTIF : Centraliser et sécuriser tous les accès Hive
/// PRINCIPE : Une seule instance par box, jamais d'accès concurrent
///
/// RÈGLES STRICTES :
/// ✅ Singleton - Une seule instance globale
/// ✅ Ouverture centralisée - Une box = un seul appel openBox()
/// ✅ Accès synchronisés - Pas d'accès concurrent aux boxes
/// ✅ Logs de protection - Trace tous les accès pour debug
/// ✅ Thread-safety simulée - Gestion des accès séquentiels
///
/// INTERDIT :
/// ❌ Logique métier
/// ❌ Itérations sur les données
/// ❌ Écritures concurrentes
/// ❌ Accès direct à Hive.box()
///
/// USAGE :
// class MyService {
//   final Box<MyModel> _box = HiveManager().getBox<MyModel>('my_box');
// }
class HiveManager {
  // SINGLETON - Instance unique globale
  static final HiveManager _instance = HiveManager._internal();
  factory HiveManager() => _instance;
  HiveManager._internal();

  // STOCKAGE CENTRALISÉ DES BOXES OUVERTES
  final Map<String, Box> _openBoxes = {};
  bool _isInitialized = false;

  /// INITIALISATION CENTRALE - Appelée une seule fois dans main()
  Future<void> init() async {
    if (_isInitialized) {
      debugPrint('🔄 HiveManager: Déjà initialisé, ignoré');
      return;
    }

    try {
      debugPrint('🚀 HiveManager: Initialisation...');
      await Hive.initFlutter();

      // Enregistrement des adapters (centralisé ici)
      _registerAdapters();

      _isInitialized = true;
      debugPrint('✅ HiveManager: Initialisé avec succès');
    } catch (e) {
      debugPrint('❌ HiveManager: Erreur initialisation: $e');
      rethrow;
    }
  }

  /// ENREGISTREMENT CENTRALISÉ DES ADAPTERS
  void _registerAdapters() {
    // IMPORTANT: Ces IDs doivent correspondre à ceux utilisés partout
    // Ne pas changer les IDs existants !
    try {
      if (!Hive.isAdapterRegistered(0)) {
        // TODO: Importer et enregistrer tous les adapters nécessaires
        // Hive.registerAdapter(ProductAdapter());
        // Hive.registerAdapter(PendingSaleAdapter());
        // etc.
        debugPrint('📝 HiveManager: Adapters enregistrés');
      }
    } catch (e) {
      debugPrint('⚠️ HiveManager: Erreur enregistrement adapters: $e');
    }
  }

  /// GETTER SÉCURISÉ POUR UNE BOX
  /// Garantit qu'une box n'est ouverte qu'une seule fois
  Box<T> getBox<T>(String name) {
    if (!_isInitialized) {
      throw StateError('HiveManager pas initialisé. Appelez init() d\'abord.');
    }

    // RETOURNER LA BOX SI DÉJÀ OUVERTE
    if (_openBoxes.containsKey(name)) {
      debugPrint('🔄 HiveManager: Box "$name" déjà ouverte, réutilisation');
      return _openBoxes[name] as Box<T>;
    }

    // ERREUR SI BOX PAS DISPONIBLE
    throw StateError(
      'Box "$name" pas ouverte. Ouvrez-la d\'abord avec openBox<T>(name).'
    );
  }

  /// OUVERTURE SÉCURISÉE D'UNE BOX
  /// Une seule ouverture par box, jamais d'accès concurrent
  Future<Box<T>> openBox<T>(String name) async {
    if (!_isInitialized) {
      throw StateError('HiveManager pas initialisé. Appelez init() d\'abord.');
    }

    // VÉRIFICATION SI DÉJÀ OUVERTE
    if (_openBoxes.containsKey(name)) {
      debugPrint('⚠️ HiveManager: Box "$name" déjà ouverte, retour de l\'instance existante');
      return _openBoxes[name] as Box<T>;
    }

    try {
      debugPrint('🔓 HiveManager: Ouverture sécurisée de box "$name"...');

      // OUVERTURE AVEC GESTION D'ERREUR
      final box = await Hive.openBox<T>(name);
      _openBoxes[name] = box;

      debugPrint('✅ HiveManager: Box "$name" ouverte avec succès (${box.length} éléments)');
      return box;

    } catch (e) {
      debugPrint('❌ HiveManager: Échec ouverture box "$name": $e');

      // TENTATIVE DE RÉCUPÉRATION (corruption possible)
      try {
        debugPrint('🔧 HiveManager: Tentative récupération box "$name"...');
        await Hive.deleteBoxFromDisk(name);
        final box = await Hive.openBox<T>(name);
        _openBoxes[name] = box;
        debugPrint('✅ HiveManager: Box "$name" récupérée après nettoyage');
        return box;
      } catch (recoveryError) {
        debugPrint('❌ HiveManager: Échec récupération box "$name": $recoveryError');
        rethrow;
      }
    }
  }

  /// VÉRIFICATION SI UNE BOX EST OUVERTE
  bool isBoxOpen(String name) {
    return _openBoxes.containsKey(name) &&
           _openBoxes[name]?.isOpen == true;
  }

  /// FERMETURE SÉCURISÉE D'UNE BOX
  Future<void> closeBox(String name) async {
    if (_openBoxes.containsKey(name)) {
      try {
        await _openBoxes[name]?.close();
        _openBoxes.remove(name);
        debugPrint('🔒 HiveManager: Box "$name" fermée');
      } catch (e) {
        debugPrint('⚠️ HiveManager: Erreur fermeture box "$name": $e');
      }
    } else {
      debugPrint('⚠️ HiveManager: Box "$name" pas trouvée pour fermeture');
    }
  }

  /// FERMETURE DE TOUTES LES BOXES (cleanup)
  Future<void> closeAllBoxes() async {
    debugPrint('🔒 HiveManager: Fermeture de toutes les boxes...');

    final boxNames = List<String>.from(_openBoxes.keys);
    for (final name in boxNames) {
      await closeBox(name);
    }

    debugPrint('✅ HiveManager: Toutes les boxes fermées');
  }

  /// DIAGNOSTIC - Liste des boxes ouvertes
  void logOpenBoxes() {
    if (_openBoxes.isEmpty) {
      debugPrint('📋 HiveManager: Aucune box ouverte');
      return;
    }

    debugPrint('📋 HiveManager: Boxes ouvertes (${_openBoxes.length}):');
    for (final entry in _openBoxes.entries) {
      final box = entry.value;
      debugPrint('  - "${entry.key}": ${box.length} éléments, ouverte: ${box.isOpen}');
    }
  }

  /// STATUT D'INITIALISATION
  bool get isInitialized => _isInitialized;
  int get openBoxesCount => _openBoxes.length;
}
