import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';
import 'cart_item.dart';

/// Adapter ULTRA-SÉCURISÉ pour PendingSale - ANTI-CRASH WINDOWS
/// Gestion complète des données corrompues, null, et évolution de schéma
class PendingSaleAdapter extends TypeAdapter<PendingSale> {
  @override
  final int typeId = 0;

  @override
  PendingSale read(BinaryReader reader) {
    try {
      final numOfFields = reader.readByte();
      final fields = <int, dynamic>{};

      // Lecture sécurisée des champs avec gestion des erreurs partielles
      for (int i = 0; i < numOfFields; i++) {
        try {
          final fieldIndex = reader.readByte();
          final fieldValue = reader.read();
          fields[fieldIndex] = fieldValue;
        } catch (fieldError) {
          debugPrint('⚠️ PendingSaleAdapter: Erreur lecture champ $i: $fieldError');
          // Continue avec les autres champs
        }
      }

      // Conversion SÉCURISÉE avec gestion des types inattendus
      return PendingSale.safe(
        id: _safeString(fields[0]),
        items: _safeCartItemList(fields[1]),
        totalAmount: _safeDouble(fields[2]),
        itemCount: _safeInt(fields[3]),
        createdAt: _safeDateTime(fields[4]),
        userId: _safeString(fields[5]),
        storeId: _safeString(fields[6]),
        paymentMethod: _safeString(fields[7]),
      );

    } catch (e) {
      // Erreur CRITIQUE de désérialisation - fallback sécurisé
      debugPrint('🚨 PendingSaleAdapter: Erreur critique désérialisation, fallback: $e');
      return PendingSale.safe();
    }
  }

  @override
  void write(BinaryWriter writer, PendingSale obj) {
    try {
      writer
        ..writeByte(8) // Nombre de champs
        ..writeByte(0)
        ..write(obj.id ?? '')
        ..writeByte(1)
        ..write(obj.items ?? [])
        ..writeByte(2)
        ..write(obj.totalAmount ?? 0.0)
        ..writeByte(3)
        ..write(obj.itemCount ?? 0)
        ..writeByte(4)
        ..write(obj.createdAt ?? DateTime.now())
        ..writeByte(5)
        ..write(obj.userId ?? '')
        ..writeByte(6)
        ..write(obj.storeId ?? '')
        ..writeByte(7)
        ..write(obj.paymentMethod ?? 'Cash');
    } catch (e) {
      debugPrint('❌ PendingSaleAdapter: Erreur écriture: $e');
      // En cas d'erreur d'écriture, on ne crash pas - les données sont perdues mais l'app continue
    }
  }

  // MÉTHODES UTILITAIRES ULTRA-SÉCURISÉES

  /// Conversion sécurisée en String avec fallback
  String? _safeString(dynamic value) {
    if (value == null) return null;
    if (value is String) return value.isEmpty ? null : value;
    return value.toString().isEmpty ? null : value.toString();
  }

  /// Conversion sécurisée en double avec fallback
  double? _safeDouble(dynamic value) {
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

  /// Conversion sécurisée en int avec fallback
  int? _safeInt(dynamic value) {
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

  /// Conversion sécurisée en DateTime avec fallback
  DateTime? _safeDateTime(dynamic value) {
    if (value == null) return null;
    if (value is DateTime) return value;
    if (value is int) return DateTime.fromMillisecondsSinceEpoch(value);
    if (value is String) {
      try {
        return DateTime.parse(value);
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  /// Conversion sécurisée en List<CartItem> avec fallback
  List<CartItem>? _safeCartItemList(dynamic value) {
    if (value == null) return null;
    if (value is List<CartItem>) return value;
    if (value is List) {
      try {
        return value.cast<CartItem>();
      } catch (_) {
        debugPrint('⚠️ PendingSaleAdapter: Impossible de convertir en List<CartItem>');
        return [];
      }
    }
    return [];
  }
}

/// Modèle sécurisé pour les ventes en attente
/// Compatible avec les anciennes données Hive corrompues
class PendingSale {
  final String id;
  final List<CartItem> items;
  final double totalAmount;
  final int itemCount;
  final DateTime createdAt;
  final String userId;
  final String storeId;
  final String paymentMethod;

  /// Constructeur sécurisé avec valeurs par défaut pour rétrocompatibilité
  /// Évite les crashes Hive avec données corrompues/null
  PendingSale({
    this.id = '',
    List<CartItem>? items,
    this.totalAmount = 0.0,
    this.itemCount = 0,
    DateTime? createdAt,
    this.userId = '',
    this.storeId = '',
    this.paymentMethod = 'Cash',
  }) :
    items = items ?? [],
    createdAt = createdAt ?? DateTime.now();

  /// Factory pour créer depuis des données potentiellement corrompues
  /// Utilisé par l'adapter Hive en cas de données null
  factory PendingSale.safe({
    String? id,
    List<CartItem>? items,
    double? totalAmount,
    int? itemCount,
    DateTime? createdAt,
    String? userId,
    String? storeId,
    String? paymentMethod,
  }) {
    return PendingSale(
      id: id ?? '',
      items: items ?? [],
      totalAmount: totalAmount ?? 0.0,
      itemCount: itemCount ?? 0,
      createdAt: createdAt ?? DateTime.now(),
      userId: userId ?? '',
      storeId: storeId ?? '',
      paymentMethod: paymentMethod ?? 'Cash',
    );
  }
}
