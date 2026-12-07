import 'package:flutter_test/flutter_test.dart';
import 'package:nhs_erp/models/models.dart';
import 'package:nhs_erp/providers/providers.dart';

Product product({String id = 'p1', double price = 100, int stock = 5, String status = 'active'}) => Product(
      id: id,
      name: 'Item $id',
      sku: 'SKU-$id',
      purchasePrice: 50,
      sellingPrice: price,
      currentStock: stock,
      lowStockLevel: 2,
      status: status,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

void main() {
  group('CartProvider', () {
    test('totals: subtotal, discount, tax and grand total', () {
      final c = CartProvider()..taxRate = 10;
      c.add(product(price: 100));
      c.add(product(price: 100));
      c.add(product(id: 'p2', price: 50));
      c.update(discount: 25);
      expect(c.subtotal, 250);
      expect(c.taxAmount, 22.5); // (250-25) * 10%
      expect(c.total, 247.5);
    });

    test('cannot exceed available stock', () {
      final c = CartProvider();
      final p = product(stock: 2);
      expect(c.add(p), isNull);
      expect(c.add(p), isNull);
      expect(c.add(p), isNotNull);
      expect(c.qtyOf('p1'), 2);
    });

    test('rejects out-of-stock and inactive products', () {
      final c = CartProvider();
      expect(c.add(product(stock: 0)), isNotNull);
      expect(c.add(product(status: 'inactive')), isNotNull);
      expect(c.isEmpty, isTrue);
    });

    test('cash payment validation and change', () {
      final c = CartProvider();
      c.add(product(price: 80));
      c.update(method: 'cash', cashReceived: 50);
      expect(c.paymentOk, isFalse);
      c.update(cashReceived: 100);
      expect(c.paymentOk, isTrue);
      expect(c.change, 20);
      c.update(method: 'card');
      expect(c.paymentOk, isTrue);
    });

    test('discount is capped at subtotal', () {
      final c = CartProvider();
      c.add(product(price: 40));
      c.update(discount: 999);
      expect(c.total, 0);
    });
  });
}
