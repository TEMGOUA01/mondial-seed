import 'dart:async';

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:provider/provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/services/session_service.dart';
import '../../../app/routes/app_routes.dart';
import '../models/employee_model.dart';
import '../repositories/i_employee_repository.dart';
import '../repositories/employee_repository_firestore.dart';

class EmployeesListScreen extends StatefulWidget {
  const EmployeesListScreen({super.key});

  @override
  State<EmployeesListScreen> createState() => _EmployeesListScreenState();
}

class _EmployeesListScreenState extends State<EmployeesListScreen> {
  late final IEmployeeRepository _employeeRepository;

  @override
  void initState() {
    super.initState();
    _employeeRepository = EmployeeRepositoryFirestore();
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionService>();
    final storeId = session.currentUserStoreId;
    final currentUid = session.currentUserId;
    final canManagePermissions = session.canManagePermissions;

    if (storeId == null || storeId.isEmpty || currentUid == null || currentUid.isEmpty) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Employés'),
          backgroundColor: AppTheme.emeraldGreen,
          foregroundColor: Colors.white,
        ),
        body: const Center(
          child: Text('Erreur: Impossible de récupérer le magasin actuel'),
        ),
      );
    }

    // IMPORTANT:
    // Le storeId en session peut être résolu (UUID) alors que certains documents users
    // utilisent encore un alias (ex: "yassa"). Pour lister les employés correctement,
    // on utilise le storeId stocké dans le document Firestore du user connecté.
    return FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      future: FirebaseFirestore.instance.collection('users').doc(currentUid).get(),
      builder: (context, userSnap) {
        if (userSnap.connectionState == ConnectionState.waiting) {
          return Scaffold(
            appBar: AppBar(
              title: const Text('Employés'),
              backgroundColor: AppTheme.emeraldGreen,
              foregroundColor: Colors.white,
            ),
            body: const Center(child: CircularProgressIndicator()),
          );
        }

        if (userSnap.hasError) {
          return Scaffold(
            appBar: AppBar(
              title: const Text('Employés'),
              backgroundColor: AppTheme.emeraldGreen,
              foregroundColor: Colors.white,
            ),
            body: Center(child: Text('Erreur: ${userSnap.error}')),
          );
        }

        final data = userSnap.data?.data();
        final firestoreStoreId = (data == null ? null : data['storeId'])?.toString().trim();

        // Certains comptes ont users.storeId="yassa" (alias) alors que la session utilise
        // un storeId résolu (UUID) via AuthService. Certains employés peuvent être créés
        // avec l'un ou l'autre. Pour éviter "Aucun employé trouvé", on fusionne les streams.
        final storeIdsToQuery = <String>{
          storeId,
          if (firestoreStoreId != null && firestoreStoreId.isNotEmpty) firestoreStoreId,
        }.where((s) => s.trim().isNotEmpty).toList();

        Stream<List<EmployeeModel>> employeesStream;
        if (storeIdsToQuery.length <= 1) {
          employeesStream = _employeeRepository.watchEmployeesByStore(storeIdsToQuery.first);
        } else {
          employeesStream = Stream<List<EmployeeModel>>.multi((controller) {
            final merged = <String, EmployeeModel>{};
            final subs = <StreamSubscription<List<EmployeeModel>>>[];

            void emit() {
              controller.add(merged.values.toList());
            }

            for (final sid in storeIdsToQuery) {
              final sub = _employeeRepository.watchEmployeesByStore(sid).listen(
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
            title: const Text('Employés'),
            backgroundColor: AppTheme.emeraldGreen,
            foregroundColor: Colors.white,
            actions: [
              if (canManagePermissions)
                IconButton(
                  icon: const Icon(Icons.security),
                  tooltip: 'Permissions',
                  onPressed: () {
                    Navigator.of(context).pushNamed(AppRoutes.employeePermissions);
                  },
                ),
              IconButton(
                icon: const Icon(Icons.add),
                onPressed: canManagePermissions
                    ? () {
                        Navigator.of(context).pushNamed(AppRoutes.createEmployee);
                      }
                    : null,
              ),
            ],
          ),
          floatingActionButton: canManagePermissions
              ? FloatingActionButton(
                  onPressed: () {
                    Navigator.of(context).pushNamed(AppRoutes.createEmployee);
                  },
                  child: const Icon(Icons.add),
                )
              : null,
          body: StreamBuilder<List<EmployeeModel>>(
            stream: employeesStream,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }

              if (snapshot.hasError) {
                return Center(child: Text('Erreur: ${snapshot.error}'));
              }

              final employees = snapshot.data ?? [];

              if (employees.isEmpty) {
                return const Center(child: Text('Aucun employé trouvé'));
              }

              return ListView.builder(
                padding: const EdgeInsets.all(AppTheme.spacingM),
                itemCount: employees.length,
                itemBuilder: (context, index) {
                  final employee = employees[index];
                  return Card(
                    margin: const EdgeInsets.only(bottom: AppTheme.spacingS),
                    child: ListTile(
                      title: Text(
                        employee.name,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(employee.email),
                          Text(
                            '${_getRoleDisplayName(employee.role)} • ${_getStatusText(employee.isActive)}',
                            style: TextStyle(
                              color: employee.isActive ? Colors.green : Colors.red,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                      trailing: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppTheme.spacingS,
                          vertical: AppTheme.spacingXS,
                        ),
                        decoration: BoxDecoration(
                          color: employee.isActive ? Colors.green : Colors.red,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          employee.isActive ? 'Actif' : 'Inactif',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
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

  String _getRoleDisplayName(String role) {
    switch (role) {
      case 'patronne':
        return 'Patronne';
      case 'caissiere':
        return 'Caissière';
      case 'comptable':
        return 'Comptable';
      case 'stock':
        return 'Stock';
      default:
        return role;
    }
  }

  String _getStatusText(bool isActive) {
    return isActive ? 'Actif' : 'Inactif';
  }
}
