import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_utils.dart';
import '../../models/models.dart';
import '../../providers/providers.dart';
import '../../widgets/common.dart';
import 'categories_dialog.dart';
import 'product_detail_screen.dart';
import 'product_form_screen.dart';

class ProductsPage extends StatefulWidget {
  const ProductsPage({super.key});
  @override
  State<ProductsPage> createState() => _ProductsPageState();
}

class _ProductsPageState extends State<ProductsPage> {
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    final p = context.read<ProductProvider>();
    _search.text = p.query;
    p.load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _delete(Product p) async {
    final ok = await confirmDialog(context,
        title: 'Delete product?',
        message: '"${p.name}" will be removed from the catalog. Past sales and stock history are kept.',
        confirmLabel: 'Delete',
        danger: true);
    if (!ok || !mounted) return;
    try {
      await context.read<ProductProvider>().delete(p.id);
      if (mounted) showSuccess(context, 'Product deleted');
    } catch (e) {
      if (mounted) showError(context, friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final prov = context.watch<ProductProvider>();
    final admin = context.watch<SessionProvider>().isAdmin;
    final list = prov.filtered;
    final desktop = Responsive.isDesktop(context);

    return Padding(
      padding: const EdgeInsets.all(18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        PageTitle(
          title: 'Products',
          subtitle: '${prov.all.length} products',
          actions: [
            if (admin)
              OutlinedButton.icon(
                onPressed: () => showDialog(context: context, builder: (_) => CategoriesDialog(provider: prov)),
                icon: const Icon(Icons.category_outlined),
                label: const Text('Categories'),
              ),
            if (admin)
              FilledButton.icon(
                onPressed: () => pushPage(context, const ProductFormScreen()),
                icon: const Icon(Icons.add),
                label: const Text('Add Product'),
              ),
          ],
        ),
        const SizedBox(height: 14),
        _Filters(search: _search),
        const SizedBox(height: 12),
        Expanded(
          child: prov.loading && prov.all.isEmpty
              ? const Center(child: CircularProgressIndicator())
              : prov.error != null && prov.all.isEmpty
                  ? ErrorState(message: prov.error!, onRetry: prov.load)
                  : list.isEmpty
                      ? EmptyState(
                          icon: Icons.inventory_2_outlined,
                          title: prov.all.isEmpty ? 'No products yet' : 'No matching products',
                          message: prov.all.isEmpty
                              ? (admin ? 'Add your first product to get started.' : 'An admin needs to add products.')
                              : 'Try changing your search or filters.',
                          action: prov.all.isEmpty && admin
                              ? FilledButton.icon(
                                  onPressed: () => pushPage(context, const ProductFormScreen()),
                                  icon: const Icon(Icons.add),
                                  label: const Text('Add Product'))
                              : null,
                        )
                      : RefreshIndicator(
                          onRefresh: prov.load,
                          child: desktop ? _Table(list, admin, _delete) : _Grid(list, admin, _delete),
                        ),
        ),
      ]),
    );
  }
}

class _Filters extends StatelessWidget {
  final TextEditingController search;
  const _Filters({required this.search});

  @override
  Widget build(BuildContext context) {
    final p = context.watch<ProductProvider>();
    Widget dd<T>(String label, T? value, List<DropdownMenuItem<T?>> items, ValueChanged<T?> onChanged, {double w = 170}) =>
        SizedBox(
          width: w,
          child: DropdownButtonFormField<T?>(
            initialValue: value,
            isExpanded: true,
            decoration: fieldDecoration(label),
            items: items,
            onChanged: onChanged,
          ),
        );
    return Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
      SizedBox(
        width: 280,
        child: TextField(
          controller: search,
          decoration: fieldDecoration('Search name, SKU, barcode, brand', icon: Icons.search).copyWith(
            suffixIcon: p.query.isEmpty
                ? null
                : IconButton(icon: const Icon(Icons.clear), onPressed: () {
                    search.clear();
                    p.setFilters(query: '');
                  }),
          ),
          onChanged: (v) => p.setFilters(query: v),
        ),
      ),
      dd<String>('Category', p.categoryId, [
        const DropdownMenuItem(value: null, child: Text('All categories')),
        for (final c in p.categories) DropdownMenuItem(value: c.id, child: Text(c.name, overflow: TextOverflow.ellipsis)),
      ], (v) => p.setFilters(categoryId: v)),
      dd<String>('Status', p.status, const [
        DropdownMenuItem(value: null, child: Text('All')),
        DropdownMenuItem(value: 'active', child: Text('Active')),
        DropdownMenuItem(value: 'inactive', child: Text('Inactive')),
      ], (v) => p.setFilters(status: v), w: 130),
      dd<StockFilter>('Stock', p.stockFilter, const [
        DropdownMenuItem(value: StockFilter.all, child: Text('All')),
        DropdownMenuItem(value: StockFilter.inStock, child: Text('In stock')),
        DropdownMenuItem(value: StockFilter.low, child: Text('Low stock')),
        DropdownMenuItem(value: StockFilter.out, child: Text('Out of stock')),
      ], (v) => p.setFilters(stock: v ?? StockFilter.all), w: 140),
      dd<String>('Sort by', p.sortBy, const [
        DropdownMenuItem(value: 'name', child: Text('Name')),
        DropdownMenuItem(value: 'price', child: Text('Price')),
        DropdownMenuItem(value: 'stock', child: Text('Stock')),
        DropdownMenuItem(value: 'created', child: Text('Newest')),
      ], (v) => p.setFilters(sortBy: v ?? 'name'), w: 130),
      IconButton.outlined(
        tooltip: p.ascending ? 'Ascending' : 'Descending',
        onPressed: () => p.setFilters(ascending: !p.ascending),
        icon: Icon(p.ascending ? Icons.arrow_upward : Icons.arrow_downward),
      ),
    ]);
  }
}

class _Table extends StatelessWidget {
  final List<Product> list;
  final bool admin;
  final Future<void> Function(Product) onDelete;
  const _Table(this.list, this.admin, this.onDelete);

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      child: AppCard(
        padding: EdgeInsets.zero,
        child: SizedBox(
          width: double.infinity,
          child: DataTable(
            showCheckboxColumn: false,
            dataRowMinHeight: 56,
            dataRowMaxHeight: 60,
            headingRowColor: WidgetStateProperty.all(const Color(0xFFF1F5F9)),
            columns: const [
              DataColumn(label: Text('Product')),
              DataColumn(label: Text('SKU')),
              DataColumn(label: Text('Category')),
              DataColumn(label: Text('Cost'), numeric: true),
              DataColumn(label: Text('Price'), numeric: true),
              DataColumn(label: Text('Stock')),
              DataColumn(label: Text('Status')),
              DataColumn(label: Text('')),
            ],
            rows: [
              for (final p in list)
                DataRow(
                  onSelectChanged: (_) => pushPage(context, ProductDetailScreen(productId: p.id)),
                  cells: [
                    DataCell(Row(children: [
                      ProductImage(url: p.imageUrl, size: 38, radius: 8),
                      const SizedBox(width: 10),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 220),
                        child: Text(p.name, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                      ),
                    ])),
                    DataCell(Text(p.sku)),
                    DataCell(Text(p.categoryName ?? '—')),
                    DataCell(Text(Fmt.money(p.purchasePrice))),
                    DataCell(Text(Fmt.money(p.sellingPrice), style: const TextStyle(fontWeight: FontWeight.w600))),
                    DataCell(StockBadge(stock: p.currentStock, low: p.lowStockLevel)),
                    DataCell(StatusChip(p.isActive ? 'Active' : 'Inactive', p.isActive ? AppColors.success : Colors.grey)),
                    DataCell(Row(mainAxisSize: MainAxisSize.min, children: [
                      if (admin)
                        IconButton(
                          tooltip: 'Edit',
                          icon: const Icon(Icons.edit_outlined, size: 20),
                          onPressed: () => pushPage(context, ProductFormScreen(product: p)),
                        ),
                      if (admin)
                        IconButton(
                          tooltip: 'Delete',
                          icon: const Icon(Icons.delete_outline, size: 20, color: AppColors.danger),
                          onPressed: () => onDelete(p),
                        ),
                    ])),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Grid extends StatelessWidget {
  final List<Product> list;
  final bool admin;
  final Future<void> Function(Product) onDelete;
  const _Grid(this.list, this.admin, this.onDelete);

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 440,
        mainAxisExtent: 122,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
      ),
      itemCount: list.length,
      itemBuilder: (context, i) {
        final p = list[i];
        return AppCard(
          padding: const EdgeInsets.all(12),
          onTap: () => pushPage(context, ProductDetailScreen(productId: p.id)),
          child: Row(children: [
            ProductImage(url: p.imageUrl, size: 76),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.bold)),
                Text('SKU ${p.sku}${p.categoryName != null ? ' • ${p.categoryName}' : ''}',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.grey, fontSize: 12)),
                const SizedBox(height: 6),
                Text(Fmt.money(p.sellingPrice), style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.bold, fontSize: 16)),
                const SizedBox(height: 4),
                Wrap(spacing: 6, children: [
                  StockBadge(stock: p.currentStock, low: p.lowStockLevel),
                  if (!p.isActive) const StatusChip('Inactive', Colors.grey),
                ]),
              ]),
            ),
            if (admin)
              PopupMenuButton<String>(
                onSelected: (v) => v == 'edit' ? pushPage(context, ProductFormScreen(product: p)) : onDelete(p),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('Edit')),
                  PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
          ]),
        );
      },
    );
  }
}
