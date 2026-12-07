import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/app_utils.dart';
import '../models/models.dart';

SupabaseClient get _db => Supabase.instance.client;

class ProfileRepository {
  Future<Map<String, dynamic>?> fetchMine() async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) return null;
    return _db.from('profiles').select().eq('id', uid).maybeSingle();
  }

  Future<AppSettings> fetchSettings() async =>
      AppSettings.fromJson(await _db.from('settings').select().eq('id', 1).single());
}

class ProductRepository {
  static const _select = '*, categories(name)';

  Future<List<Product>> fetchAll() async {
    final out = <Product>[];
    const page = 1000;
    for (var from = 0;; from += page) {
      final rows = await _db
          .from('products')
          .select(_select)
          .isFilter('deleted_at', null)
          .order('name')
          .range(from, from + page - 1);
      out.addAll(rows.map(Product.fromJson));
      if (rows.length < page) break;
    }
    return out;
  }

  Future<List<Category>> fetchCategories() async {
    final rows = await _db.from('categories').select().order('name');
    return rows.map(Category.fromJson).toList();
  }

  Future<void> addCategory(String name) => _db.from('categories').insert({'name': name.trim()});
  Future<void> renameCategory(String id, String name) =>
      _db.from('categories').update({'name': name.trim()}).eq('id', id);
  Future<void> deleteCategory(String id) => _db.from('categories').delete().eq('id', id);

  /// [data] must not contain current_stock for updates (stock changes go through Inventory).
  Future<void> create(Map<String, dynamic> data) => _db.from('products').insert(data);
  Future<void> update(String id, Map<String, dynamic> data) =>
      _db.from('products').update(data).eq('id', id);

  /// Soft delete: history (sales, stock movements) is preserved.
  Future<void> softDelete(String id) =>
      _db.from('products').update({'deleted_at': DateTime.now().toUtc().toIso8601String()}).eq('id', id);

  Future<String> uploadImage(Uint8List bytes, String ext) async {
    final path = '${newUuid()}.$ext';
    await _db.storage.from('product-images').uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: 'image/${ext == 'jpg' ? 'jpeg' : ext}'),
        );
    return _db.storage.from('product-images').getPublicUrl(path);
  }
}

class InventoryRepository {
  Future<List<StockMovement>> fetchMovements({
    String? productId,
    String? type,
    int offset = 0,
    int limit = 50,
  }) async {
    var q = _db.from('stock_movements').select('*, products(name, sku), profiles(full_name, email)');
    if (productId != null) q = q.eq('product_id', productId);
    if (type != null) q = q.eq('movement_type', type);
    final rows = await q.order('created_at', ascending: false).range(offset, offset + limit - 1);
    return rows.map(StockMovement.fromJson).toList();
  }

  Future<void> adjust({
    required String productId,
    required String type,
    required int quantity,
    String? reason,
  }) =>
      _db.rpc('adjust_stock', params: {
        'p_product_id': productId,
        'p_type': type,
        'p_quantity': quantity,
        'p_reason': reason,
      });
}

class SalesRepository {
  static const _select = '*, sale_items(*), payments(*), profiles(full_name, email)';

  Future<String> completeSale({
    required List<CartItem> items,
    required double discount,
    required String method,
    required double amountReceived,
    String? customerName,
    String? customerPhone,
    String? notes,
    required String clientRef,
  }) async {
    final id = await _db.rpc('complete_sale', params: {
      'p_items': items.map((i) => {'product_id': i.product.id, 'quantity': i.quantity}).toList(),
      'p_discount': discount,
      'p_payment_method': method,
      'p_amount_received': amountReceived,
      'p_customer_name': customerName,
      'p_customer_phone': customerPhone,
      'p_notes': notes,
      'p_client_ref': clientRef,
    });
    return id as String;
  }

  Future<Sale> fetchOne(String id) async => Sale.fromJson(await _db.from('sales').select(_select).eq('id', id).single());

  Future<List<Sale>> fetchSales({
    String search = '',
    DateTime? from,
    DateTime? to,
    int offset = 0,
    int limit = 30,
  }) async {
    var q = _db.from('sales').select(_select);
    final s = search.trim().replaceAll(RegExp(r'[,()%]'), ' ');
    if (s.isNotEmpty) q = q.or('invoice_no.ilike.%$s%,customer_name.ilike.%$s%');
    if (from != null) q = q.gte('created_at', DateTime(from.year, from.month, from.day).toUtc().toIso8601String());
    if (to != null) q = q.lt('created_at', DateTime(to.year, to.month, to.day + 1).toUtc().toIso8601String());
    final rows = await q.order('created_at', ascending: false).range(offset, offset + limit - 1);
    return rows.map(Sale.fromJson).toList();
  }
}

class DashboardRepository {
  Future<DashboardData> fetch() async =>
      DashboardData.fromJson(Map<String, dynamic>.from(await _db.rpc('dashboard_summary')));
}
