import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/app_utils.dart';
import '../../models/models.dart';
import '../../providers/providers.dart';
import '../../widgets/common.dart';

Color movementColor(String type) => switch (type) {
      'stock_in' || 'initial' => AppColors.success,
      'stock_out' => AppColors.danger,
      'sale' => AppColors.primary,
      _ => AppColors.warning,
    };

class MovementTile extends StatelessWidget {
  final StockMovement m;
  final bool showProduct;
  const MovementTile(this.m, {super.key, this.showProduct = true});

  @override
  Widget build(BuildContext context) {
    final color = movementColor(m.type);
    final q = m.quantityChanged;
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(
        radius: 18,
        backgroundColor: color.withValues(alpha: 0.12),
        child: Icon(q >= 0 ? Icons.arrow_downward : Icons.arrow_upward, size: 18, color: color),
      ),
      title: Row(children: [
        if (showProduct) Flexible(child: Text(m.productName, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600))),
        if (showProduct) const SizedBox(width: 8),
        StatusChip(StockMovement.label(m.type), color),
      ]),
      subtitle: Text(
        '${m.previousStock} → ${m.newStock}'
        '${m.reason != null ? ' • ${m.reason}' : ''}\n'
        '${Fmt.dateTime(m.createdAt)}${m.userName != null ? ' • ${m.userName}' : ''}',
      ),
      isThreeLine: true,
      trailing: Text(q > 0 ? '+$q' : '$q', style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 16)),
    );
  }
}

/// Opens the Stock In / Out / Adjust dialog. Returns true when stock changed.
Future<bool?> showStockDialog(BuildContext context, Product p, {String type = 'stock_in'}) {
  final inventory = context.read<InventoryProvider>();
  final products = context.read<ProductProvider>();
  return showDialog<bool>(
    context: context,
    builder: (_) => _StockDialog(product: p, initialType: type, inventory: inventory, products: products),
  );
}

class _StockDialog extends StatefulWidget {
  final Product product;
  final String initialType;
  final InventoryProvider inventory;
  final ProductProvider products;
  const _StockDialog({required this.product, required this.initialType, required this.inventory, required this.products});
  @override
  State<_StockDialog> createState() => _StockDialogState();
}

class _StockDialogState extends State<_StockDialog> {
  final _form = GlobalKey<FormState>();
  final _qty = TextEditingController();
  final _reason = TextEditingController();
  late String _type = widget.initialType;
  bool _busy = false;

  @override
  void dispose() {
    _qty.dispose();
    _reason.dispose();
    super.dispose();
  }

  int get _q => int.tryParse(_qty.text.trim()) ?? 0;

  int get _preview {
    final cur = widget.product.currentStock;
    return switch (_type) {
      'stock_in' => cur + _q,
      'stock_out' => cur - _q,
      _ => _q,
    };
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await widget.inventory.adjust(
        productId: widget.product.id,
        type: _type,
        quantity: _q,
        reason: _reason.text.trim(),
      );
      await widget.products.load(silent: true);
      if (!mounted) return;
      showSuccess(context, 'Stock updated');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        showError(context, friendlyError(e));
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    return AlertDialog(
      title: Text(p.name, maxLines: 2, overflow: TextOverflow.ellipsis),
      content: SizedBox(
        width: 400,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Current stock: ${p.currentStock}', style: const TextStyle(color: Colors.blueGrey)),
              const SizedBox(height: 12),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'stock_in', label: Text('Stock In'), icon: Icon(Icons.add)),
                  ButtonSegment(value: 'stock_out', label: Text('Stock Out'), icon: Icon(Icons.remove)),
                  ButtonSegment(value: 'adjustment', label: Text('Set'), icon: Icon(Icons.tune)),
                ],
                selected: {_type},
                onSelectionChanged: (s) => setState(() => _type = s.first),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _qty,
                autofocus: true,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: fieldDecoration(_type == 'adjustment' ? 'New stock count' : 'Quantity'),
                onChanged: (_) => setState(() {}),
                validator: (v) {
                  final n = int.tryParse((v ?? '').trim());
                  if (n == null) return 'Enter a whole number';
                  if (_type != 'adjustment' && n <= 0) return 'Quantity must be greater than zero';
                  if (_type == 'stock_out' && n > p.currentStock) return 'Only ${p.currentStock} in stock';
                  return null;
                },
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _reason,
                decoration: fieldDecoration(_type == 'adjustment' ? 'Reason *' : 'Reason (optional)', hint: 'e.g. Supplier delivery, damaged, recount'),
                validator: (v) => _type == 'adjustment' && (v ?? '').trim().isEmpty ? 'A reason is required for adjustments' : null,
              ),
              if (_qty.text.isNotEmpty && _preview >= 0) ...[
                const SizedBox(height: 12),
                Text('New stock will be $_preview', style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.primary)),
              ],
            ]),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Text('Save'),
        ),
      ],
    );
  }
}
