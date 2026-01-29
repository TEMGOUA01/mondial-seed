class SafeCast {
  static double toDoubleDefault(dynamic value, [double defaultValue = 0.0]) {
    if (value is num) {
      return value.toDouble();
    } else if (value is String) {
      return double.tryParse(value) ?? defaultValue;
    }
    return defaultValue;
  }

  static int toIntDefault(dynamic value, [int defaultValue = 0]) {
    if (value is num) {
      return value.toInt();
    } else if (value is String) {
      return int.tryParse(value) ?? defaultValue;
    }
    return defaultValue;
  }

  static bool toBoolDefault(dynamic value, [bool defaultValue = false]) {
    if (value is bool) {
      return value;
    } else if (value is String) {
      return value.toLowerCase() == 'true';
    }
    return defaultValue;
  }

  static String toStringDefault(dynamic value, [String defaultValue = '']) {
    if (value != null) {
      return value.toString();
    }
    return defaultValue;
  }

  static String? toStringValue(dynamic value) {
    if (value == null) return null;
    if (value is String) return value;
    return value.toString();
  }
}
