import '../models/employee_model.dart';

abstract class IEmployeeRepository {
  /// Crée un nouvel employé dans Firestore
  Future<void> createEmployee(EmployeeModel employee);

  /// Surveille les employés d'un magasin spécifique en temps réel
  Stream<List<EmployeeModel>> watchEmployeesByStore(String storeId);
}
