
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/app_utils.dart';
import '../../models/models.dart';
import '../../providers/providers.dart';
import '../../widgets/common.dart';

class ProductFormScreen extends StatefulWidget {
  final Product? product;
  const ProductFormScreen({super.key, this.product});
  @override
  State<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends State<ProductFormScreen> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.product?.name);
  late final _sku = TextEditingController(text: widget.product?.sku);
  late final _barcode = TextEditingController(text: widget.product?.barcode);
  late final _brand = TextEditingController(text: widget.product?.brand);
  late final _purchase = TextEditingController(text: widget.product == null ? '0' : widget.product!.purchasePrice.toString());
  late final _selling = TextEditingController(text: widget.product?.sellingPrice.toString());
  late final _stock = TextEditingController(text: widget.product?.currentStock.toString() ?? '0');
  late final _low = TextEditingController(text: widget.product?.lowStockLevel.toString() ?? '5');
  late final _desc = TextEditingController(text: widget.product?.description);
  String? _categoryId;
  bool _active = true;
  String? _imageUrl;
  Uint8List? _pickedBytes;
  String _pickedExt = 'jpg';
  bool _saving = false;

  bool get _edit => widget.product != null;

  @override
  void initState() {
    super.initState();
    final p = widget.product;
    if (p != null) {
      _categoryId = p.categoryId;
      _active = p.isActive;
      _imageUrl = p.imageUrl;
    }
  }

  @override
  void dispose() {
    for (final c in [_name, _sku, _barcode, _brand, _purchase, _selling, _stock, _low, _desc]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pick() async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1000, imageQuality: 80);
    if (x == null) return;
    final bytes = await x.readAsBytes();
    var ext = x.name.contains('.') ? x.name.split('.').last.toLowerCase() : 'jpg';
    if (!['jpg', 'jpeg', 'png', 'webp'].contains(ext)) ext = 'jpg';
    setState(() {
      _pickedBytes = bytes;
      _pickedExt = ext == 'jpeg' ? 'jpg' : ext;
    });
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    final prov = context.read<ProductProvider>();
    try {
      var url = _imageUrl;
      if (_pickedBytes != null) url = await prov.uploadImage(_pickedBytes!, _pickedExt);
      final data = <String, dynamic>{
        'name': _name.text.trim(),
        'sku': _sku.text.trim(),
        'barcode': _barcode.text.trim().isEmpty ? null : _barcode.text.trim(),
        'category_id': _categoryId,
        'brand': _brand.text.trim().isEmpty ? null : _brand.text.trim(),
        'purchase_price': double.parse(_purchase.text.trim()),
        'selling_price': double.parse(_selling.text.trim()),
        'low_stock_level': int.parse(_low.text.trim()),
        'description': _desc.text.trim().isEmpty ? null : _desc.text.trim(),
        'image_url': url,
        'status': _active ? 'active' : 'inactive',
        if (!_edit) 'current_stock': int.parse(_stock.text.trim()),
      };
      await prov.save(id: widget.product?.id, data: data);
      if (!mounted) return;
      showSuccess(context, _edit ? 'Product updated' : 'Product created');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        showError(context, friendlyError(e));
        setState(() => _saving = false);
      }
    }
  }

  String? _req(String? v, String what) => (v == null || v.trim().isEmpty) ? '$what is required' : null;

  String? _num(String? v, String what, {bool positive = false}) {
    if (v == null || v.trim().isEmpty) return '$what is required';
    final d = double.tryParse(v.trim());
    if (d == null) return 'Enter a valid number';
    if (positive && d <= 0) return '$what must be greater than zero';
    if (d < 0) return '$what cannot be negative';
    return null;
  }

  String? _int(String? v, String what) {
    if (v == null || v.trim().isEmpty) return '$what is required';
    final d = int.tryParse(v.trim());
    if (d == null) return 'Enter a whole number';
    if (d < 0) return '$what cannot be negative';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final cats = context.watch<ProductProvider>().categories;
    final wide = MediaQuery.sizeOf(context).width >= 700;
    final money = [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))];
    final digits = [FilteringTextInputFormatter.digitsOnly];

    Widget row(List<Widget> kids) => wide
        ? Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (var i = 0; i < kids.length; i++) ...[if (i > 0) const SizedBox(width: 14), Expanded(child: kids[i])]
            ]),
          )
        : Column(children: [for (final k in kids) Padding(padding: const EdgeInsets.only(bottom: 14), child: k)]);

    final image = Column(children: [
      _pickedBytes != null
          ? ClipRRect(borderRadius: BorderRadius.circular(14), child: Image.memory(_pickedBytes!, width: 140, height: 140, fit: BoxFit.cover))
          : ProductImage(url: _imageUrl, size: 140, radius: 14),
      const SizedBox(height: 8),
      OutlinedButton.icon(
          onPressed: _saving ? null : _pick,
          icon: const Icon(Icons.image_outlined),
          label: Text(_pickedBytes != null || _imageUrl != null ? 'Change image' : 'Upload image')),
      if (_pickedBytes != null || _imageUrl != null)
        TextButton(
            onPressed: () => setState(() {
                  _pickedBytes = null;
                  _imageUrl = null;
                }),
            child: const Text('Remove')),
    ]);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: Text(_edit ? 'Edit Product' : 'Add Product'), backgroundColor: Colors.white),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: Form(
            key: _form,
            child: ListView(padding: const EdgeInsets.all(18), children: [
              AppCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Center(child: image),
                  const SizedBox(height: 20),
                  TextFormField(
                      controller: _name,
                      decoration: fieldDecoration('Product name *'),
                      validator: (v) => _req(v, 'Product name'),
                      textCapitalization: TextCapitalization.words),
                  const SizedBox(height: 14),
                  row([
                    TextFormField(controller: _sku, decoration: fieldDecoration('SKU *'), validator: (v) => _req(v, 'SKU')),
                    TextFormField(controller: _barcode, decoration: fieldDecoration('Barcode (optional)', icon: Icons.qr_code)),
                  ]),
                  row([
                    DropdownButtonFormField<String?>(
                      initialValue: cats.any((c) => c.id == _categoryId) ? _categoryId : null,
                      isExpanded: true,
                      decoration: fieldDecoration('Category'),
                      items: [
                        const DropdownMenuItem(value: null, child: Text('No category')),
                        for (final c in cats) DropdownMenuItem(value: c.id, child: Text(c.name)),
                      ],
                      onChanged: (v) => setState(() => _categoryId = v),
                    ),
                    TextFormField(controller: _brand, decoration: fieldDecoration('Brand (optional)')),
                  ]),
                  row([
                    TextFormField(
                        controller: _purchase,
                        decoration: fieldDecoration('Purchase price *', prefix: '${Fmt.symbol} '),
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        inputFormatters: money,
                        validator: (v) => _num(v, 'Purchase price')),
                    TextFormField(
                        controller: _selling,
                        decoration: fieldDecoration('Selling price *', prefix: '${Fmt.symbol} '),
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        inputFormatters: money,
                        validator: (v) => _num(v, 'Selling price', positive: true)),
                  ]),
                  row([
                    TextFormField(
                      controller: _stock,
                      enabled: !_edit,
                      decoration: fieldDecoration(_edit ? 'Current stock' : 'Opening stock *').copyWith(
                          helperText: _edit ? 'Change stock from Inventory (Stock In/Out/Adjust)' : null, helperMaxLines: 2),
                      keyboardType: TextInputType.number,
                      inputFormatters: digits,
                      validator: (v) => _edit ? null : _int(v, 'Stock'),
                    ),
                    TextFormField(
                        controller: _low,
                        decoration: fieldDecoration('Low stock alert level *'),
                        keyboardType: TextInputType.number,
                        inputFormatters: digits,
                        validator: (v) => _int(v, 'Alert level')),
                  ]),
                  TextFormField(controller: _desc, decoration: fieldDecoration('Description (optional)'), maxLines: 3),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Active'),
                    subtitle: const Text('Inactive products cannot be sold in POS'),
                    value: _active,
                    onChanged: (v) => setState(() => _active = v),
                  ),
                ]),
              ),
              const SizedBox(height: 16),
              Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                TextButton(onPressed: _saving ? null : () => Navigator.pop(context), child: const Text('Cancel')),
                const SizedBox(width: 10),
                FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: _saving
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.save),
                  label: Text(_edit ? 'Save Changes' : 'Create Product'),
                ),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}
