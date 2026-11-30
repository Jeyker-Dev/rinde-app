import 'package:ahorra_app/features/expenses/domain/default_categories.dart';
import 'package:flutter/material.dart';

const Map<int, int> _darkPaletteByLightArgb = {
  DefaultCategories.groceriesColorArgb: 0xFF818CF8,
  DefaultCategories.servicesColorArgb: 0xFFF472B6,
  DefaultCategories.healthColorArgb: 0xFFE879F9,
  DefaultCategories.transportColorArgb: 0xFFFB923C,
};

const Map<String, IconData> _iconsByCategoryId = {
  DefaultCategories.groceriesId: Icons.shopping_cart_outlined,
  DefaultCategories.servicesId: Icons.bolt_outlined,
  DefaultCategories.healthId: Icons.medical_services_outlined,
  DefaultCategories.transportId: Icons.directions_bus_outlined,
};

/// Returns the app color associated with [categoryId] for [brightness].
Color categoryColorFor(
  String categoryId, {
  Brightness brightness = Brightness.light,
}) {
  final lightArgb = DefaultCategories.colorArgbForCategory(categoryId);
  final argb = brightness == Brightness.dark
      ? (_darkPaletteByLightArgb[lightArgb] ?? lightArgb)
      : lightArgb;
  return Color(argb);
}

/// Returns the icon associated with [categoryId].
IconData categoryIconFor(String categoryId) =>
    _iconsByCategoryId[categoryId] ?? Icons.label_outline;
