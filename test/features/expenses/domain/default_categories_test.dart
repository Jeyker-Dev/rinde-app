import 'package:ahorra_app/features/expenses/domain/default_categories.dart';
import 'package:ahorra_app/features/expenses/presentation/category_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'exposes the four default categories with their fixed ids and colors',
    () {
      expect(DefaultCategories.all.map((c) => (c.name, c.id, c.colorArgb)), [
        ('Groceries', '519e1893-5cfc-52e3-b317-e34c63a22523', 0xFF4F46E5),
        ('Services', 'e0bb0187-1157-5d75-99e8-6188a3ce2fc4', 0xFFBE185D),
        ('Health', '13f1192c-8461-50d6-85b7-6f2ad85ecd76', 0xFFA21CAF),
        ('Transport', '35d4a4f5-413f-50e6-8c7d-2a265d15d660', 0xFFC2410C),
      ]);

      expect(
        categoryColorFor(DefaultCategories.groceriesId),
        const Color(0xFF4F46E5),
      );
      expect(
        categoryColorFor(DefaultCategories.servicesId),
        const Color(0xFFBE185D),
      );
      expect(
        categoryColorFor(DefaultCategories.healthId),
        const Color(0xFFA21CAF),
      );
      expect(
        categoryColorFor(DefaultCategories.transportId),
        const Color(0xFFC2410C),
      );
    },
  );

  test(
    'picks a deterministic color from the same palette for custom category ids',
    () {
      final palette = DefaultCategories.paletteArgb.map(Color.new).toSet();
      const customId = '9c3a5c7e-1a92-4e4e-9b1f-1234567890ab';

      final first = categoryColorFor(customId);
      final second = categoryColorFor(customId);

      expect(palette, contains(first));
      expect(second, first);
    },
  );
}
