import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/app_utils.dart';
import '../providers/providers.dart';
import 'dashboard_screen.dart';
import 'inventory/inventory_page.dart';
import 'pos/pos_page.dart';
import 'products/products_page.dart';
import 'sales/sales_page.dart';
import 'users/users_page.dart';

class _Dest {
  final String label;
  final IconData icon;
  const _Dest(this.label, this.icon);
}

const _dests = [
  _Dest('Dashboard', Icons.dashboard_rounded),
  _Dest('Products', Icons.inventory_2_rounded),
  _Dest('Inventory', Icons.warehouse_rounded),
  _Dest('POS', Icons.point_of_sale_rounded),
  _Dest('Sales', Icons.receipt_long_rounded),
  _Dest('Users', Icons.manage_accounts_rounded), // admin only
];

/// Signed-in area. Providers live here so they are discarded on logout.
class AppShell extends StatelessWidget {
  const AppShell({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => SessionProvider()..load()),
        ChangeNotifierProvider(create: (_) => ProductProvider()),
        ChangeNotifierProvider(create: (_) => InventoryProvider()),
        ChangeNotifierProvider(create: (_) => CartProvider()),
        ChangeNotifierProvider(create: (_) => SalesProvider()),
        ChangeNotifierProvider(create: (_) => DashboardProvider()),
      ],
      child: const _Shell(),
    );
  }
}

class _Shell extends StatefulWidget {
  const _Shell();
  @override
  State<_Shell> createState() => _ShellState();
}

class _ShellState extends State<_Shell> {
  int _index = 0;

  void _go(int i) => setState(() => _index = i);

  Widget _page() => switch (_index) {
        0 => DashboardPage(onNavigate: _go),
        1 => const ProductsPage(),
        2 => const InventoryPage(),
        3 => const PosPage(),
        4 => const SalesPage(),
        _ => const UsersPage(),
      };

  Future<void> _logout() async {
    if (await confirmDialog(context, title: 'Logout', message: 'Do you want to sign out?', confirmLabel: 'Logout')) {
      await Supabase.instance.client.auth.signOut();
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionProvider>();
    final dests = session.isAdmin ? _dests : _dests.sublist(0, _dests.length - 1);
    if (_index >= dests.length) _index = 0;
    final desktop = Responsive.isDesktop(context);
    final tablet = Responsive.isTablet(context);
    final user = Supabase.instance.client.auth.currentUser;
    final name = session.fullName.isNotEmpty ? session.fullName : (user?.email ?? '');

    final logoutBtn = IconButton(tooltip: 'Logout', onPressed: _logout, icon: const Icon(Icons.logout, color: Color(0xFF475569)));
    final roleChip = Padding(
      padding: const EdgeInsets.only(right: 4),
      child: Center(child: StatusChipSmall(session.isAdmin ? 'Admin' : 'Staff')),
    );

    final body = !session.loaded
        ? const Center(child: CircularProgressIndicator())
        : session.error != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.error_outline, size: 48, color: AppColors.danger),
                    const SizedBox(height: 12),
                    Text(session.error!, textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    FilledButton(onPressed: () => session.load(), child: const Text('Retry')),
                  ]),
                ),
              )
            : _page();

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: const Row(children: [
          Image(image: AssetImage('assets/logo.png'), width: 34, height: 34),
          SizedBox(width: 10),
          Text('NHS ERP', style: TextStyle(color: AppColors.navy, fontWeight: FontWeight.bold)),
        ]),
        actions: [
          if (!Responsive.isMobile(context))
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Center(child: Text(name, style: const TextStyle(color: Colors.blueGrey, fontSize: 13))),
            ),
          roleChip,
          logoutBtn,
          const SizedBox(width: 8),
        ],
      ),
      drawer: (desktop || tablet)
          ? null
          : Drawer(
              child: SafeArea(
                child: Column(children: [
                  ListTile(
                    leading: const CircleAvatar(backgroundColor: Color(0xFFDBEAFE), child: Icon(Icons.person, color: AppColors.primary)),
                    title: Text(name, overflow: TextOverflow.ellipsis),
                    subtitle: Text(session.isAdmin ? 'Administrator' : 'Staff'),
                  ),
                  const Divider(),
                  for (var i = 0; i < dests.length; i++)
                    ListTile(
                      leading: Icon(dests[i].icon),
                      title: Text(dests[i].label),
                      selected: i == _index,
                      selectedColor: AppColors.primary,
                      onTap: () {
                        Navigator.pop(context);
                        _go(i);
                      },
                    ),
                ]),
              ),
            ),
      body: Row(children: [
        if (desktop)
          Container(
            width: 230,
            color: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
            child: Column(children: [
              for (var i = 0; i < dests.length; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: ListTile(
                    dense: true,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    leading: Icon(dests[i].icon, color: i == _index ? AppColors.primary : Colors.blueGrey),
                    title: Text(dests[i].label,
                        style: TextStyle(fontWeight: FontWeight.w600, color: i == _index ? AppColors.primary : AppColors.navy)),
                    selected: i == _index,
                    selectedTileColor: const Color(0xFFEFF4FF),
                    onTap: () => _go(i),
                  ),
                ),
            ]),
          )
        else if (tablet)
          NavigationRail(
            backgroundColor: Colors.white,
            selectedIndex: _index,
            onDestinationSelected: _go,
            labelType: NavigationRailLabelType.all,
            destinations: [
              for (final d in dests) NavigationRailDestination(icon: Icon(d.icon), label: Text(d.label)),
            ],
          ),
        Expanded(child: body),
      ]),
    );
  }
}

class StatusChipSmall extends StatelessWidget {
  final String text;
  const StatusChipSmall(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(color: const Color(0xFFDBEAFE), borderRadius: BorderRadius.circular(10)),
        child: Text(text, style: const TextStyle(fontSize: 11, color: AppColors.primary, fontWeight: FontWeight.w600)),
      );
}
