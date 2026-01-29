import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import '../models/employee_model.dart';
import 'i_employee_repository.dart';

class EmployeeRepositoryFirestore implements IEmployeeRepository {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  static const String _collectionName = 'users';

  @override
  Future<void> createEmployee(EmployeeModel employee) async {
    await _firestore
        .collection(_collectionName)
        .doc(employee.id)
        .set(employee.toFirestore());
  }

  @override
  Stream<List<EmployeeModel>> watchEmployeesByStore(String storeId) {
    // Compat:
    // - Ancien modèle: users.storeId == storeId
    // - Nouveau modèle multi-magasin: users.storeIds array-contains storeId
    //
    // Firestore ne supporte pas un OR entre deux where sans query composite.
    // On fusionne donc 2 streams côté client.

    final byStoreId = _firestore
        .collection(_collectionName)
        .where('storeId', isEqualTo: storeId)
        .snapshots();

    final byStoreIds = _firestore
        .collection(_collectionName)
        .where('storeIds', arrayContains: storeId)
        .snapshots();

    return Stream<List<EmployeeModel>>.multi((controller) {
      QuerySnapshot<Map<String, dynamic>>? lastA;
      QuerySnapshot<Map<String, dynamic>>? lastB;

      void emitMerged() {
        final merged = <String, EmployeeModel>{};

        final aDocs = lastA?.docs ?? const <QueryDocumentSnapshot<Map<String, dynamic>>>[];
        final bDocs = lastB?.docs ?? const <QueryDocumentSnapshot<Map<String, dynamic>>>[];

        for (final doc in aDocs) {
          try {
            merged[doc.id] = EmployeeModel.fromFirestore(doc.id, doc.data());
          } catch (e) {
            debugPrint('❌ EmployeeRepositoryFirestore: parse error ${doc.id}: $e');
          }
        }

        for (final doc in bDocs) {
          if (merged.containsKey(doc.id)) continue;
          try {
            merged[doc.id] = EmployeeModel.fromFirestore(doc.id, doc.data());
          } catch (e) {
            debugPrint('❌ EmployeeRepositoryFirestore: parse error ${doc.id}: $e');
          }
        }

        controller.add(merged.values.toList());
      }

      final subA = byStoreId.listen(
        (snap) {
          lastA = snap;
          emitMerged();
        },
        onError: controller.addError,
      );

      final subB = byStoreIds.listen(
        (snap) {
          lastB = snap;
          emitMerged();
        },
        onError: controller.addError,
      );

      controller.onCancel = () async {
        await subA.cancel();
        await subB.cancel();
      };
    });
  }
}
