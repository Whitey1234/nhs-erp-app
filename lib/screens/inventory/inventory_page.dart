import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_utils.dart';
import '../../models/models.dart';
import '../../providers/providers.dart';
import '../../widgets/common.dart';
import '../products/product_detail_screen.dart';
import 'inventory_widgets.dart';

class InventoryPage extends StatefulWidget {
  const InventoryPage({super.key});
  @override
  State<InventoryPage> createState() => _InventoryPageState();
}

class _InventoryPageState extends State<InventoryPage> {
  @override
  void initState() {
    super.initState();
    context.read<ProductProvider>().load();
    context.read<InventoryProvider>().load();
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const PageTitle(title: 'Inventory', subtitle: 'Stock levels and movement history'),
          const SizedBox(height: 10),
          const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [Tab(text: 'Stock Overview'), Tab(text: 'Movement History')],
          ),
          const SizedBox(height: 10),
          const Expanded(child: TabBarView(children: [_Overview(), _History()])),
        ]),
      ),
    );
  }
}

class _Overview extends StatefulWidget {
  const _Overview();
  @override
  State<_Overview> createState() => _OverviewState();
}

class _OverviewState extends State<_Overview> {
  String _q = '';
  StockFilter _filter = StockFilter.all;

  @override
  Widget build(BuildContext context) {
    final prov = context.watch<ProductProvider>();
    final admin = context.watch<SessionProvider>().isAdmin;
    final q = _q.toLowerCase();
    final list = prov.all.where((p) {
      if (q.isNotEmpty && !(p.name.toLowerCase().contains(q) || p.sku.toLowerCase().contains(q))) return false;
      return switch (_filter) {
        StockFilter.all => true,
        StockFilter.inStock => p.currentStock > 0,
        StockFilter.low => p.isLow,
        StockFilter.out => p.isOut,
      };
    }).toList()
      ..sort((a, b) => a.currentStock.compareTo(b.currentStock));

    final lowCount = prov.all.where((p) => p.isLow).length;
    final outCount = prov.all.where((p) => p.isOut).length;
    final totalUnits = prov.all.fold<int>(0, (a, b) => a + b.currentStock);

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
        SizedBox(
          width: 260,
          child: TextField(
            decoration: fieldDecoration('Search product or SKU', icon: Icons.search),
            onChanged: (v) => setState(() => _q = v),
          ),
        ),
        for (final f in [
          (StockFilter.all, 'All (${prov.all.length})'),
          (StockFilter.low, 'Low ($lowCount)'),
          (StockFilter.out, 'Out ($outCount)'),
        ])
          ChoiceChip(label: Text(f.$2), selected: _filter == f.$1, onSelected: (_) => setState(() => _filter = f.$1)),
        Text('$totalUnits units on hand', style: const TextStyle(color: Colors.blueGrey)),
      ]),
      const SizedBox(height: 10),
      Expanded(
        child: prov.loading && prov.all.isEmpty
            ? const Center(child: CircularProgressIndicator())
            : prov.error != null && prov.all.isEmpty
                ? ErrorState(message: prov.error!, onRetry: prov.load)
                : list.isEmpty
                    ? const EmptyState(icon: Icons.warehouse_outlined, title: 'No products to show')
                    : RefreshIndicator(
                        onRefresh: prov.load,
                        child: ListView.separated(
                          physics: const AlwaysScrollableScrollPhysics(),
                          itemCount: list.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (context, i) => _StockRow(list[i], admin),
                        ),
                      ),
      ),
    ]);
  }
}

class _StockRow extends StatelessWidget {
  final Product p;
  final bool admin;
  const _StockRow(this.p, this.admin);

  @override
  Widget build(BuildContext context) {
    final narrow = Responsive.isMobile(context);
    final actions = admin
        ? Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton.filledTonal(
                tooltip: 'Stock In', icon: const Icon(Icons.add), onPressed: () => showStockDialog(context, p, type: 'stock_in')),
            const SizedBox(width: 4),
            IconButton.filledTonal(
                tooltip: 'Stock Out', icon: const Icon(Icons.remove), onPressed: () => showStockDialog(context, p, type: 'stock_out')),
            const SizedBox(width: 4),
            IconButton.outlined(
                tooltip: 'Adjust', icon: const Icon(Icons.tune), onPressed: () => showStockDialog(context, p, type: 'adjustment')),
          ])
        : null;
    return AppCard(
      padding: const EdgeInsets.all(12),
      onTap: () => pushPage(context, ProductDetailScreen(productId: p.id)),
      child: Row(children: [
        ProductImage(url: p.imageUrl, size: 48, radius: 10),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
            Text('SKU ${p.sku} • alert at ${p.lowStockLevel}', style: const TextStyle(color: Colors.grey, fontSize: 12)),
            if (narrow) Padding(padding: const EdgeInsets.only(top: 4), child: StockBadge(stock: p.currentStock, low: p.lowStockLevel)),
          ]),
        ),
        if (!narrow) ...[
          StockBadge(stock: p.currentStock, low: p.lowStockLevel),
          const SizedBox(width: 12),
        ],
        if (actions != null) actions,
      ]),
    );
  }
}

class _History extends StatelessWidget {
  const _History();

  @override
  Widget build(BuildContext context) {
    final inv = context.watch<InventoryProvider>();
    final products = context.watch<ProductProvider>().all;

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 10, runSpacing: 10, children: [
        SizedBox(
          width: 260,
          child: DropdownButtonFormField<String?>(
            initialValue: products.any((p) => p.id == inv.productId) ? inv.productId : null,
            isExpanded: true,
            decoration: fieldDecoration('Product'),
            items: [
              const DropdownMenuItem(value: null, child: Text('All products')),
              for (final p in products) DropdownMenuItem(value: p.id, child: Text(p.name, overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (v) => inv.load(productId: v, type: inv.type),
          ),
        ),
        SizedBox(
          width: 180,
          child: DropdownButtonFormField<String?>(
            initialValue: inv.type,
            isExpanded: true,
            decoration: fieldDecoration('Type'),
            items: const [
              DropdownMenuItem(value: null, child: Text('All types')),
              DropdownMenuItem(value: 'stock_in', child: Text('Stock In')),
              DropdownMenuItem(value: 'stock_out', child: Text('Stock Out')),
              DropdownMenuItem(value: 'adjustment', child: Text('Adjustment')),
              DropdownMenuItem(value: 'sale', child: Text('Sale')),
              DropdownMenuItem(value: 'initial', child: Text('Opening Stock')),
            ],
            onChanged: (v) => inv.load(productId: inv.productId, type: v),
          ),
        ),
        IconButton.outlined(tooltip: 'Refresh', onPressed: () => inv.load(keepFilters: true), icon: const Icon(Icons.refresh)),
      ]),
      const SizedBox(height: 10),
      Expanded(
        child: inv.loading && inv.movements.isEmpty
            ? const Center(child: CircularProgressIndicator())
            : inv.error != null
                ? ErrorState(message: inv.error!, onRetry: () => inv.load(keepFilters: true))
                : inv.movements.isEmpty
                    ? const EmptyState(icon: Icons.history, title: 'No stock movements', message: 'Every stock change will be listed here.')
                    : AppCard(
                        child: ListView.separated(
                          itemCount: inv.movements.length + (inv.hasMore ? 1 : 0),
                          separatorBuilder: (_, _) => const Divider(height: 1),
                          itemBuilder: (context, i) {
                            if (i == inv.movements.length) {
                              return Padding(
                                padding: const EdgeInsets.all(8),
                                child: Center(child: TextButton(onPressed: inv.loadMore, child: const Text('Load more'))),
                              );
                            }
                            return MovementTile(inv.movements[i]);
                          },
                        ),
                      ),
      ),
    ]);
  }
}
