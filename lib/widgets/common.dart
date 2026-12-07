import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_utils.dart';
import '../providers/providers.dart';

/// Pushes a page while re-exposing the shell-level providers (routes are siblings of the shell).
Future<T?> pushPage<T>(BuildContext context, Widget page) {
  final session = context.read<SessionProvider>();
  final products = context.read<ProductProvider>();
  final inventory = context.read<InventoryProvider>();
  final cart = context.read<CartProvider>();
  final sales = context.read<SalesProvider>();
  return Navigator.of(context).push<T>(MaterialPageRoute(
    builder: (_) => MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: session),
        ChangeNotifierProvider.value(value: products),
        ChangeNotifierProvider.value(value: inventory),
        ChangeNotifierProvider.value(value: cart),
        ChangeNotifierProvider.value(value: sales),
      ],
      child: page,
    ),
  ));
}

class AppCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  const AppCard({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

class PageTitle extends StatelessWidget {
  final String title;
  final String? subtitle;
  final List<Widget> actions;
  const PageTitle({super.key, required this.title, this.subtitle, this.actions = const []});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title,
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: AppColors.navy)),
            if (subtitle != null)
              Text(subtitle!, style: const TextStyle(color: Colors.blueGrey, fontSize: 13)),
          ]),
        ),
        Wrap(spacing: 8, children: actions),
      ],
    );
  }
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;
  const EmptyState({super.key, required this.icon, required this.title, this.message, this.action});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 56, color: Colors.blueGrey.shade200),
          const SizedBox(height: 12),
          Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          if (message != null) ...[
            const SizedBox(height: 6),
            Text(message!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.grey)),
          ],
          if (action != null) ...[const SizedBox(height: 16), action!],
        ]),
      ),
    );
  }
}

class ErrorState extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const ErrorState({super.key, required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) => EmptyState(
        icon: Icons.error_outline,
        title: 'Something went wrong',
        message: message,
        action: OutlinedButton.icon(onPressed: onRetry, icon: const Icon(Icons.refresh), label: const Text('Retry')),
      );
}

class StatusChip extends StatelessWidget {
  final String label;
  final Color color;
  const StatusChip(this.label, this.color, {super.key});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
        child: Text(label, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600)),
      );
}

class ProductImage extends StatelessWidget {
  final String? url;
  final double size;
  final double radius;
  const ProductImage({super.key, this.url, this.size = 56, this.radius = 12});

  @override
  Widget build(BuildContext context) {
    final placeholder = Container(
      width: size,
      height: size,
      color: const Color(0xFFE8EEF9),
      child: Icon(Icons.inventory_2_outlined, color: Colors.blueGrey.shade300, size: size * 0.45),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: url == null || url!.isEmpty
          ? placeholder
          : Image.network(url!, width: size, height: size, fit: BoxFit.cover,
              errorBuilder: (_, _, _) => placeholder,
              loadingBuilder: (c, child, p) => p == null ? child : placeholder),
    );
  }
}

class StockBadge extends StatelessWidget {
  final int stock;
  final int low;
  const StockBadge({super.key, required this.stock, required this.low});

  @override
  Widget build(BuildContext context) {
    if (stock <= 0) return const StatusChip('Out of stock', AppColors.danger);
    if (stock <= low) return StatusChip('Low: $stock', AppColors.warning);
    return StatusChip('$stock in stock', AppColors.success);
  }
}

InputDecoration fieldDecoration(String label, {IconData? icon, String? hint, String? prefix}) => InputDecoration(
      labelText: label,
      hintText: hint,
      prefixText: prefix,
      prefixIcon: icon == null ? null : Icon(icon, size: 20),
      filled: true,
      fillColor: Colors.white,
      isDense: true,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    );
