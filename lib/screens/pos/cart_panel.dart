import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/app_utils.dart';
import '../../models/models.dart';
import '../../providers/providers.dart';
import '../../services/receipt_service.dart';
import '../../widgets/common.dart';

class CartPanel extends StatefulWidget {
  final bool inSheet;
  const CartPanel({super.key, this.inSheet = false});
  @override
  State<CartPanel> createState() => _CartPanelState();
}

class _CartPanelState extends State<CartPanel> {
  final _discount = TextEditingController();
  final _cash = TextEditingController();
  final _name = TextEditingController();
  final _phone = TextEditingController();

  @override
  void initState() {
    super.initState();
    final c = context.read<CartProvider>();
    if (c.discount > 0) _discount.text = c.discount.toString();
    if (c.cashReceived > 0) _cash.text = c.cashReceived.toString();
    _name.text = c.customerName;
    _phone.text = c.customerPhone;
  }

  @override
  void dispose() {
    _discount.dispose();
    _cash.dispose();
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _checkout() async {
    final cart = context.read<CartProvider>();
    final salesProv = context.read<SalesProvider>();
    final products = context.read<ProductProvider>();
    final business = context.read<SessionProvider>().settings?.businessName ?? 'NHS ERP';
    final nav = Navigator.of(context);

    if (!cart.paymentOk) {
      showError(context, 'Cash received is less than the total (${Fmt.money(cart.total)}).');
      return;
    }
    final total = cart.total;
    if (!await confirmDialog(context,
        title: 'Complete sale?', message: 'Total ${Fmt.money(total)} via ${Fmt.paymentLabel(cart.method)}.', confirmLabel: 'Complete')) {
      return;
    }
    if (!mounted) return;
    try {
      final id = await cart.checkout();
      _discount.clear();
      _cash.clear();
      _name.clear();
      _phone.clear();
      await products.load(silent: true);
      cart.syncWith(products.all);
      final sale = await salesProv.fetchOne(id);
      if (!mounted) return;
      await showDialog<void>(context: context, barrierDismissible: false, builder: (_) => _SuccessDialog(sale: sale, business: business));
      if (widget.inSheet && nav.canPop()) nav.pop();
    } catch (e) {
      if (!mounted) return;
      showError(context, friendlyError(e));
      // Stock may have changed under us: refresh so the cart reflects reality.
      await products.load(silent: true);
      cart.syncWith(products.all);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartProvider>();
    final items = cart.items;

    final itemsView = items.isEmpty
        ? const EmptyState(icon: Icons.shopping_cart_outlined, title: 'Cart is empty', message: 'Tap a product to add it.')
        : ListView.separated(
            itemCount: items.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (_, i) => _CartLine(items[i]),
          );

    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.shopping_cart, color: AppColors.primary),
          const SizedBox(width: 8),
          Text('Current Sale (${cart.itemCount})', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: AppColors.navy)),
          const Spacer(),
          if (!cart.isEmpty)
            TextButton(
              onPressed: () async {
                if (await confirmDialog(context, title: 'Clear cart?', message: 'Remove all items from the cart?', confirmLabel: 'Clear', danger: true)) {
                  cart.clear();
                  _discount.clear();
                  _cash.clear();
                  _name.clear();
                  _phone.clear();
                }
              },
              child: const Text('Clear'),
            ),
          if (widget.inSheet) IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
        ]),
        const Divider(),
        Expanded(flex: 3, child: itemsView),
        const Divider(),
        Flexible(
          flex: 4,
          child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: _name,
                    decoration: fieldDecoration('Customer (optional)'),
                    onChanged: (v) => cart.customerName = v,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    decoration: fieldDecoration('Phone'),
                    onChanged: (v) => cart.customerPhone = v,
                  ),
                ),
              ]),
              const SizedBox(height: 10),
              TextField(
                controller: _discount,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                decoration: fieldDecoration('Discount', prefix: '${Fmt.symbol} '),
                onChanged: (v) => cart.update(discount: double.tryParse(v) ?? 0),
              ),
              if (cart.discount > cart.subtotal && cart.subtotal > 0)
                const Padding(
                  padding: EdgeInsets.only(top: 4),
                  child: Text('Discount cannot exceed the subtotal', style: TextStyle(color: AppColors.danger, fontSize: 12)),
                ),
              const SizedBox(height: 10),
              _row('Subtotal', Fmt.money(cart.subtotal)),
              if (cart.effectiveDiscount > 0) _row('Discount', '-${Fmt.money(cart.effectiveDiscount)}'),
              _row('Tax (${cart.taxRate.toStringAsFixed(cart.taxRate % 1 == 0 ? 0 : 2)}%)', Fmt.money(cart.taxAmount)),
              const Divider(),
              _row('Grand Total', Fmt.money(cart.total), big: true),
              const SizedBox(height: 10),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final m in ['cash', 'card', 'mobile_banking', 'other'])
                  ChoiceChip(
                    label: Text(Fmt.paymentLabel(m)),
                    selected: cart.method == m,
                    onSelected: (_) => cart.update(method: m),
                  ),
              ]),
              if (cart.method == 'cash') ...[
                const SizedBox(height: 10),
                TextField(
                  controller: _cash,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                  decoration: fieldDecoration('Cash received', prefix: '${Fmt.symbol} '),
                  onChanged: (v) => cart.update(cashReceived: double.tryParse(v) ?? 0),
                ),
                const SizedBox(height: 6),
                Wrap(spacing: 6, children: [
                  ActionChip(
                    label: const Text('Exact'),
                    onPressed: cart.isEmpty
                        ? null
                        : () {
                            _cash.text = cart.total.toStringAsFixed(2);
                            cart.update(cashReceived: cart.total);
                          },
                  ),
                ]),
                const SizedBox(height: 4),
                _row('Change', Fmt.money(cart.change), color: AppColors.success),
              ],
            ]),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16), backgroundColor: AppColors.success),
            onPressed: cart.isEmpty || cart.submitting || !cart.paymentOk ? null : _checkout,
            icon: cart.submitting
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.check_circle),
            label: Text('Complete Sale  ${Fmt.money(cart.total)}'),
          ),
        ),
      ]),
    );
  }

  Widget _row(String k, String v, {bool big = false, Color? color}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(k, style: TextStyle(fontSize: big ? 16 : 13, fontWeight: big ? FontWeight.bold : FontWeight.normal)),
          Text(v, style: TextStyle(fontSize: big ? 20 : 13, fontWeight: FontWeight.bold, color: color ?? (big ? AppColors.primary : null))),
        ]),
      );
}

class _CartLine extends StatelessWidget {
  final CartItem item;
  const _CartLine(this.item);

  @override
  Widget build(BuildContext context) {
    final cart = context.read<CartProvider>();
    final p = item.product;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        ProductImage(url: p.imageUrl, size: 40, radius: 8),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
            Text('${Fmt.money(p.sellingPrice)} • ${p.currentStock} avail.', style: const TextStyle(color: Colors.grey, fontSize: 11)),
          ]),
        ),
        IconButton(
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.remove_circle_outline),
          onPressed: () => cart.setQty(p.id, item.quantity - 1),
        ),
        Text('${item.quantity}', style: const TextStyle(fontWeight: FontWeight.bold)),
        IconButton(
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.add_circle_outline),
          onPressed: () {
            final err = cart.setQty(p.id, item.quantity + 1);
            if (err != null) showError(context, err);
          },
        ),
        SizedBox(width: 70, child: Text(Fmt.money(item.lineTotal), textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13))),
        IconButton(
          visualDensity: VisualDensity.compact,
          tooltip: 'Remove',
          icon: const Icon(Icons.delete_outline, color: AppColors.danger, size: 20),
          onPressed: () => cart.remove(p.id),
        ),
      ]),
    );
  }
}

class _SuccessDialog extends StatelessWidget {
  final Sale sale;
  final String business;
  const _SuccessDialog({required this.sale, required this.business});

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      icon: const Icon(Icons.check_circle, color: AppColors.success, size: 56),
      title: const Text('Sale completed'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(sale.invoiceNo, style: const TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        Text(Fmt.money(sale.total), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: AppColors.primary)),
        if (sale.changeAmount > 0) Text('Change: ${Fmt.money(sale.changeAmount)}', style: const TextStyle(fontWeight: FontWeight.w600)),
      ]),
      actionsAlignment: MainAxisAlignment.center,
      actionsOverflowAlignment: OverflowBarAlignment.center,
      actions: [
        OutlinedButton.icon(
          onPressed: () => ReceiptService.printReceipt(sale, business).catchError((e) {
            if (context.mounted) showError(context, friendlyError(e));
          }),
          icon: const Icon(Icons.print),
          label: const Text('Print'),
        ),
        OutlinedButton.icon(
          onPressed: () => ReceiptService.downloadReceipt(sale, business).catchError((e) {
            if (context.mounted) showError(context, friendlyError(e));
          }),
          icon: const Icon(Icons.download),
          label: const Text('Download'),
        ),
        FilledButton(onPressed: () => Navigator.pop(context), child: const Text('New Sale')),
      ],
    );
  }
}
