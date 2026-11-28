import 'dart:ui';

import 'package:ahorra_app/features/expenses/domain/default_categories.dart';

/// Returns the app color associated with [categoryId].
Color categoryColorFor(String categoryId) =>
    Color(DefaultCategories.colorArgbForCategory(categoryId));
