import 'dart:math';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AppColors {
  static const primary = Color(0xFF2563EB);
  static const navy = Color(0xFF172554);
  static const background = Color(0xFFF4F7FC);
  static const success = Color(0xFF16A34A);
  static const warning = Color(0xFFEA580C);
  static const danger = Color(0xFFDC2626);
  static const violet = Color(0xFF7C3AED);
  static const cyan = Color(0xFF0891B2);
}

class Fmt {
  /// Updated from the settings table once loaded.
  static String symbol = '৳';
  static final _num = NumberFormat('#,##0.00');
  static final _int = NumberFormat('#,##0');

  static String money(num v) => '$symbol${_num.format(v)}';

  /// The default PDF fonts cannot draw characters like ৳, so use a safe label.
  static String pdfMoney(num v) {
    final ascii = symbol.codeUnits.every((c) => c < 256);
    return '${ascii ? symbol : 'Tk '}${_num.format(v)}';
  }

  static String integer(num v) => _int.format(v);
  static String date(DateTime d) => DateFormat('dd MMM yyyy').format(d.toLocal());
  static String dateTime(DateTime d) =>
      DateFormat('dd MMM yyyy, hh:mm a').format(d.toLocal());
  static String paymentLabel(String m) => switch (m) {
        'cash' => 'Cash',
        'card' => 'Card',
        'mobile_banking' => 'Mobile Banking',
        _ => 'Other',
      };
}

class Responsive {
  static bool isDesktop(BuildContext c) => MediaQuery.sizeOf(c).width >= 1000;
  static bool isTablet(BuildContext c) {
    final w = MediaQuery.sizeOf(c).width;
    return w >= 600 && w < 1000;
  }

  static bool isMobile(BuildContext c) => MediaQuery.sizeOf(c).width < 600;
}

String friendlyError(Object e) {
  if (e is PostgrestException) {
    final msg = e.message;
    if (e.code == '23505') {
      if (msg.contains('products_sku_uq')) return 'This SKU is already used by another product.';
      if (msg.contains('products_barcode_uq')) return 'This barcode is already used by another product.';
      if (msg.contains('categories_name_uq')) return 'A category with this name already exists.';
      return 'This record already exists.';
    }
    if (e.code == '42501') return 'You do not have permission to do this.';
    if (e.code == '42P01') {
      return 'Database tables are missing. Run supabase/migrations/001_erp_core.sql in the Supabase SQL Editor.';
    }
    return msg;
  }
  if (e is AuthException) return e.message;
  final s = e.toString();
  return s.startsWith('Exception: ') ? s.substring(11) : s;
}

void showSuccess(BuildContext context, String message) => _toast(context, message, AppColors.success, Icons.check_circle);
void showError(BuildContext context, String message) => _toast(context, message, AppColors.danger, Icons.error_outline);

void _toast(BuildContext context, String message, Color color, IconData icon) {
  final m = ScaffoldMessenger.of(context);
  m.hideCurrentSnackBar();
  m.showSnackBar(SnackBar(
    behavior: SnackBarBehavior.floating,
    backgroundColor: color,
    content: Row(children: [
      Icon(icon, color: Colors.white, size: 20),
      const SizedBox(width: 10),
      Expanded(child: Text(message)),
    ]),
  ));
}

Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Confirm',
  bool danger = false,
}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(
          style: danger ? FilledButton.styleFrom(backgroundColor: AppColors.danger) : null,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return r ?? false;
}

String newUuid() {
  final r = Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  String h(int i) => b[i].toRadixString(16).padLeft(2, '0');
  return '${h(0)}${h(1)}${h(2)}${h(3)}-${h(4)}${h(5)}-${h(6)}${h(7)}-${h(8)}${h(9)}-${h(10)}${h(11)}${h(12)}${h(13)}${h(14)}${h(15)}';
}

double toD(dynamic v) => v == null ? 0 : (v as num).toDouble();
