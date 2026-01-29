import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback_utils.dart';
import '../../../core/constants/user_roles.dart';
import '../../../core/auth/data/firebase_auth_repository.dart';
import '../../../core/user/data/firestore_user_repository.dart';
import '../../stores/models/store.dart';
import '../../stores/services/store_service.dart';
import '../usecases/create_employee_usecase.dart';

class CreateEmployeeScreen extends StatefulWidget {
  const CreateEmployeeScreen({super.key});

  @override
  State<CreateEmployeeScreen> createState() => _CreateEmployeeScreenState();
}

class _CreateEmployeeScreenState extends State<CreateEmployeeScreen> {
  final _formKey = GlobalKey<FormState>();
  late final CreateEmployeeUseCase _createEmployeeUseCase;
  bool _isLoading = false;
  final TextEditingController _passwordController =
      TextEditingController(text: '12345678');

  @override
  void initState() {
    super.initState();
    final authRepository = FirebaseAuthRepository();
    final userRepository = FirestoreUserRepository();
    _createEmployeeUseCase = CreateEmployeeUseCase(
      authRepository,
      userRepository,
    );
  }

  @override
  void dispose() {
    _passwordController.dispose();
    super.dispose();
  }

  String _name = '';
  String _email = '';
  UserRole _role = UserRole.commercial;
  String? _selectedStoreId;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Créer un employé'),
        backgroundColor: AppTheme.emeraldGreen,
        foregroundColor: Colors.white,
      ),
      body: Padding(
        padding: const EdgeInsets.all(AppTheme.spacingL),
        child: Form(
          key: _formKey,
          child: ListView(
            children: [
              TextFormField(
                decoration: const InputDecoration(
                  labelText: 'Nom de l\'employé',
                ),
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Veuillez entrer un nom';
                  }
                  return null;
                },
                onSaved: (value) {
                  _name = value!;
                },
              ),
              const SizedBox(height: AppTheme.spacingM),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: StreamBuilder<List<Store>>(
                      stream: context
                          .read<StoreService>()
                          .watchStores(activeOnly: false),
                      initialData: const <Store>[],
                      builder: (context, snap) {
                        final stores = snap.data ?? const <Store>[];
                        final items = stores
                            .map(
                              (s) => DropdownMenuItem<String>(
                                value: s.id,
                                child: Text(
                                  s.isActive ? s.name : '${s.name} (inactif)',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList();

                        final canUseSelected = _selectedStoreId != null &&
                            _selectedStoreId!.isNotEmpty &&
                            items.any((e) => e.value == _selectedStoreId);

                        return DropdownButtonFormField<String>(
                          initialValue: canUseSelected ? _selectedStoreId : null,
                          decoration: const InputDecoration(
                            labelText: 'Magasin',
                          ),
                          items: items,
                          isExpanded: true,
                          onChanged: (value) {
                            setState(() {
                              _selectedStoreId = value;
                            });
                          },
                          validator: (_) {
                            if (_selectedStoreId == null || _selectedStoreId!.isEmpty) {
                              return 'Magasin requis';
                            }
                            return null;
                          },
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: AppTheme.spacingM),
                  Expanded(
                    flex: 1,
                    child: DropdownButtonFormField<UserRole>(
                      initialValue: _role,
                      decoration: const InputDecoration(labelText: 'Rôle'),
                      items: UserRole.values.map((role) {
                        return DropdownMenuItem(
                          value: role,
                          child: Text(role.displayName),
                        );
                      }).toList(),
                      onChanged: (value) {
                        setState(() {
                          _role = value!;
                        });
                      },
                      validator: (value) {
                        if (value == null) {
                          return 'Rôle requis';
                        }
                        return null;
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppTheme.spacingM),
              TextFormField(
                decoration: const InputDecoration(labelText: 'Email'),
                keyboardType: TextInputType.emailAddress,
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Veuillez entrer un email';
                  }
                  // Validation basique d'email
                  if (!value.contains('@')) {
                    return 'Veuillez entrer un email valide';
                  }
                  return null;
                },
                onSaved: (value) {
                  _email = value!;
                },
              ),
              const SizedBox(height: AppTheme.spacingM),
              TextFormField(
                controller: _passwordController,
                decoration: const InputDecoration(
                  labelText: 'Mot de passe (par défaut)',
                ),
                validator: (value) {
                  final v = value ?? '';
                  if (v.trim().length < 6) {
                    return 'Minimum 6 caractères';
                  }
                  return null;
                },
              ),
              const SizedBox(height: AppTheme.spacingXL),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _createEmployee,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.emeraldGreen,
                    foregroundColor: Colors.white,
                  ),
                  child: _isLoading
                      ? const CircularProgressIndicator(color: Colors.white)
                      : const Text('Créer employé'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _createEmployee() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    _formKey.currentState!.save();

    setState(() {
      _isLoading = true;
    });

    try {
      final storeId = _selectedStoreId;
      if (storeId == null || storeId.isEmpty) return;

      final result = await _createEmployeeUseCase.execute(
        name: _name,
        email: _email,
        role: _role.name,
        storeId: storeId,
        defaultPassword: _passwordController.text,
      );

      if (result.success) {
        if (mounted) {
          FeedbackUtils.showSuccessSnackBar(
            context,
            'Employé créé avec succès',
          );
          Navigator.of(context).pop();
        }
      } else {
        if (mounted) {
          FeedbackUtils.showErrorSnackBar(
            context,
            result.errorMessage ?? 'Erreur lors de la création de l\'employé',
          );
        }
      }
    } catch (e) {
      if (mounted) {
        FeedbackUtils.showErrorSnackBar(context, 'Erreur inattendue: $e');
      }
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }
}
