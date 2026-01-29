import 'hive_repository.dart';

import '../../features/debts/models/debt.dart';

class DebtsRepository extends HiveRepository<Debt> {
  DebtsRepository() : super('debts');

  Future<List<Debt>> getByStoreId(String storeId) async {
    final all = await getAll();
    return all.where((d) => d.storeId == storeId).toList();
  }

  Future<List<Debt>> getOpenByStoreId(String storeId) async {
    final all = await getByStoreId(storeId);
    return all.where((d) => d.status == 'open').toList();
  }
}
