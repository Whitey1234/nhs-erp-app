import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_utils.dart';
import '../../models/models.dart';
import '../../providers/providers.dart';
import '../../services/receipt_service.dart';
import '../../widgets/common.dart';

class SaleDetailScreen extends StatefulWidget {
  final String saleId;
  final Sale? sale;
  const SaleDetailScreen({super.key, required this.saleId, this.sale});
  @override
  State<SaleDetailScreen> createState() => _SaleDetailScreenState();
}

class _SaleDetailScreenState extends State<SaleDetailScreen> {
  late Future<Sale> _future;

  @override
  void initState() {
    super.initState();
    _future = widget.sale != null ? Future.value(widget.sale) : context.read<SalesProvider>().fetchOne(widget.saleId);
  }

  @override
  Widget build(BuildContext context) {
    final business = context.watch<SessionProvider>().settings?.businessName ?? 'NHS ERP';
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Invoice'), backgroundColor: Colors.white),
      body: FutureBuilder<Sale>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          if (snap.hasError) {
            return ErrorState(
                message: friendlyError(snap.error!),
                onRetry: () => setState(() => _future = context.read<SalesProvider>().fetchOne(widget.saleId)));
          }
          final s = snap.data!;
          Widget row(String k, String v, {bool bold = false, Color? color}) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  Text(k, style: TextStyle(color: bold ? null : Colors.blueGrey, fontWeight: bold ? FontWeight.bold : null)),
                  Text(v, style: TextStyle(fontWeight: bold ? FontWeight.bold : FontWeight.w600, fontSize: bold ? 18 : 14, color: color)),
                ]),
              );
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: ListView(padding: const EdgeInsets.all(18), children: [
                AppCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Center(child: Text(business, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: AppColors.navy))),
                    const SizedBox(height: 4),
                    Center(child: Text(s.invoiceNo, style: const TextStyle(fontWeight: FontWeight.w600))),
                    const SizedBox(height: 6),
                    Center(child: StatusChip(s.status == 'completed' ? 'Completed' : s.status, AppColors.success)),
                    const Divider(height: 28),
                    row('Date', Fmt.dateTime(s.createdAt)),
                    row('Customer', s.customerName ?? 'Walk-in'),
                    if (s.customerPhone != null) row('Phone', s.customerPhone!),
                    if (s.cashier != null) row('Cashier', s.cashier!),
                    row('Payment', Fmt.paymentLabel(s.paymentMethod)),
                    const Divider(height: 28),
                    for (final i in s.items)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        child: Row(children: [
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(i.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                              Text('${i.quantity} × ${Fmt.money(i.unitPrice)} • SKU ${i.sku}', style: const TextStyle(color: Colors.grey, fontSize: 12)),
                            ]),
                          ),
                          Text(Fmt.money(i.lineTotal), style: const TextStyle(fontWeight: FontWeight.w600)),
                        ]),
                      ),
                    const Divider(height: 28),
                    row('Subtotal', Fmt.money(s.subtotal)),
                    if (s.discount > 0) row('Discount', '-${Fmt.money(s.discount)}'),
                    row('Tax (${s.taxRate.toStringAsFixed(s.taxRate % 1 == 0 ? 0 : 2)}%)', Fmt.money(s.taxAmount)),
                    const Divider(height: 20),
                    row('Total', Fmt.money(s.total), bold: true, color: AppColors.primary),
                    row('Received', Fmt.money(s.amountReceived)),
                    if (s.changeAmount > 0) row('Change', Fmt.money(s.changeAmount)),
                  ]),
                ),
                const SizedBox(height: 14),
                Row(children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => ReceiptService.printReceipt(s, business).catchError((e) {
                        if (context.mounted) showError(context, friendlyError(e));
                      }),
                      icon: const Icon(Icons.print),
                      label: const Text('Print'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => ReceiptService.downloadReceipt(s, business).catchError((e) {
                        if (context.mounted) showError(context, friendlyError(e));
                      }),
                      icon: const Icon(Icons.download),
                      label: const Text('Download PDF'),
                    ),
                  ),
                ]),
              ]),
            ),
          );
        },
      ),
    );
  }
}
