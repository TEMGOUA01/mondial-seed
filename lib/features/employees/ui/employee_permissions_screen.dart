import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/permission_keys.dart';
import '../../../core/services/session_service.dart';
import '../../../core/theme/app_theme.dart';
import '../models/employee_model.dart';
import '../repositories/employee_repository_firestore.dart';

class EmployeePermissionsScreen extends StatelessWidget {
  const EmployeePermissionsScreen({super.key});

  Future<void> _updatePermissions(String userId, Map<String, bool> permissions) async {
    await FirebaseFirestore.instance.collection('users').doc(userId).update({
      'permissions': permissions,
    });
  }

  @override
  Widget build(BuildContext context) {
    final session = context.read<SessionService>();
    final storeId = session.currentUserStoreId ?? '';
    final currentUid = session.currentUserId ?? '';
    final canManagePermissions = session.canManagePermissions;

    if (!canManagePermissions) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Permissions employés'),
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

    if (storeId.isEmpty || currentUid.isEmpty) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Permissions employés'),
          backgroundColor: AppTheme.emeraldGreen,
          foregroundColor: Colors.white,
        ),
        body: const Center(child: Text('Magasin non défini')),
      );
    }

    final repo = EmployeeRepositoryFirestore();

    return FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      future: FirebaseFirestore.instance.collection('users').doc(currentUid).get(),
      builder: (context, userSnap) {
        if (userSnap.connectionState == ConnectionState.waiting) {
          return Scaffold(
            appBar: AppBar(
              title: const Text('Permissions employés'),
              backgroundColor: AppTheme.emeraldGreen,
              foregroundColor: Colors.white,
            ),
            body: const Center(child: CircularProgressIndicator()),
          );
        }

        if (userSnap.hasError) {
          return Scaffold(
            appBar: AppBar(
              title: const Text('Permissions employés'),
              backgroundColor: AppTheme.emeraldGreen,
              foregroundColor: Colors.white,
            ),
            body: Center(child: Text('Erreur: ${userSnap.error}')),
          );
        }

        final data = userSnap.data?.data();
        final firestoreStoreId = (data == null ? null : data['storeId'])?.toString().trim();

        final storeIdsToQuery = <String>{
          storeId,
          if (firestoreStoreId != null && firestoreStoreId.isNotEmpty) firestoreStoreId,
        }.where((s) => s.trim().isNotEmpty).toList();

        Stream<List<EmployeeModel>> employeesStream;
        if (storeIdsToQuery.length <= 1) {
          employeesStream = repo.watchEmployeesByStore(storeIdsToQuery.first);
        } else {
          employeesStream = Stream<List<EmployeeModel>>.multi((controller) {
            final merged = <String, EmployeeModel>{};
            final subs = <StreamSubscription<List<EmployeeModel>>>[];

            void emit() {
              controller.add(merged.values.toList());
            }

            for (final sid in storeIdsToQuery) {
              final sub = repo.watchEmployeesByStore(sid).listen(
                (list) {
                  for (final e in list) {
                    merged[e.id] = e;
                  }
                  emit();
                },
                onError: controller.addError,
              );
              subs.add(sub);
            }

            controller.onCancel = () async {
              for (final s in subs) {
                await s.cancel();
              }
            };
          });
        }

        return Scaffold(
          appBar: AppBar(
            title: const Text('Permissions employés'),
            backgroundColor: AppTheme.emeraldGreen,
            foregroundColor: Colors.white,
          ),
          body: StreamBuilder<List<EmployeeModel>>(
            stream: employeesStream,
            builder: (context, snapshot) {
              final employees = snapshot.data ?? const <EmployeeModel>[];

              if (snapshot.connectionState == ConnectionState.waiting && employees.isEmpty) {
                return const Center(child: CircularProgressIndicator());
              }

              if (employees.isEmpty) {
                return const Center(child: Text('Aucun employé trouvé'));
              }

              return ListView.builder(
                padding: const EdgeInsets.all(AppTheme.spacingL),
                itemCount: employees.length,
                itemBuilder: (context, index) {
                  final e = employees[index];
                  final perms = Map<String, bool>.from(PermissionKeys.empty())
                    ..addAll(PermissionKeys.normalize(e.permissions));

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
                            label: 'Créer / modifier produits',
                            value: perms[PermissionKeys.canCreateProduct] == true,
                            onChanged: (v) async {
                              perms[PermissionKeys.canCreateProduct] = v;
                              await _updatePermissions(e.id, perms);
                            },
                          ),
                          _permSwitch(
                            label: 'Voir marges',
                            value: perms[PermissionKeys.canViewMargins] == true,
                            onChanged: (v) async {
                              perms[PermissionKeys.canViewMargins] = v;
                              perms[PermissionKeys.viewMargins] = v;
                              await _updatePermissions(e.id, perms);
                            },
                          ),
                          _permSwitch(
                            label: 'Facturer (POS)',
                            value: perms[PermissionKeys.canBill] == true,
                            onChanged: (v) async {
                              perms[PermissionKeys.canBill] = v;
                              await _updatePermissions(e.id, perms);
                            },
                          ),
                          _permSwitch(
                            label: 'Transférer',
                            value: perms[PermissionKeys.canTransfer] == true,
                            onChanged: (v) async {
                              perms[PermissionKeys.canTransfer] = v;
                              await _updatePermissions(e.id, perms);
                            },
                          ),
                          _permSwitch(
                            label: 'Réceptionner',
                            value: perms[PermissionKeys.canReceive] == true,
                            onChanged: (v) async {
                              perms[PermissionKeys.canReceive] = v;
                              await _updatePermissions(e.id, perms);
                            },
                          ),
                          _permSwitch(
                            label: 'Voir stock global / rapports',
                            value: perms[PermissionKeys.canViewGlobalStock] == true,
                            onChanged: (v) async {
                              perms[PermissionKeys.canViewGlobalStock] = v;
                              await _updatePermissions(e.id, perms);
                            },
                          ),
                          _permSwitch(
                            label: 'Gérer permissions',
                            value: perms[PermissionKeys.canManagePermissions] == true,
                            onChanged: (v) async {
                              perms[PermissionKeys.canManagePermissions] = v;
                              await _updatePermissions(e.id, perms);
                            },
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        );
      },
    );
  }

  Widget _permSwitch({
    required String label,
    required bool value,
    required ValueChanged<bool> onChanged,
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
