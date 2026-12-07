import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/app_utils.dart';
import '../providers/providers.dart';
import '../widgets/common.dart';
import 'sales/sale_detail_screen.dart';

/// Live dashboard: every figure comes from the `dashboard_summary` RPC.
class DashboardPage extends StatefulWidget {
  final ValueChanged<int> onNavigate;
  const DashboardPage({super.key, required this.onNavigate});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  @override
  void initState() {
    super.initState();
    final d = context.read<DashboardProvider>();
    d.load();
    d.listen();
  }

  @override
  Widget build(BuildContext context) {
    final dash = context.watch<DashboardProvider>();
    final data = dash.data;
    final session = context.watch<SessionProvider>();
    final user = Supabase.instance.client.auth.currentUser;
    final name = (session.fullName.isNotEmpty ? session.fullName : (user?.userMetadata?['full_name'] ?? 'there')).toString();

    if (data == null) {
      return dash.error != null
          ? ErrorState(message: dash.error!, onRetry: dash.load)
          : const Center(child: CircularProgressIndicator());
    }

    final w = MediaQuery.sizeOf(context).width;
    final cards = [
      _Stat('Total Products', Fmt.integer(data.totalProducts), Icons.inventory_2_rounded, AppColors.primary, 'Active catalog'),
      _Stat('Total Stock Items', Fmt.integer(data.totalStock), Icons.layers_rounded, AppColors.cyan, 'Units on hand'),
      _Stat('Low Stock', Fmt.integer(data.lowStockCount), Icons.warning_amber_rounded, AppColors.warning, 'Need restocking'),
      _Stat('Out of Stock', Fmt.integer(data.outOfStockCount), Icons.remove_shopping_cart_rounded, AppColors.danger, 'Unavailable'),
      _Stat("Today's Sales", Fmt.money(data.todaySales), Icons.today_rounded, AppColors.success, '${data.todayCount} invoices'),
      _Stat('Total Sales', Fmt.money(data.totalSales), Icons.payments_rounded, AppColors.violet, '${data.totalCount} invoices'),
    ];

    return RefreshIndicator(
      onRefresh: dash.load,
      child: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [Color(0xFF2563EB), Color(0xFF1D4ED8)]),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('DASHBOARD',
                      style: TextStyle(color: Colors.white70, fontSize: 12, letterSpacing: 1.5, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Text('Welcome, ${name.split(' ').first}!',
                      style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Text(DateFormat('EEEE, dd MMMM yyyy').format(DateTime.now()),
                      style: const TextStyle(color: Colors.white70, fontSize: 13)),
                ]),
              ),
              IconButton(
                tooltip: 'Refresh',
                onPressed: dash.load,
                icon: dash.loading
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                    : const Icon(Icons.refresh, color: Colors.white),
              ),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: AppColors.primary),
                onPressed: () => widget.onNavigate(3),
                icon: const Icon(Icons.point_of_sale),
                label: const Text('New Sale'),
              ),
            ]),
          ),
          const SizedBox(height: 20),
          GridView.count(
            crossAxisCount: w >= 1000 ? 3 : (w >= 600 ? 3 : 2),
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: w >= 600 ? 2.1 : 1.35,
            children: [for (final c in cards) c],
          ),
          const SizedBox(height: 20),
          LayoutBuilder(builder: (context, c) {
            final wide = c.maxWidth >= 900;
            final chart = _Panel(title: 'Sales Overview (last 7 days)', child: _BarChart(data.dailySales));
            final best = _Panel(
              title: 'Best-Selling Products',
              child: data.bestSellers.isEmpty
                  ? const _Empty('No sales yet')
                  : Column(children: [
                      for (var i = 0; i < data.bestSellers.length; i++)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: CircleAvatar(radius: 14, backgroundColor: const Color(0xFFDBEAFE),
                              child: Text('${i + 1}', style: const TextStyle(fontSize: 12, color: AppColors.primary))),
                          title: Text(data.bestSellers[i]['name'], overflow: TextOverflow.ellipsis),
                          subtitle: Text(Fmt.money(toD(data.bestSellers[i]['revenue']))),
                          trailing: Text('${data.bestSellers[i]['qty']} sold', style: const TextStyle(fontWeight: FontWeight.w600)),
                        ),
                    ]),
            );
            return wide
                ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(flex: 3, child: chart),
                    const SizedBox(width: 14),
                    Expanded(flex: 2, child: best),
                  ])
                : Column(children: [chart, const SizedBox(height: 14), best]);
          }),
          const SizedBox(height: 14),
          LayoutBuilder(builder: (context, c) {
            final wide = c.maxWidth >= 900;
            final recent = _Panel(
              title: 'Recent Transactions',
              action: TextButton(onPressed: () => widget.onNavigate(4), child: const Text('View all')),
              child: data.recentSales.isEmpty
                  ? const _Empty('No transactions yet')
                  : Column(children: [
                      for (final s in data.recentSales)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: const CircleAvatar(radius: 18, backgroundColor: Color(0xFFDCFCE7),
                              child: Icon(Icons.receipt_long, size: 18, color: AppColors.success)),
                          title: Text(s['invoice_no']),
                          subtitle: Text('${Fmt.dateTime(DateTime.parse(s['created_at']))}'
                              '${s['method'] != null ? ' • ${Fmt.paymentLabel(s['method'])}' : ''}'),
                          trailing: Text(Fmt.money(toD(s['total'])), style: const TextStyle(fontWeight: FontWeight.bold)),
                          onTap: () => pushPage(context, SaleDetailScreen(saleId: s['id'])),
                        ),
                    ]),
            );
            final low = _Panel(
              title: 'Low Stock Alerts',
              action: TextButton(onPressed: () => widget.onNavigate(2), child: const Text('Inventory')),
              child: data.lowStock.isEmpty
                  ? const _Empty('All products are well stocked')
                  : Column(children: [
                      for (final p in data.lowStock)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(p['name'], overflow: TextOverflow.ellipsis),
                          subtitle: Text('SKU ${p['sku']}'),
                          trailing: StockBadge(stock: (p['current_stock'] as num).toInt(), low: (p['low_stock_level'] as num).toInt()),
                        ),
                    ]),
            );
            return wide
                ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(flex: 3, child: recent),
                    const SizedBox(width: 14),
                    Expanded(flex: 2, child: low),
                  ])
                : Column(children: [recent, const SizedBox(height: 14), low]);
          }),
          const SizedBox(height: 16),
          const Center(child: Text('NHS ERP • Version 1.0.0', style: TextStyle(color: Colors.grey, fontSize: 12))),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String title, value, hint;
  final IconData icon;
  final Color color;
  const _Stat(this.title, this.value, this.icon, this.color, this.hint);

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Row(children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)),
          child: Icon(icon, color: color),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: AppColors.navy)),
            ),
            Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
            Text(hint, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, color: Colors.grey)),
          ]),
        ),
      ]),
    );
  }
}

class _Panel extends StatelessWidget {
  final String title;
  final Widget child;
  final Widget? action;
  const _Panel({required this.title, required this.child, this.action});

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.navy))),
          if (action != null) action!,
        ]),
        const SizedBox(height: 8),
        child,
      ]),
    );
  }
}

class _Empty extends StatelessWidget {
  final String text;
  const _Empty(this.text);
  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.symmetric(vertical: 28), child: Center(child: Text(text, style: const TextStyle(color: Colors.grey))));
}

class _BarChart extends StatelessWidget {
  final List<Map<String, dynamic>> days;
  const _BarChart(this.days);

  @override
  Widget build(BuildContext context) {
    final values = days.map((d) => toD(d['total'])).toList();
    final maxV = values.fold(0.0, (a, b) => b > a ? b : a);
    if (maxV == 0) return const _Empty('No sales in the last 7 days');
    return SizedBox(
      height: 210,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < days.length; i++)
            Expanded(
              child: Tooltip(
                message: '${DateFormat('dd MMM').format(DateTime.parse(days[i]['day']))}: ${Fmt.money(values[i])}',
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                    Text(values[i] == 0 ? '' : Fmt.integer(values[i]), style: const TextStyle(fontSize: 10, color: Colors.blueGrey)),
                    const SizedBox(height: 3),
                    Container(
                      height: values[i] == 0 ? 3 : (values[i] / maxV * 150).clamp(3, 150).toDouble(),
                      decoration: BoxDecoration(
                        color: values[i] == 0 ? const Color(0xFFE2E8F0) : AppColors.primary,
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(DateFormat('E').format(DateTime.parse(days[i]['day'])), style: const TextStyle(fontSize: 11)),
                  ]),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
