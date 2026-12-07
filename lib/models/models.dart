import '../core/app_utils.dart';

class Category {
  final String id;
  final String name;
  Category({required this.id, required this.name});
  factory Category.fromJson(Map<String, dynamic> j) => Category(id: j['id'], name: j['name']);
}

class Product {
  final String id;
  final String name;
  final String sku;
  final String? barcode;
  final String? categoryId;
  final String? categoryName;
  final String? brand;
  final double purchasePrice;
  final double sellingPrice;
  final int currentStock;
  final int lowStockLevel;
  final String? imageUrl;
  final String? description;
  final String status;
  final DateTime createdAt;
  final DateTime updatedAt;

  Product({
    required this.id,
    required this.name,
    required this.sku,
    this.barcode,
    this.categoryId,
    this.categoryName,
    this.brand,
    required this.purchasePrice,
    required this.sellingPrice,
    required this.currentStock,
    required this.lowStockLevel,
    this.imageUrl,
    this.description,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
  });

  bool get isActive => status == 'active';
  bool get isOut => currentStock <= 0;
  bool get isLow => currentStock > 0 && currentStock <= lowStockLevel;

  factory Product.fromJson(Map<String, dynamic> j) => Product(
        id: j['id'],
        name: j['name'],
        sku: j['sku'],
        barcode: j['barcode'],
        categoryId: j['category_id'],
        categoryName: (j['categories'] as Map<String, dynamic>?)?['name'],
        brand: j['brand'],
        purchasePrice: toD(j['purchase_price']),
        sellingPrice: toD(j['selling_price']),
        currentStock: (j['current_stock'] as num).toInt(),
        lowStockLevel: (j['low_stock_level'] as num).toInt(),
        imageUrl: j['image_url'],
        description: j['description'],
        status: j['status'],
        createdAt: DateTime.parse(j['created_at']),
        updatedAt: DateTime.parse(j['updated_at']),
      );
}

class StockMovement {
  final String id;
  final String productId;
  final String productName;
  final String sku;
  final int previousStock;
  final int newStock;
  final int quantityChanged;
  final String type;
  final String? reason;
  final String? userName;
  final DateTime createdAt;

  StockMovement({
    required this.id,
    required this.productId,
    required this.productName,
    required this.sku,
    required this.previousStock,
    required this.newStock,
    required this.quantityChanged,
    required this.type,
    this.reason,
    this.userName,
    required this.createdAt,
  });

  factory StockMovement.fromJson(Map<String, dynamic> j) {
    final p = j['products'] as Map<String, dynamic>?;
    final u = j['profiles'] as Map<String, dynamic>?;
    return StockMovement(
      id: j['id'],
      productId: j['product_id'],
      productName: p?['name'] ?? 'Unknown',
      sku: p?['sku'] ?? '',
      previousStock: (j['previous_stock'] as num).toInt(),
      newStock: (j['new_stock'] as num).toInt(),
      quantityChanged: (j['quantity_changed'] as num).toInt(),
      type: j['movement_type'],
      reason: j['reason'],
      userName: u?['full_name'] ?? u?['email'],
      createdAt: DateTime.parse(j['created_at']),
    );
  }

  static String label(String t) => switch (t) {
        'initial' => 'Opening Stock',
        'stock_in' => 'Stock In',
        'stock_out' => 'Stock Out',
        'sale' => 'Sale',
        _ => 'Adjustment',
      };
}

class SaleItem {
  final String productId;
  final String name;
  final String sku;
  final double unitPrice;
  final int quantity;
  final double lineTotal;
  SaleItem({
    required this.productId,
    required this.name,
    required this.sku,
    required this.unitPrice,
    required this.quantity,
    required this.lineTotal,
  });
  factory SaleItem.fromJson(Map<String, dynamic> j) => SaleItem(
        productId: j['product_id'],
        name: j['product_name'],
        sku: j['sku'],
        unitPrice: toD(j['unit_price']),
        quantity: (j['quantity'] as num).toInt(),
        lineTotal: toD(j['line_total']),
      );
}

class Sale {
  final String id;
  final String invoiceNo;
  final String? customerName;
  final String? customerPhone;
  final double subtotal;
  final double discount;
  final double taxRate;
  final double taxAmount;
  final double total;
  final String status;
  final String? notes;
  final String? cashier;
  final DateTime createdAt;
  final String paymentMethod;
  final double amountReceived;
  final double changeAmount;
  final List<SaleItem> items;

  Sale({
    required this.id,
    required this.invoiceNo,
    this.customerName,
    this.customerPhone,
    required this.subtotal,
    required this.discount,
    required this.taxRate,
    required this.taxAmount,
    required this.total,
    required this.status,
    this.notes,
    this.cashier,
    required this.createdAt,
    required this.paymentMethod,
    required this.amountReceived,
    required this.changeAmount,
    required this.items,
  });

  factory Sale.fromJson(Map<String, dynamic> j) {
    final pays = (j['payments'] as List?) ?? const [];
    final pay = pays.isNotEmpty ? pays.first as Map<String, dynamic> : null;
    final u = j['profiles'] as Map<String, dynamic>?;
    return Sale(
      id: j['id'],
      invoiceNo: j['invoice_no'],
      customerName: j['customer_name'],
      customerPhone: j['customer_phone'],
      subtotal: toD(j['subtotal']),
      discount: toD(j['discount']),
      taxRate: toD(j['tax_rate']),
      taxAmount: toD(j['tax_amount']),
      total: toD(j['total']),
      status: j['status'],
      notes: j['notes'],
      cashier: u?['full_name'] ?? u?['email'],
      createdAt: DateTime.parse(j['created_at']),
      paymentMethod: pay?['method'] ?? 'other',
      amountReceived: toD(pay?['amount_received']),
      changeAmount: toD(pay?['change_amount']),
      items: ((j['sale_items'] as List?) ?? const [])
          .map((e) => SaleItem.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class CartItem {
  final Product product;
  int quantity;
  CartItem(this.product, this.quantity);
  double get lineTotal => product.sellingPrice * quantity;
}

class AppSettings {
  final String businessName;
  final String currencySymbol;
  final double taxRate;
  AppSettings({required this.businessName, required this.currencySymbol, required this.taxRate});
  factory AppSettings.fromJson(Map<String, dynamic> j) => AppSettings(
        businessName: j['business_name'],
        currencySymbol: j['currency_symbol'],
        taxRate: toD(j['tax_rate']),
      );
}

class DashboardData {
  final int totalProducts;
  final int totalStock;
  final int lowStockCount;
  final int outOfStockCount;
  final double todaySales;
  final int todayCount;
  final double totalSales;
  final int totalCount;
  final List<Map<String, dynamic>> lowStock;
  final List<Map<String, dynamic>> bestSellers;
  final List<Map<String, dynamic>> recentSales;
  final List<Map<String, dynamic>> dailySales;

  DashboardData.fromJson(Map<String, dynamic> j)
      : totalProducts = (j['total_products'] as num).toInt(),
        totalStock = (j['total_stock'] as num).toInt(),
        lowStockCount = (j['low_stock_count'] as num).toInt(),
        outOfStockCount = (j['out_of_stock_count'] as num).toInt(),
        todaySales = toD(j['today_sales']),
        todayCount = (j['today_count'] as num).toInt(),
        totalSales = toD(j['total_sales']),
        totalCount = (j['total_count'] as num).toInt(),
        lowStock = List<Map<String, dynamic>>.from(j['low_stock'] ?? []),
        bestSellers = List<Map<String, dynamic>>.from(j['best_sellers'] ?? []),
        recentSales = List<Map<String, dynamic>>.from(j['recent_sales'] ?? []),
        dailySales = List<Map<String, dynamic>>.from(j['daily_sales'] ?? []);
}
