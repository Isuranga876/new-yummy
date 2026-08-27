import 'package:flutter/material.dart';
import '../../../models/product.dart';
import '../stock/add_stock_batch_screen.dart';

/// Legacy screen alias forwarded to AddStockBatchScreen.
class StockAdjustmentScreen extends StatelessWidget {
  final ProductModel product;

  const StockAdjustmentScreen({
    super.key,
    required this.product,
  });

  @override
  Widget build(BuildContext context) {
    return AddStockBatchScreen(preselectedProduct: product);
  }
}
