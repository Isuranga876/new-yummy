import 'package:flutter/material.dart';
import '../models/product.dart';
import '../utils/app_colors.dart';
import '../utils/app_spacing.dart';
import '../utils/app_text_styles.dart';
import 'app_card.dart';

/// Reusable card displaying product catalog details (SKU definition)
/// with Edit, Activate/Deactivate, and Safe Delete management actions.
class ProductCard extends StatelessWidget {
  final ProductModel product;
  final VoidCallback onEdit;
  final VoidCallback onToggleStatus;
  final VoidCallback onDelete;
  final VoidCallback? onTap;

  const ProductCard({
    super.key,
    required this.product,
    required this.onEdit,
    required this.onToggleStatus,
    required this.onDelete,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final displayCode = product.productCode.isNotEmpty
        ? product.productCode
        : product.id.substring(0, 8).toUpperCase();

    return AppCard(
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: Product Name, Pack Size & Active Status Badge
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${product.name} ${product.packSize}',
                      style: AppTextStyles.heading3.copyWith(
                        color: product.isActive ? AppColors.textPrimary : AppColors.textMuted,
                        decoration: product.isActive ? null : TextDecoration.lineThrough,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Product ID: $displayCode',
                      style: AppTextStyles.caption.copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              // Active / Inactive Badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: product.isActive ? AppColors.successLight : AppColors.disabledBackground,
                  borderRadius: AppRadius.radiusSm,
                ),
                child: Text(
                  product.isActive ? 'Active' : 'Inactive',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: product.isActive ? AppColors.success : AppColors.disabledText,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: AppSpacing.mdSm),

          // Price Display
          Text(
            'Price: ${product.formattedPrice}',
            style: AppTextStyles.heading2.copyWith(
              color: AppColors.primaryDark,
              fontSize: 17,
            ),
          ),

          const Divider(height: AppSpacing.lg),

          // Action Buttons: [Edit] [Deactivate/Activate] [Delete]
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              // Edit Action
              TextButton.icon(
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: const Text('Edit'),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.textSecondary,
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: onEdit,
              ),

              const SizedBox(width: 4),

              // Deactivate / Activate Action
              TextButton.icon(
                icon: Icon(
                  product.isActive ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                  size: 16,
                ),
                label: Text(product.isActive ? 'Deactivate' : 'Activate'),
                style: TextButton.styleFrom(
                  foregroundColor: product.isActive ? AppColors.warning : AppColors.success,
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: onToggleStatus,
              ),

              const SizedBox(width: 4),

              // Delete Action
              TextButton.icon(
                icon: const Icon(Icons.delete_outline_rounded, size: 16),
                label: const Text('Delete'),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.error,
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: onDelete,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
