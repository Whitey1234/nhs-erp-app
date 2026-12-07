import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_utils.dart';
import '../../providers/providers.dart';
import '../../widgets/common.dart';
import 'sale_detail_screen.dart';

class SalesPage extends StatefulWidget {
  const SalesPage({super.key});
  @override
  State<SalesPage> createState() => _SalesPageState();
}

class _SalesPageState extends State<SalesPage> {
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    final s = context.read<SalesProvider>();
    _search.text = s.search;
    s.load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _pickRange() async {
    final s = context.read<SalesProvider>();
    final now = DateTime.now();
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: now,
      initialDateRange: s.from != null && s.to != null ? DateTimeRange(start: s.from!, end: s.to!) : null,
    );
    if (r != null) s.load(from: r.start, to: r.end);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<SalesProvider>();
    final desktop = Responsive.isDesktop(context);
    final hasRange = s.from != null && s.to != null;

    return Padding(
      padding: const EdgeInsets.all(18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        PageTitle(title: 'Sales History', subtitle: 'All completed invoices', actions: [
          IconButton.outlined(tooltip: 'Refresh', onPressed: s.load, icon: const Icon(Icons.refresh)),
        ]),
        const SizedBox(height: 14),
        Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
          SizedBox(
            width: 280,
            child: TextField(
              controller: _search,
              decoration: fieldDecoration('Invoice no. or customer', icon: Icons.search),
              textInputAction: TextInputAction.search,
              onSubmitted: (v) => s.load(search: v),
            ),
          ),
          OutlinedButton.icon(
            onPressed: _pickRange,
            icon: const Icon(Icons.date_range),
            label: Text(hasRange ? '${Fmt.date(s.from!)} – ${Fmt.date(s.to!)}' : 'Filter by date'),
          ),
          if (hasRange || s.search.isNotEmpty)
            TextButton.icon(
              onPressed: () {
                _search.clear();
                s.load(search: '', clearDates: true);
              },
              icon: const Icon(Icons.clear),
              label: const Text('Clear filters'),
            ),
        ]),
        const SizedBox(height: 12),
        Expanded(
          child: s.loading && s.sales.isEmpty
              ? const Center(child: CircularProgressIndicator())
              : s.error != null
                  ? ErrorState(message: s.error!, onRetry: s.load)
                  : s.sales.isEmpty
                      ? const EmptyState(icon: Icons.receipt_long_outlined, title: 'No sales found', message: 'Completed sales will appear here.')
                      : RefreshIndicator(
                          onRefresh: s.load,
                          child: desktop ? _SalesTable(s) : _SalesList(s),
                        ),
        ),
      ]),
    );
  }
}

class _SalesTable extends StatelessWidget {
  final SalesProvider s;
  const _SalesTable(this.s);

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      child: Column(children: [
        AppCard(
          padding: EdgeInsets.zero,
          child: SizedBox(
            width: double.infinity,
            child: DataTable(
              showCheckboxColumn: false,
              headingRowColor: WidgetStateProperty.all(const Color(0xFFF1F5F9)),
              columns: const [
                DataColumn(label: Text('Invoice')),
                DataColumn(label: Text('Date')),
                DataColumn(label: Text('Customer')),
                DataColumn(label: Text('Payment')),
                DataColumn(label: Text('Discount'), numeric: true),
                DataColumn(label: Text('Total'), numeric: true),
                DataColumn(label: Text('Status')),
                DataColumn(label: Text('')),
              ],
              rows: [
                for (final x in s.sales)
                  DataRow(
                    onSelectChanged: (_) => pushPage(context, SaleDetailScreen(saleId: x.id, sale: x)),
                    cells: [
                      DataCell(Text(x.invoiceNo, style: const TextStyle(fontWeight: FontWeight.w600))),
                      DataCell(Text(Fmt.dateTime(x.createdAt))),
                      DataCell(Text(x.customerName ?? 'Walk-in')),
                      DataCell(Text(Fmt.paymentLabel(x.paymentMethod))),
                      DataCell(Text(Fmt.money(x.discount))),
                      DataCell(Text(Fmt.money(x.total), style: const TextStyle(fontWeight: FontWeight.bold))),
                      DataCell(const StatusChip('Completed', AppColors.success)),
                      DataCell(IconButton(
                        tooltip: 'View invoice',
                        icon: const Icon(Icons.visibility_outlined, size: 20),
                        onPressed: () => pushPage(context, SaleDetailScreen(saleId: x.id, sale: x)),
                      )),
                    ],
                  ),
              ],
            ),
          ),
        ),
        if (s.hasMore) Padding(padding: const EdgeInsets.all(10), child: OutlinedButton(onPressed: s.loadMore, child: const Text('Load more'))),
      ]),
    );
  }
}

class _SalesList extends StatelessWidget {
  final SalesProvider s;
  const _SalesList(this.s);

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      itemCount: s.sales.length + (s.hasMore ? 1 : 0),
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, i) {
        if (i == s.sales.length) {
          return Center(child: TextButton(onPressed: s.loadMore, child: const Text('Load more')));
        }
        final x = s.sales[i];
        return AppCard(
          padding: const EdgeInsets.all(12),
          onTap: () => pushPage(context, SaleDetailScreen(saleId: x.id, sale: x)),
          child: Row(children: [
            const CircleAvatar(backgroundColor: Color(0xFFDCFCE7), child: Icon(Icons.receipt_long, color: AppColors.success)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(x.invoiceNo, style: const TextStyle(fontWeight: FontWeight.bold)),
                Text('${Fmt.dateTime(x.createdAt)}\n${x.customerName ?? 'Walk-in'} • ${Fmt.paymentLabel(x.paymentMethod)}',
                    style: const TextStyle(color: Colors.grey, fontSize: 12)),
              ]),
            ),
            Text(Fmt.money(x.total), style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.primary)),
          ]),
        );
      },
    );
  }
}
