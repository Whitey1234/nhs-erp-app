import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_utils.dart';
import '../../models/models.dart';
import '../../providers/providers.dart';
import '../../repositories/repositories.dart';
import '../../widgets/common.dart';
import '../inventory/inventory_widgets.dart';
import 'product_form_screen.dart';

class ProductDetailScreen extends StatefulWidget {
  final String productId;
  const ProductDetailScreen({super.key, required this.productId});
  @override
  State<ProductDetailScreen> createState() => _ProductDetailScreenState();
}

class _ProductDetailScreenState extends State<ProductDetailScreen> {
  late Future<List<StockMovement>> _history;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() => _history = InventoryRepository().fetchMovements(productId: widget.productId, limit: 30);

  @override
  Widget build(BuildContext context) {
    final prov = context.watch<ProductProvider>();
    final admin = context.watch<SessionProvider>().isAdmin;
    final p = prov.byId(widget.productId);
    if (p == null) {
      return Scaffold(
          appBar: AppBar(title: const Text('Product')),
          body: const EmptyState(icon: Icons.search_off, title: 'Product not found'));
    }

    Widget info(String k, String v) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 130, child: Text(k, style: const TextStyle(color: Colors.grey))),
            Expanded(child: Text(v.isEmpty ? '—' : v, style: const TextStyle(fontWeight: FontWeight.w600))),
          ]),
        );

    final details = AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          ProductImage(url: p.imageUrl, size: 96),
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: AppColors.navy)),
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 4, children: [
                StatusChip(p.isActive ? 'Active' : 'Inactive', p.isActive ? AppColors.success : Colors.grey),
                StockBadge(stock: p.currentStock, low: p.lowStockLevel),
              ]),
            ]),
          ),
        ]),
        const Divider(height: 28),
        info('Product ID', p.id),
        info('SKU', p.sku),
        info('Barcode', p.barcode ?? ''),
        info('Category', p.categoryName ?? ''),
        info('Brand', p.brand ?? ''),
        info('Purchase price', Fmt.money(p.purchasePrice)),
        info('Selling price', Fmt.money(p.sellingPrice)),
        info('Current stock', '${p.currentStock}'),
        info('Low stock level', '${p.lowStockLevel}'),
        info('Description', p.description ?? ''),
        info('Created', Fmt.dateTime(p.createdAt)),
        info('Updated', Fmt.dateTime(p.updatedAt)),
      ]),
    );

    final history = AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Expanded(
              child: Text('Stock History', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.navy))),
          if (admin)
            FilledButton.tonalIcon(
              onPressed: () async {
                final changed = await showStockDialog(context, p);
                if (changed == true) setState(_reload);
              },
              icon: const Icon(Icons.swap_vert),
              label: const Text('Adjust stock'),
            ),
        ]),
        const SizedBox(height: 8),
        FutureBuilder<List<StockMovement>>(
          future: _history,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()));
            }
            if (snap.hasError) return Text(friendlyError(snap.error!), style: const TextStyle(color: AppColors.danger));
            final list = snap.data!;
            if (list.isEmpty) {
              return const Padding(
                  padding: EdgeInsets.all(20), child: Text('No stock movements yet', style: TextStyle(color: Colors.grey)));
            }
            return Column(children: [for (final m in list) MovementTile(m, showProduct: false)]);
          },
        ),
      ]),
    );

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Product Details'),
        backgroundColor: Colors.white,
        actions: [
          if (admin)
            IconButton(
                tooltip: 'Edit',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => pushPage(context, ProductFormScreen(product: p))),
          if (admin)
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline, color: AppColors.danger),
              onPressed: () async {
                final nav = Navigator.of(context);
                final ok = await confirmDialog(context,
                    title: 'Delete product?',
                    message: '"${p.name}" will be removed from the catalog. History is kept.',
                    confirmLabel: 'Delete',
                    danger: true);
                if (!ok) return;
                try {
                  await prov.delete(p.id);
                  nav.pop();
                } catch (e) {
                  if (context.mounted) showError(context, friendlyError(e));
                }
              },
            ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          child: LayoutBuilder(builder: (context, c) {
            if (c.maxWidth >= 850) {
              return SingleChildScrollView(
                padding: const EdgeInsets.all(18),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: details),
                  const SizedBox(width: 14),
                  Expanded(child: history),
                ]),
              );
            }
            return ListView(padding: const EdgeInsets.all(18), children: [details, const SizedBox(height: 14), history]);
          }),
        ),
      ),
    );
  }
}
