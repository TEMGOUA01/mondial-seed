import 'package:flutter/material.dart';
import 'colors.dart';

class AppStyles {
  // Border radius values
  static const BorderRadius smallRadius = BorderRadius.all(Radius.circular(12));
  static const BorderRadius mediumRadius = BorderRadius.all(
    Radius.circular(16),
  );
  static const BorderRadius largeRadius = BorderRadius.all(Radius.circular(20));

  // Glassmorphism decoration
  static BoxDecoration glassDecoration = BoxDecoration(
    color: AppColors.glassWhite.withValues(alpha: 0.8),
    borderRadius: mediumRadius,
    border: Border.all(color: AppColors.glassBorderColor, width: 1),
    boxShadow: [
      BoxShadow(
        color: Colors.black.withValues(alpha: 0.05),
        blurRadius: 10,
        offset: const Offset(0, 4),
      ),
    ],
  );

  // Text styles
  static const TextStyle headerTitle = TextStyle(
    fontSize: 24,
    fontWeight: FontWeight.bold,
    color: AppColors.darkText,
  );

  static const TextStyle sectionTitle = TextStyle(
    fontSize: 18,
    fontWeight: FontWeight.w600,
    color: AppColors.darkText,
  );

  static const TextStyle bodyText = TextStyle(
    fontSize: 16,
    color: AppColors.darkText,
  );

  static const TextStyle buttonText = TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w600,
    color: Colors.white,
  );
}
