import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show ChangeNotifier;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/app_utils.dart';
import '../models/models.dart';
import '../repositories/repositories.dart';

/// Current user role + business settings.
class SessionProvider extends ChangeNotifier {
  final _repo = ProfileRepository();
  String role = 'staff';
  String fullName = '';
  AppSettings? settings;
  bool loaded = false;
  String? error;

  bool get isAdmin => role == 'admin';
  double get taxRate => settings?.taxRate ?? 0;

  Future<void> load() async {
    try {
      final p = await _repo.fetchMine();
      role = p?['role'] ?? 'staff';
      fullName = p?['full_name'] ?? '';
      settings = await _repo.fetchSettings();
      Fmt.symbol = settings!.currencySymbol;
      error = null;
    } catch (e) {
      error = friendlyError(e);
    }
    loaded = true;
    notifyListeners();
  }
}

enum StockFilter { all, inStock, low, out }

class ProductProvider extends ChangeNotifier {
  final _repo = ProductRepository();
  List<Product> all = [];
  List<Category> categories = [];
  bool loading = false;
  String? error;

  String query = '';
  String? categoryId;
  String? status; // active / inactive / null
  StockFilter stockFilter = StockFilter.all;
  String sortBy = 'name';
  bool ascending = true;

  List<Product> get filtered {
    final q = query.trim().toLowerCase();
    final list = all.where((p) {
      if (q.isNotEmpty &&
          !(p.name.toLowerCase().contains(q) ||
              p.sku.toLowerCase().contains(q) ||
              (p.barcode ?? '').toLowerCase().contains(q) ||
              (p.brand ?? '').toLowerCase().contains(q))) {
        return false;
      }
      if (categoryId != null && p.categoryId != categoryId) return false;
      if (status != null && p.status != status) return false;
      return switch (stockFilter) {
        StockFilter.all => true,
        StockFilter.inStock => p.currentStock > 0,
        StockFilter.low => p.isLow,
        StockFilter.out => p.isOut,
      };
    }).toList();
    int cmp(Product a, Product b) => switch (sortBy) {
          'price' => a.sellingPrice.compareTo(b.sellingPrice),
          'stock' => a.currentStock.compareTo(b.currentStock),
          'created' => a.createdAt.compareTo(b.createdAt),
          _ => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        };
    list.sort((a, b) => ascending ? cmp(a, b) : cmp(b, a));
    return list;
  }

  void setFilters({String? query, Object? categoryId = _keep, Object? status = _keep, StockFilter? stock, String? sortBy, bool? ascending}) {
    if (query != null) this.query = query;
    if (categoryId != _keep) this.categoryId = categoryId as String?;
    if (status != _keep) this.status = status as String?;
    if (stock != null) stockFilter = stock;
    if (sortBy != null) this.sortBy = sortBy;
    if (ascending != null) this.ascending = ascending;
    notifyListeners();
  }

  static const _keep = Object();

  Future<void> load({bool silent = false}) async {
    if (!silent) {
      loading = true;
      notifyListeners();
    }
    try {
      final r = await Future.wait([_repo.fetchAll(), _repo.fetchCategories()]);
      all = r[0] as List<Product>;
      categories = r[1] as List<Category>;
      error = null;
    } catch (e) {
      error = friendlyError(e);
    }
    loading = false;
    notifyListeners();
  }

  Product? byId(String id) {
    for (final p in all) {
      if (p.id == id) return p;
    }
    return null;
  }

  Product? byCode(String code) {
    final c = code.trim().toLowerCase();
    if (c.isEmpty) return null;
    for (final p in all) {
      if ((p.barcode ?? '').toLowerCase() == c || p.sku.toLowerCase() == c) return p;
    }
    return null;
  }

  Future<String?> uploadImage(Uint8List bytes, String ext) => _repo.uploadImage(bytes, ext);

  Future<void> save({String? id, required Map<String, dynamic> data}) async {
    if (id == null) {
      await _repo.create(data);
    } else {
      await _repo.update(id, data);
    }
    await load(silent: true);
  }

  Future<void> delete(String id) async {
    await _repo.softDelete(id);
    await load(silent: true);
  }

  Future<void> saveCategory({String? id, required String name}) async {
    id == null ? await _repo.addCategory(name) : await _repo.renameCategory(id, name);
    await load(silent: true);
  }

  Future<void> deleteCategory(String id) async {
    await _repo.deleteCategory(id);
    if (categoryId == id) categoryId = null;
    await load(silent: true);
  }
}

class InventoryProvider extends ChangeNotifier {
  final _repo = InventoryRepository();
  List<StockMovement> movements = [];
  bool loading = false;
  bool hasMore = false;
  String? error;
  String? productId;
  String? type;
  static const _page = 50;

  Future<void> load({String? productId, String? type, bool keepFilters = false}) async {
    if (!keepFilters) {
      this.productId = productId;
      this.type = type;
    }
    loading = true;
    notifyListeners();
    try {
      movements = await _repo.fetchMovements(productId: this.productId, type: this.type, limit: _page);
      hasMore = movements.length == _page;
      error = null;
    } catch (e) {
      error = friendlyError(e);
    }
    loading = false;
    notifyListeners();
  }

  Future<void> loadMore() async {
    if (loading || !hasMore) return;
    try {
      final more = await _repo.fetchMovements(
          productId: productId, type: type, offset: movements.length, limit: _page);
      movements = [...movements, ...more];
      hasMore = more.length == _page;
      notifyListeners();
    } catch (_) {}
  }

  Future<void> adjust({required String productId, required String type, required int quantity, String? reason}) async {
    await _repo.adjust(productId: productId, type: type, quantity: quantity, reason: reason);
    await load(keepFilters: true);
  }
}

class CartProvider extends ChangeNotifier {
  final _repo = SalesRepository();
  final Map<String, CartItem> _items = {};
  double discount = 0;
  String method = 'cash';
  double cashReceived = 0;
  String customerName = '';
  String customerPhone = '';
  double taxRate = 0;
  bool submitting = false;
  String _clientRef = newUuid();

  List<CartItem> get items => _items.values.toList();
  bool get isEmpty => _items.isEmpty;
  int get itemCount => _items.values.fold(0, (a, b) => a + b.quantity);
  double get subtotal => _items.values.fold(0.0, (a, b) => a + b.lineTotal);
  double get effectiveDiscount => discount.clamp(0, subtotal).toDouble();
  double get taxAmount => double.parse(((subtotal - effectiveDiscount) * taxRate / 100).toStringAsFixed(2));
  double get total => subtotal - effectiveDiscount + taxAmount;
  double get change => method == 'cash' ? (cashReceived - total).clamp(0, double.infinity).toDouble() : 0;
  bool get paymentOk => method != 'cash' || cashReceived >= total;
  int qtyOf(String productId) => _items[productId]?.quantity ?? 0;

  /// Returns an error message, or null on success.
  String? add(Product p) {
    if (!p.isActive) return '"${p.name}" is inactive.';
    final cur = qtyOf(p.id);
    if (p.currentStock <= 0) return '"${p.name}" is out of stock.';
    if (cur + 1 > p.currentStock) return 'Only ${p.currentStock} of "${p.name}" available.';
    _items.update(p.id, (i) => i..quantity += 1, ifAbsent: () => CartItem(p, 1));
    notifyListeners();
    return null;
  }

  String? setQty(String id, int q) {
    final i = _items[id];
    if (i == null) return null;
    if (q <= 0) {
      _items.remove(id);
    } else if (q > i.product.currentStock) {
      return 'Only ${i.product.currentStock} available.';
    } else {
      i.quantity = q;
    }
    notifyListeners();
    return null;
  }

  void remove(String id) {
    _items.remove(id);
    notifyListeners();
  }

  void update({double? discount, String? method, double? cashReceived, String? customerName, String? customerPhone}) {
    if (discount != null) this.discount = discount;
    if (method != null) this.method = method;
    if (cashReceived != null) this.cashReceived = cashReceived;
    if (customerName != null) this.customerName = customerName;
    if (customerPhone != null) this.customerPhone = customerPhone;
    notifyListeners();
  }

  void clear() {
    _items.clear();
    discount = 0;
    cashReceived = 0;
    customerName = '';
    customerPhone = '';
    method = 'cash';
    _clientRef = newUuid();
    notifyListeners();
  }

  /// Refresh cart product snapshots after stock reloads; drop vanished items.
  void syncWith(List<Product> products) {
    final map = {for (final p in products) p.id: p};
    for (final id in _items.keys.toList()) {
      final p = map[id];
      if (p == null) {
        _items.remove(id);
      } else {
        final it = _items[id]!;
        _items[id] = CartItem(p, it.quantity.clamp(1, p.currentStock < 1 ? 1 : p.currentStock));
      }
    }
    notifyListeners();
  }

  /// Returns the new sale id. Throws on failure; the cart is kept intact.
  Future<String> checkout() async {
    if (submitting) throw Exception('Sale is already being processed.');
    if (isEmpty) throw Exception('Cart is empty.');
    if (!paymentOk) throw Exception('Cash received is less than the total.');
    submitting = true;
    notifyListeners();
    try {
      final id = await _repo.completeSale(
        items: items,
        discount: effectiveDiscount,
        method: method,
        amountReceived: method == 'cash' ? cashReceived : total,
        customerName: customerName,
        customerPhone: customerPhone,
        clientRef: _clientRef,
      );
      clear();
      return id;
    } finally {
      submitting = false;
      notifyListeners();
    }
  }
}

class SalesProvider extends ChangeNotifier {
  final _repo = SalesRepository();
  List<Sale> sales = [];
  bool loading = false;
  bool hasMore = false;
  String? error;
  String search = '';
  DateTime? from;
  DateTime? to;
  static const _page = 30;

  Future<void> load({String? search, DateTime? from, DateTime? to, bool clearDates = false}) async {
    if (search != null) this.search = search;
    if (clearDates) {
      this.from = null;
      this.to = null;
    } else {
      if (from != null) this.from = from;
      if (to != null) this.to = to;
    }
    loading = true;
    notifyListeners();
    try {
      sales = await _repo.fetchSales(search: this.search, from: this.from, to: this.to, limit: _page);
      hasMore = sales.length == _page;
      error = null;
    } catch (e) {
      error = friendlyError(e);
    }
    loading = false;
    notifyListeners();
  }

  Future<void> loadMore() async {
    if (loading || !hasMore) return;
    try {
      final more = await _repo.fetchSales(
          search: search, from: from, to: to, offset: sales.length, limit: _page);
      sales = [...sales, ...more];
      hasMore = more.length == _page;
      notifyListeners();
    } catch (_) {}
  }

  Future<Sale> fetchOne(String id) => _repo.fetchOne(id);
}

class DashboardProvider extends ChangeNotifier {
  final _repo = DashboardRepository();
  DashboardData? data;
  bool loading = false;
  String? error;
  RealtimeChannel? _channel;
  Timer? _debounce;

  void listen() {
    if (_channel != null) return;
    final c = Supabase.instance.client;
    _channel = c.channel('dashboard-changes');
    for (final t in ['products', 'sales', 'stock_movements']) {
      _channel!.onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: t,
        callback: (_) {
          _debounce?.cancel();
          _debounce = Timer(const Duration(seconds: 1), () => load(silent: true));
        },
      );
    }
    _channel!.subscribe();
  }

  Future<void> load({bool silent = false}) async {
    if (!silent) {
      loading = true;
      notifyListeners();
    }
    try {
      data = await _repo.fetch();
      error = null;
    } catch (e) {
      error = friendlyError(e);
    }
    loading = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    if (_channel != null) Supabase.instance.client.removeChannel(_channel!);
    super.dispose();
  }
}
