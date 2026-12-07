import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_utils.dart';
import '../../models/models.dart';
import '../../providers/providers.dart';
import '../../widgets/common.dart';
import 'cart_panel.dart';

class PosPage extends StatefulWidget {
  const PosPage({super.key});
  @override
  State<PosPage> createState() => _PosPageState();
}

class _PosPageState extends State<PosPage> {
  final _search = TextEditingController();
  final _focus = FocusNode();
  String? _categoryId;

  @override
  void initState() {
    super.initState();
    final cart = context.read<CartProvider>();
    cart.taxRate = context.read<SessionProvider>().taxRate;
    context.read<ProductProvider>().load().then((_) {
      if (mounted) cart.syncWith(context.read<ProductProvider>().all);
    });
  }

  @override
  void dispose() {
    _search.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// Enter pressed (barcode scanners type the code then Enter): exact barcode/SKU match is added.
  void _submit(String v) {
    final prov = context.read<ProductProvider>();
    final p = prov.byCode(v);
    if (p != null) {
      final err = context.read<CartProvider>().add(p);
      err == null ? showSuccess(context, '${p.name} added') : showError(context, err);
      _search.clear();
      setState(() {});
    } else if (v.trim().isNotEmpty && _filtered(prov).isEmpty) {
      showError(context, 'No product found for "$v"');
    }
    _focus.requestFocus();
  }

  List<Product> _filtered(ProductProvider prov) {
    final q = _search.text.trim().toLowerCase();
    return prov.all.where((p) {
      if (!p.isActive) return false;
      if (_categoryId != null && p.categoryId != _categoryId) return false;
      if (q.isEmpty) return true;
      return p.name.toLowerCase().contains(q) ||
          p.sku.toLowerCase().contains(q) ||
          (p.barcode ?? '').toLowerCase().contains(q);
    }).toList();
  }

  void _openCartSheet() {
    final cart = context.read<CartProvider>();
    final session = context.read<SessionProvider>();
    final products = context.read<ProductProvider>();
    final sales = context.read<SalesProvider>();
    final inv = context.read<InventoryProvider>();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.background,
      builder: (_) => MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: cart),
          ChangeNotifierProvider.value(value: session),
          ChangeNotifierProvider.value(value: products),
          ChangeNotifierProvider.value(value: sales),
          ChangeNotifierProvider.value(value: inv),
        ],
        child: const FractionallySizedBox(heightFactor: 0.95, child: CartPanel(inSheet: true)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final prov = context.watch<ProductProvider>();
    final cart = context.watch<CartProvider>();
    final list = _filtered(prov);
    final wide = MediaQuery.sizeOf(context).width >= 850;

    final catalog = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      TextField(
        controller: _search,
        focusNode: _focus,
        autofocus: wide,
        decoration: fieldDecoration('Search by name, SKU or scan barcode', icon: Icons.qr_code_scanner).copyWith(
          suffixIcon: _search.text.isEmpty
              ? null
              : IconButton(
                  icon: const Icon(Icons.clear),
                  onPressed: () {
                    _search.clear();
                    setState(() {});
                  }),
        ),
        textInputAction: TextInputAction.search,
        onChanged: (_) => setState(() {}),
        onSubmitted: _submit,
      ),
      const SizedBox(height: 10),
      SizedBox(
        height: 38,
        child: ListView(scrollDirection: Axis.horizontal, children: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(label: const Text('All'), selected: _categoryId == null, onSelected: (_) => setState(() => _categoryId = null)),
          ),
          for (final c in prov.categories)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(label: Text(c.name), selected: _categoryId == c.id, onSelected: (_) => setState(() => _categoryId = c.id)),
            ),
        ]),
      ),
      const SizedBox(height: 10),
      Expanded(
        child: prov.loading && prov.all.isEmpty
            ? const Center(child: CircularProgressIndicator())
            : prov.error != null && prov.all.isEmpty
                ? ErrorState(message: prov.error!, onRetry: prov.load)
                : list.isEmpty
                    ? const EmptyState(icon: Icons.search_off, title: 'No products found', message: 'Only active products are shown.')
                    : RefreshIndicator(
                        onRefresh: prov.load,
                        child: GridView.builder(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: EdgeInsets.only(bottom: wide ? 0 : 80),
                          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 190,
                            mainAxisExtent: 236,
                            crossAxisSpacing: 10,
                            mainAxisSpacing: 10,
                          ),
                          itemCount: list.length,
                          itemBuilder: (_, i) => _ProductTile(list[i]),
                        ),
                      ),
      ),
    ]);

    if (wide) {
      return Padding(
        padding: const EdgeInsets.all(14),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: catalog),
          const SizedBox(width: 14),
          SizedBox(width: 400, child: const CartPanel()),
        ]),
      );
    }

    return Stack(children: [
      Padding(padding: const EdgeInsets.all(14), child: catalog),
      Positioned(
        left: 14,
        right: 14,
        bottom: 14,
        child: FilledButton.icon(
          style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
          onPressed: _openCartSheet,
          icon: Badge(isLabelVisible: cart.itemCount > 0, label: Text('${cart.itemCount}'), child: const Icon(Icons.shopping_cart)),
          label: Text(cart.isEmpty ? 'Cart is empty' : 'View cart • ${Fmt.money(cart.total)}'),
        ),
      ),
    ]);
  }
}

class _ProductTile extends StatelessWidget {
  final Product p;
  const _ProductTile(this.p);

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartProvider>();
    final inCart = cart.qtyOf(p.id);
    final disabled = p.isOut;
    return Opacity(
      opacity: disabled ? 0.55 : 1,
      child: AppCard(
        padding: const EdgeInsets.all(10),
        onTap: disabled
            ? null
            : () {
                final err = cart.add(p);
                if (err != null) showError(context, err);
              },
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Stack(children: [
            AspectRatio(
              aspectRatio: 1.5,
              child: LayoutBuilder(
                builder: (_, c) => ProductImage(url: p.imageUrl, size: c.maxWidth, radius: 10),
              ),
            ),
            if (inCart > 0)
              Positioned(
                top: 4,
                right: 4,
                child: CircleAvatar(radius: 12, backgroundColor: AppColors.primary, child: Text('$inCart', style: const TextStyle(color: Colors.white, fontSize: 12))),
              ),
          ]),
          const SizedBox(height: 8),
          Text(p.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
          Text(p.sku, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.grey, fontSize: 11)),
          const Spacer(),
          Text(Fmt.money(p.sellingPrice), style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.bold)),
          const SizedBox(height: 2),
          StockBadge(stock: p.currentStock, low: p.lowStockLevel),
        ]),
      ),
    );
  }
}
