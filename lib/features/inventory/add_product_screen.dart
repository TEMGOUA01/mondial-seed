import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:untitled/features/inventory/services/product_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/feedback_utils.dart';
import '../../core/services/session_service.dart';

class AddProductScreen extends StatefulWidget {
  const AddProductScreen({super.key});

  @override
  State<AddProductScreen> createState() => _AddProductScreenState();
}

class _AddProductScreenState extends State<AddProductScreen> {
  final _formKey = GlobalKey<FormState>();
  late final ProductService _productService;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _productService = Provider.of<ProductService>(context, listen: false);
  }

  String _name = '';
  String _sku = '';
  String _category = 'Légumes'; // Valeur par défaut
  String _price = '';
  String _costPrice = '';
  String _quantity = '';
  DateTime? _expirationDate;

  final List<String> _categories = ['Légumes', 'Semences', 'Engrais', 'Matériel'];

  @override
  Widget build(BuildContext context) {
    final sessionService = context.read<SessionService>();
    final canCreateProduct = sessionService.canCreateProduct;
    final canViewMargins = sessionService.canViewMargins;

    if (!canCreateProduct) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Ajouter un produit'),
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

    return Scaffold(
      appBar: AppBar(
        title: const Text('Ajouter un produit'),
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
                decoration: const InputDecoration(labelText: 'Nom du produit'),
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Veuillez entrer un nom de produit';
                  }
                  return null;
                },
                onSaved: (value) {
                  _name = value!;
                },
              ),
              const SizedBox(height: AppTheme.spacingM),
              TextFormField(
                decoration: const InputDecoration(labelText: 'SKU (Référence)'),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Veuillez entrer un SKU';
                  }
                  return null;
                },
                onSaved: (value) {
                  _sku = value!.trim();
                },
              ),
              const SizedBox(height: AppTheme.spacingM),
              DropdownButtonFormField<String>(
                initialValue: _category,
                decoration: const InputDecoration(labelText: 'Catégorie'),
                items: _categories.map((category) {
                  return DropdownMenuItem(
                    value: category,
                    child: Text(category),
                  );
                }).toList(),
                onChanged: (value) {
                  setState(() {
                    _category = value!;
                  });
                },
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Veuillez sélectionner une catégorie';
                  }
                  return null;
                },
              ),
              const SizedBox(height: AppTheme.spacingM),
              TextFormField(
                decoration: const InputDecoration(labelText: 'Prix (CFA)'),
                keyboardType: TextInputType.number,
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Veuillez entrer un prix';
                  }
                  if (int.tryParse(value) == null || int.parse(value) <= 0) {
                    return 'Veuillez entrer un nombre valide (> 0)';
                  }
                  return null;
                },
                onSaved: (value) {
                  _price = value!;
                },
              ),
              if (canViewMargins) ...[
                const SizedBox(height: AppTheme.spacingM),
                TextFormField(
                  decoration: const InputDecoration(labelText: 'Prix d\'achat (CFA)'),
                  keyboardType: TextInputType.number,
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Veuillez entrer un prix d\'achat';
                    }
                    final parsed = double.tryParse(value);
                    if (parsed == null || parsed < 0) {
                      return 'Veuillez entrer un nombre valide (>= 0)';
                    }
                    return null;
                  },
                  onSaved: (value) {
                    _costPrice = value!;
                  },
                ),
              ],
              const SizedBox(height: AppTheme.spacingM),
              TextFormField(
                decoration: const InputDecoration(
                  labelText: 'Quantité initiale',
                ),
                keyboardType: TextInputType.number,
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Veuillez entrer une quantité';
                  }
                  if (int.tryParse(value) == null || int.parse(value) < 0) {
                    return 'Veuillez entrer un nombre valide (>= 0)';
                  }
                  return null;
                },
                onSaved: (value) {
                  _quantity = value!;
                },
              ),
              const SizedBox(height: AppTheme.spacingM),
              GestureDetector(
                onTap: () async {
                  final pickedDate = await showDatePicker(
                    context: context,
                    initialDate: DateTime.now().add(const Duration(days: 365)),
                    firstDate: DateTime.now(),
                    lastDate: DateTime.now().add(const Duration(days: 365 * 5)),
                  );
                  if (pickedDate != null) {
                    setState(() {
                      _expirationDate = pickedDate;
                    });
                  }
                },
                child: AbsorbPointer(
                  child: TextFormField(
                    decoration: InputDecoration(
                      labelText: 'Date d\'expiration (optionnel)',
                      suffixIcon: const Icon(Icons.calendar_today),
                      hintText: _expirationDate != null
                          ? '${_expirationDate!.day}/${_expirationDate!.month}/${_expirationDate!.year}'
                          : 'Sélectionner une date',
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppTheme.spacingL),
              ElevatedButton(
                onPressed: _isLoading ? null : _submitForm,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _isLoading ? Colors.grey : AppTheme.goldenAccent,
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(
                    vertical: AppTheme.spacingM,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: AppTheme.mediumRadius,
                  ),
                ),
                child: _isLoading
                    ? const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation<Color>(Colors.black),
                            ),
                          ),
                          SizedBox(width: 8),
                          Text('Enregistrement...'),
                        ],
                      )
                    : const Text('Enregistrer le produit'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _submitForm() async {
    final storeId = context.read<SessionService>().currentUserStoreId;
    final canViewMargins = context.read<SessionService>().canViewMargins;

    if (storeId == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Erreur: Magasin non défini. Veuillez vous reconnecter.',
            ),
          ),
        );
      }
      return;
    }

    if (_formKey.currentState!.validate()) {
      _formKey.currentState!.save();

      setState(() => _isLoading = true);

      try {
        await _productService.addProduct(
          name: _name,
          sku: _sku,
          category: _category,
          price: double.parse(_price), // Conversion en double
          costPrice: canViewMargins ? double.parse(_costPrice) : 0.0,
          quantity: int.parse(_quantity), // Conversion en int
          storeId: storeId,
          expirationDate: _expirationDate,
        );
        if (mounted) {
          FeedbackUtils.showSuccessSnackBar(
            context,
            'Produit ajouté avec succès !',
          );
          Navigator.of(
            context,
          ).pop(); // Retour à l'écran précédent (Inventaire)
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Erreur lors de l\'ajout du produit: $e')),
          );
        }
      } finally {
        if (mounted) {
          setState(() => _isLoading = false);
        }
      }
    }
  }
}
