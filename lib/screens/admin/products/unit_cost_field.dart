import 'package:flutter/material.dart';
import '../../../widgets/app_text_field.dart';

class UnitCostField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final bool loading;
  const UnitCostField({
    super.key,
    required this.controller,
    required this.label,
    this.loading = false,
  });

  static String? validate(String? input) {
    if (!RegExp(r'^\d{1,8}(?:\.\d{1,2})?$').hasMatch(input?.trim() ?? '')) {
      return 'Enter a cost from 0 to 99999999.99 (up to 2 decimals)';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) => AppTextField(
    controller: controller,
    label: label,
    readOnly: loading,
    hint: loading ? 'Loading cost?' : 'e.g. 125.50',
    prefixIcon: const Center(widthFactor: 1, child: Text('Rs.')),
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    validator: validate,
  );
}
