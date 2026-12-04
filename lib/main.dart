import 'package:flutter/material.dart';
import 'package:stock_sales_management_system/app/app.dart';

void main() {
  runApp(const MainApp());
}

/// Application entry widget kept zero-argument `const` constructible.
class MainApp extends StatelessWidget {
  const MainApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const StockSalesApp();
  }
}
