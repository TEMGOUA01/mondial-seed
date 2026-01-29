import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../../../core/constants/permission_keys.dart';
import '../../../core/auth/data/firebase_auth_repository.dart';
import '../../../core/user/data/firestore_user_repository.dart';
import '../../../core/services/session_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../employees/models/employee_model.dart';
import '../../employees/repositories/employee_repository_firestore.dart';
import '../../employees/usecases/create_employee_usecase.dart';
import '../models/store.dart';
import '../services/store_service.dart';

class ManageStoresScreen extends StatefulWidget {
  const ManageStoresScreen({super.key});

  @override
  State<ManageStoresScreen> createState() => _ManageStoresScreenState();
}

class _ManageStoresScreenState extends State<ManageStoresScreen> {
  final _uuid = const Uuid();

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        await context.read<StoreService>().syncStoresOnce();
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Erreur synchronisation: $e'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    });
  }

  Future<void> _createStoreDialog(BuildContext context) async {
    final nameCtrl = TextEditingController();
    final addressCtrl = TextEditingController();
    final managerCtrl = TextEditingController();
    final managerEmailCtrl = TextEditingController();
    final managerPasswordCtrl = TextEditingController(text: '12345678');
    bool isWarehouse = false;
    bool isConsignment = false;

    final storeService = context.read<StoreService>();
    final messenger = ScaffoldMessenger.of(context);

    final ok = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Nouveau magasin'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Nom'),
                ),
                TextField(
                  controller: addressCtrl,
                  decoration: const InputDecoration(labelText: 'Adresse'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: managerCtrl,
                  decoration: const InputDecoration(labelText: 'Manager (nom)'),
                ),
                TextField(
                  controller: managerEmailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Manager (email)'),
                ),
                TextField(
                  controller: managerPasswordCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Manager (mot de passe)',
                  ),
                ),
                const SizedBox(height: 8),
                StatefulBuilder(
                  builder: (context, setInnerState) {
                    return SwitchListTile(
                      value: isWarehouse,
                      onChanged: (v) => setInnerState(() => isWarehouse = v),
                      title: const Text('Dépôt (Warehouse)'),
                    );
                  },
                ),
                StatefulBuilder(
                  builder: (context, setInnerState) {
                    return SwitchListTile(
                      value: isConsignment,
                      onChanged: (v) => setInnerState(() => isConsignment = v),
                      title: const Text('Dépôt-vente (Consignment)'),
                    );
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Annuler'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(true),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.goldenAccent,
                foregroundColor: Colors.black,
              ),
              child: const Text('Créer'),
            ),
          ],
        );
      },
    );

    if (ok != true) return;

    final name = nameCtrl.text.trim();
    final address = addressCtrl.text.trim();
    final manager = managerCtrl.text.trim();
    final managerEmail = managerEmailCtrl.text.trim().toLowerCase();
    final managerPassword = managerPasswordCtrl.text;

    if (name.isEmpty) return;

    final emailOk = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(managerEmail);
    if (manager.isEmpty || managerEmail.isEmpty || !emailOk) {
      if (mounted) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Le nom + un email valide du manager sont obligatoires'),
            backgroundColor: Colors.red,
          ),
        );
      }
      return;
    }
    if (managerPassword.trim().length < 6) {
      if (mounted) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Mot de passe manager: minimum 6 caractères'),
            backgroundColor: Colors.red,
          ),
        );
      }
      return;
    }

    final id = _uuid.v4();

    try {
      await storeService.createStore(
        id: id,
        name: name,
        address: address,
        managerName: manager,
        isWarehouse: isWarehouse,
        isConsignment: isConsignment,
      );

      final useCase = CreateEmployeeUseCase(
        FirebaseAuthRepository(),
        FirestoreUserRepository(),
      );

      final result = await useCase.execute(
        name: manager,
        email: managerEmail,
        role: 'manager',
        storeId: id,
        defaultPassword: managerPassword,
      );

      if (!result.success) {
        await storeService.deleteStore(id);
        if (mounted) {
          messenger.showSnackBar(
            SnackBar(
              content: Text(result.errorMessage ?? 'Erreur création manager'),
              backgroundColor: Colors.red,
            ),
          );
        }
        return;
      }

      if (mounted) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Magasin + manager créés avec succès')),
        );
      }
    } catch (e) {
      try {
        await storeService.deleteStore(id);
      } catch (_) {
        // ignore
      }
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text('Erreur création magasin/manager: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = context.read<SessionService>();
    final canManage = session.canManageStores;

    if (!canManage) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Gestion des magasins'),
          backgroundColor: AppTheme.emeraldGreen,
          foregroundColor: Colors.white,
        ),
        body: Padding(
          padding: const EdgeInsets.all(AppTheme.spacingL),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.lock, color: Colors.red, size: 48),
              const SizedBox(height: AppTheme.spacingM),
              Text(
                'Accès refusé: permission requise.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ],
          ),
        ),
      );
    }

    final storeService = context.read<StoreService>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Gestion des magasins'),
        backgroundColor: AppTheme.emeraldGreen,
        foregroundColor: Colors.white,
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _createStoreDialog(context),
        backgroundColor: AppTheme.goldenAccent,
        foregroundColor: Colors.black,
        child: const Icon(Icons.add),
      ),
      body: StreamBuilder<List<Store>>(
        stream: storeService.watchStores(activeOnly: false),
        initialData: const <Store>[],
        builder: (context, snapshot) {
          final stores = snapshot.data ?? const <Store>[];

          if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          if (stores.isEmpty) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Aucun magasin en local'),
                ],
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.all(AppTheme.spacingL),
            itemCount: stores.length,
            itemBuilder: (context, index) {
              final store = stores[index];

              return Card(
                child: ExpansionTile(
                  title: Row(
                    children: [
                      Expanded(child: Text(store.name)),
                      if (store.isWarehouse)
                        const Padding(
                          padding: EdgeInsets.only(left: 8),
                          child: Chip(label: Text('Dépôt')),
                        ),
                      if (store.isConsignment)
                        const Padding(
                          padding: EdgeInsets.only(left: 8),
                          child: Chip(label: Text('Dépôt-vente')),
                        ),
                    ],
                  ),
                  subtitle: Text('${store.address} • ${store.managerName}'),
                  trailing: Switch(
                    value: store.isActive,
                    onChanged: (v) async {
                      await storeService.setStoreActive(store.id, v);
                    },
                  ),
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppTheme.spacingL,
                      ),
                      child: SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Magasin en dépôt-vente'),
                        value: store.isConsignment,
                        onChanged: (v) async {
                          await storeService.setStoreConsignment(store.id, v);
                        },
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppTheme.spacingL,
                        vertical: AppTheme.spacingM,
                      ),
                      child: _EmployeesPermissionsSection(storeId: store.id),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _EmployeesPermissionsSection extends StatelessWidget {
  final String storeId;

  const _EmployeesPermissionsSection({required this.storeId});

  Future<void> _updatePermissions(String userId, Map<String, bool> permissions) async {
    await FirebaseFirestore.instance.collection('users').doc(userId).update({
      'permissions': permissions,
    });
  }

  @override
  Widget build(BuildContext context) {
    final repo = EmployeeRepositoryFirestore();
    final canManagePermissions = context.read<SessionService>().canManagePermissions;

    return StreamBuilder<List<EmployeeModel>>(
      stream: repo.watchEmployeesByStore(storeId),
      builder: (context, snapshot) {
        final employees = snapshot.data ?? const <EmployeeModel>[];

        if (snapshot.connectionState == ConnectionState.waiting && employees.isEmpty) {
          return const Center(child: CircularProgressIndicator());
        }

        if (employees.isEmpty) {
          return const Text('Aucun employé dans ce magasin.');
        }

        return Column(
          children: employees.map((e) {
            final perms = Map<String, bool>.from(PermissionKeys.empty())..addAll(e.permissions);

            return Card(
              margin: const EdgeInsets.only(bottom: AppTheme.spacingM),
              child: Padding(
                padding: const EdgeInsets.all(AppTheme.spacingM),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(e.name, style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 4),
                    Text(e.email, style: Theme.of(context).textTheme.bodySmall),
                    const SizedBox(height: AppTheme.spacingM),
                    _permSwitch(
                      context: context,
                      label: 'Peut transférer',
                      value: perms[PermissionKeys.canTransfer] == true,
                      onChanged: canManagePermissions ? (v) async {
                        perms[PermissionKeys.canTransfer] = v;
                        await _updatePermissions(e.id, perms);
                      } : null,
                    ),
                    _permSwitch(
                      context: context,
                      label: 'Peut réceptionner',
                      value: perms[PermissionKeys.canReceive] == true,
                      onChanged: canManagePermissions ? (v) async {
                        perms[PermissionKeys.canReceive] = v;
                        await _updatePermissions(e.id, perms);
                      } : null,
                    ),
                    _permSwitch(
                      context: context,
                      label: 'Voir marges',
                      value: perms[PermissionKeys.viewMargins] == true,
                      onChanged: canManagePermissions ? (v) async {
                        perms[PermissionKeys.viewMargins] = v;
                        await _updatePermissions(e.id, perms);
                      } : null,
                    ),
                    _permSwitch(
                      context: context,
                      label: 'Gérer magasins',
                      value: perms[PermissionKeys.manageStores] == true,
                      onChanged: canManagePermissions ? (v) async {
                        perms[PermissionKeys.manageStores] = v;
                        await _updatePermissions(e.id, perms);
                      } : null,
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }

  Widget _permSwitch({
    required BuildContext context,
    required String label,
    required bool value,
    required ValueChanged<bool>? onChanged,
  }) {
    return SwitchListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      title: Text(label),
      value: value,
      onChanged: onChanged,
    );
  }
}
