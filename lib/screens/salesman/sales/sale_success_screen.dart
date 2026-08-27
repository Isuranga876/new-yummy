import 'package:flutter/material.dart';
import '../../../utils/app_colors.dart';
import '../../../utils/app_spacing.dart';
import '../../../utils/app_text_styles.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_card.dart';
import 'bill_screen.dart';
import 'select_shop_screen.dart';

/// Success screen displayed after a sale transaction is atomically committed.
class SaleSuccessScreen extends StatelessWidget {
  final String saleId;

  const SaleSuccessScreen({super.key, required this.saleId});

  @override
  Widget build(BuildContext context) {
    final shortInvoiceId = saleId.length > 8 ? saleId.substring(0, 8).toUpperCase() : saleId;

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Spacer(),

              // Success Icon Circle
              Center(
                child: Container(
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  decoration: BoxDecoration(
                    color: AppColors.successLight,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: AppColors.success.withValues(alpha: 0.3),
                      width: 2,
                    ),
                  ),
                  child: const Icon(
                    Icons.check_circle_rounded,
                    color: AppColors.success,
                    size: 72,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),

              const Text(
                'Sale Recorded Successfully!',
                style: AppTextStyles.heading1,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Inventory has been deducted atomically via FIFO batch allocation.',
                style: AppTextStyles.bodySmall.copyWith(
                  color: AppColors.textMuted,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.xl),

              // Invoice Reference Card
              AppCard(
                child: Column(
                  children: [
                    Text(
                      'INVOICE REFERENCE',
                      style: AppTextStyles.caption.copyWith(
                        letterSpacing: 1.2,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textMuted,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      '#$shortInvoiceId',
                      style: AppTextStyles.heading2.copyWith(
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'Full ID: $saleId',
                      style: AppTextStyles.caption.copyWith(
                        color: AppColors.textMuted,
                        fontSize: 10,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),

              const Spacer(),

              // Action Buttons
              AppButton(
                text: 'View Official Bill / Invoice',
                icon: Icons.receipt_long_rounded,
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => BillScreen(saleId: saleId),
                    ),
                  );
                },
              ),
              const SizedBox(height: AppSpacing.md),

              AppButton(
                text: 'Make Another Sale',
                icon: Icons.add_shopping_cart_rounded,
                isOutlined: true,
                onPressed: () {
                  Navigator.pushReplacement(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const SelectShopScreen(),
                    ),
                  );
                },
              ),
              const SizedBox(height: AppSpacing.sm),

              TextButton(
                onPressed: () {
                  Navigator.popUntil(context, (route) => route.isFirst);
                },
                child: const Text('Back to Dashboard'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
