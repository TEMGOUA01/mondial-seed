import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../inventory/models/product.dart';
import '../../inventory/services/product_service.dart';
import '../../../core/services/session_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback_utils.dart';

class EditProductBottomSheet extends StatefulWidget {
  final Product product;

  const EditProductBottomSheet({
    super.key,
    required this.product,
  });

  @override
  State<EditProductBottomSheet> createState() => _EditProductBottomSheetState();
}

class _EditProductBottomSheetState extends State<EditProductBottomSheet> {
  final _formKey = GlobalKey<FormState>();
  late final ProductService _productService;
  bool _isLoading = false;

  late String _name;
  late String _sku;
  late String _category;
  late String _price;
  late String _costPrice;

  final List<String> _categories = ['Légumes', 'Semences', 'Engrais', 'Matériel'];

  @override
  void initState() {
    super.initState();
    _productService = Provider.of<ProductService>(context, listen: false);
    _name = widget.product.name;
    _sku = widget.product.sku;
    _category = widget.product.category;
    _price = widget.product.price.toStringAsFixed(0);
    _costPrice = widget.product.costPrice.toStringAsFixed(0);
  }

  @override
  Widget build(BuildContext context) {
    final sessionService = context.read<SessionService>();
    final bool canEdit = sessionService.canCreateProduct;
    final bool canViewMargins = sessionService.canViewMargins;

    if (!canEdit) {
      return Padding(
        padding: const EdgeInsets.all(AppTheme.spacingL),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.lock, color: Colors.red, size: 48),
            const SizedBox(height: AppTheme.spacingM),
            Text(
              'Vous n\'avez pas les permissions nécessaires pour modifier un produit.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: AppTheme.spacingL),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.goldenAccent,
                foregroundColor: Colors.black,
              ),
              child: const Text('Fermer'),
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
        left: AppTheme.spacingL,
        right: AppTheme.spacingL,
        top: AppTheme.spacingL,
      ),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Modifier ${widget.product.name}',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: AppTheme.spacingL),
            TextFormField(
              initialValue: _name,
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
              initialValue: _sku,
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
                return DropdownMenuItem(value: category, child: Text(category));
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
              initialValue: _price,
              decoration: const InputDecoration(labelText: 'Prix (CFA)'),
              keyboardType: TextInputType.number,
              validator: (value) {
                if (value == null || value.isEmpty) {
                  return 'Veuillez entrer un prix';
                }
                if (double.tryParse(value) == null || double.parse(value) <= 0) {
                  return 'Veuillez entrer un nombre valide (> 0)';
                }
                return null;
              },
              onSaved: (value) {
                _price = value!;
              },
            ),
            const SizedBox(height: AppTheme.spacingM),
            if (canViewMargins)
              TextFormField(
                initialValue: _costPrice,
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
              )
            else
              const Text(
                'Prix d\'achat: ***',
                style: TextStyle(color: Colors.grey),
              ),
            const SizedBox(height: AppTheme.spacingL),
            ElevatedButton(
              onPressed: _isLoading ? null : _submitEdit,
              style: ElevatedButton.styleFrom(
                backgroundColor: _isLoading ? Colors.grey : AppTheme.goldenAccent,
                foregroundColor: Colors.black,
                padding: const EdgeInsets.symmetric(vertical: AppTheme.spacingM),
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
                  : const Text('Enregistrer les modifications'),
            ),
            const SizedBox(height: AppTheme.spacingM),
          ],
        ),
      ),
    );
  }

  Future<void> _submitEdit() async {
    if (_formKey.currentState!.validate()) {
      _formKey.currentState!.save();

      setState(() => _isLoading = true);

      try {
        final sessionService = context.read<SessionService>();
        final canViewMargins = sessionService.canViewMargins;

        await _productService.updateProduct(
          productId: widget.product.id,
          name: _name,
          sku: _sku,
          category: _category,
          price: double.parse(_price),
          costPrice:
              canViewMargins ? double.parse(_costPrice) : widget.product.costPrice,
        );
        if (mounted) {
          FeedbackUtils.showSuccessSnackBar(context, 'Produit modifié avec succès !');
          Navigator.of(context).pop();
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Erreur lors de la modification du produit: ${e.toString()}')),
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

