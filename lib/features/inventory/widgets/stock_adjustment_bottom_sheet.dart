import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../inventory/models/product.dart';
import '../../inventory/models/stock_movement.dart';
import '../../inventory/services/stock_movement_engine.dart';
import '../../../core/services/session_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback_utils.dart';

class StockAdjustmentBottomSheet extends StatefulWidget {
  final Product product;

  const StockAdjustmentBottomSheet({
    super.key,
    required this.product,
  });

  @override
  State<StockAdjustmentBottomSheet> createState() => _StockAdjustmentBottomSheetState();
}

class _StockAdjustmentBottomSheetState extends State<StockAdjustmentBottomSheet> {
  final _formKey = GlobalKey<FormState>();
  late final StockMovementEngine _stockMovementEngine;
  bool _isLoading = false;

  StockMovementType _selectedType = StockMovementType.entry;
  String _quantity = '';
  String? _comment;

  @override
  void initState() {
    super.initState();
    _stockMovementEngine = Provider.of<StockMovementEngine>(context, listen: false);
  }

  @override
  Widget build(BuildContext context) {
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
              'Ajuster le stock de ${widget.product.name}',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: AppTheme.spacingL),
            DropdownButtonFormField<StockMovementType>(
              initialValue: _selectedType,
              decoration: const InputDecoration(labelText: 'Type d\'ajustement'),
              items: StockMovementType.values.map((type) {
                return DropdownMenuItem(
                  value: type,
                  child: Text(type.toString().split('.').last.toUpperCase()),
                );
              }).toList(),
              onChanged: (value) {
                setState(() {
                  _selectedType = value!;
                });
              },
            ),
            const SizedBox(height: AppTheme.spacingM),
            TextFormField(
              decoration: const InputDecoration(labelText: 'Quantité'),
              keyboardType: TextInputType.number,
              validator: (value) {
                if (value == null || value.isEmpty) {
                  return 'Veuillez entrer une quantité';
                }
                final int? parsedQuantity = int.tryParse(value);
                if (parsedQuantity == null || parsedQuantity <= 0) {
                  return 'Veuillez entrer un nombre entier positif';
                }
                if (_selectedType == StockMovementType.exit && parsedQuantity > widget.product.quantity) {
                  return 'Stock insuffisant. Quantité actuelle: ${widget.product.quantity}';
                }
                return null;
              },
              onSaved: (value) {
                _quantity = value!;
              },
            ),
            const SizedBox(height: AppTheme.spacingM),
            TextFormField(
              decoration: const InputDecoration(labelText: 'Commentaire (optionnel)'),
              maxLines: 2,
              onSaved: (value) {
                _comment = value;
              },
            ),
            const SizedBox(height: AppTheme.spacingL),
            ElevatedButton(
              onPressed: _isLoading ? null : _submitAdjustment,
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
                        Text('Validation...'),
                      ],
                    )
                  : const Text('Valider l\'ajustement'),
            ),
            const SizedBox(height: AppTheme.spacingM),
          ],
        ),
      ),
    );
  }

  Future<void> _submitAdjustment() async {
    if (_formKey.currentState!.validate()) {
      _formKey.currentState!.save();

      setState(() => _isLoading = true);

      try {
        await _stockMovementEngine.applyStockMovement(
          productId: widget.product.id,
          storeId: widget.product.storeId,
          type: _selectedType,
          quantity: int.parse(_quantity),
          createdBy: context.read<SessionService>().currentUserName ?? 'Unknown',
          comment: _comment,
        );
        if (mounted) {
          FeedbackUtils.showSuccessSnackBar(context, 'Stock ajusté avec succès !');
          Navigator.of(context).pop();
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Erreur lors de l\'ajustement du stock: ${e.toString()}')),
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

