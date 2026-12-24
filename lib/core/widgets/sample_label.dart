import 'package:flutter/material.dart';

import '../../services/sample_mc_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// Says that a certificate is only a sample.
class SampleLabel extends StatelessWidget {
  const SampleLabel({super.key});

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(bottom: 16),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: AppColors.dangerSoft,
      borderRadius: BorderRadius.circular(cornerRadius),
    ),
    child: const Text(
      sampleNotice,
      textAlign: TextAlign.center,
      style: TextStyle(
        fontWeight: FontWeight.w700,
        color: AppColors.onDangerSoft,
      ),
    ),
  );
}
