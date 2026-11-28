/// Specification for one of the app-seeded default expense categories.
class DefaultCategorySpec {
  const DefaultCategorySpec({
    required this.id,
    required this.name,
    required this.colorArgb,
  });

  final String id;
  final String name;
  final int colorArgb;
}

/// Fixed default expense categories seeded locally and synced to the API (S7).
abstract final class DefaultCategories {
  static const groceriesId = '519e1893-5cfc-52e3-b317-e34c63a22523';
  static const servicesId = 'e0bb0187-1157-5d75-99e8-6188a3ce2fc4';
  static const healthId = '13f1192c-8461-50d6-85b7-6f2ad85ecd76';
  static const transportId = '35d4a4f5-413f-50e6-8c7d-2a265d15d660';

  static const groceriesColorArgb = 0xFF4F46E5;
  static const servicesColorArgb = 0xFFBE185D;
  static const healthColorArgb = 0xFFA21CAF;
  static const transportColorArgb = 0xFFC2410C;

  static const List<DefaultCategorySpec> all = [
    DefaultCategorySpec(
      id: groceriesId,
      name: 'Groceries',
      colorArgb: groceriesColorArgb,
    ),
    DefaultCategorySpec(
      id: servicesId,
      name: 'Services',
      colorArgb: servicesColorArgb,
    ),
    DefaultCategorySpec(
      id: healthId,
      name: 'Health',
      colorArgb: healthColorArgb,
    ),
    DefaultCategorySpec(
      id: transportId,
      name: 'Transport',
      colorArgb: transportColorArgb,
    ),
  ];

  static const List<int> paletteArgb = [
    groceriesColorArgb,
    servicesColorArgb,
    healthColorArgb,
    transportColorArgb,
  ];

  static const Map<String, int> _fixedColorsById = {
    groceriesId: groceriesColorArgb,
    servicesId: servicesColorArgb,
    healthId: healthColorArgb,
    transportId: transportColorArgb,
  };

  /// Returns the fixed ARGB color for a seeded category id, or a deterministic
  /// color from [paletteArgb] for any other category id.
  static int colorArgbForCategory(String categoryId) {
    final fixed = _fixedColorsById[categoryId];
    if (fixed != null) return fixed;
    return paletteArgb[_fnv1a32(categoryId) % paletteArgb.length];
  }

  static int _fnv1a32(String input) {
    var hash = _fnvOffsetBasis32;
    for (final unit in input.codeUnits) {
      hash ^= unit;
      hash = (hash * _fnvPrime32) & _uint32Mask;
    }
    return hash;
  }
}

const _fnvOffsetBasis32 = 0x811c9dc5;
const _fnvPrime32 = 0x01000193;
const _uint32Mask = 0xffffffff;
