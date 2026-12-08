import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// A saved column-mapping preset for CSV imports.
class CsvMappingPreset {
  /// Display name (e.g., "HDFC CSV Export", "SBI Statement", "My Custom Mapping").
  final String name;

  /// Unique key for storage.
  final String key;

  /// Column index for Date (0-based).
  final int dateColumn;

  /// Column index for Type/Kind (Expense/Income/Transfer).
  final int? typeColumn;

  /// Column index for DR/CR indicator (Debit/Credit, DR/CR).
  final int? drCrColumn;

  /// Column index for Amount.
  final int amountColumn;

  /// Column index for Account name.
  final int accountColumn;

  /// Optional column index for Category.
  final int? categoryColumn;

  /// Optional column index for To Account (for transfers).
  final int? toAccountColumn;

  /// Optional column index for Note/Description.
  final int? noteColumn;

  /// Optional column index for Merchant/Payee.
  final int? merchantColumn;

  /// Date format string (e.g., "yyyy-MM-dd", "dd/MM/yyyy", "dd-MM-yy").
  final String dateFormat;

  /// Whether the CSV has a header row.
  final bool hasHeader;

  /// Whether this is a built-in preset (cannot be deleted).
  final bool builtIn;

  /// When this preset was created (epoch millis).
  final int createdAt;

  const CsvMappingPreset({
    required this.name,
    required this.key,
    required this.dateColumn,
    this.typeColumn,
    this.drCrColumn,
    required this.amountColumn,
    required this.accountColumn,
    this.categoryColumn,
    this.toAccountColumn,
    this.noteColumn,
    this.merchantColumn,
    required this.dateFormat,
    this.hasHeader = true,
    this.builtIn = false,
    required this.createdAt,
  });

  Map<String, Object?> toJson() => {
        'name': name,
        'key': key,
        'dateColumn': dateColumn,
        'typeColumn': typeColumn,
        'drCrColumn': drCrColumn,
        'amountColumn': amountColumn,
        'accountColumn': accountColumn,
        'categoryColumn': categoryColumn,
        'toAccountColumn': toAccountColumn,
        'noteColumn': noteColumn,
        'merchantColumn': merchantColumn,
        'dateFormat': dateFormat,
        'hasHeader': hasHeader,
        'builtIn': builtIn,
        'createdAt': createdAt,
      };

  static CsvMappingPreset fromJson(Map<String, dynamic> json) => CsvMappingPreset(
        name: json['name'] as String,
        key: json['key'] as String,
        dateColumn: json['dateColumn'] as int,
        typeColumn: json['typeColumn'] as int?,
        drCrColumn: json['drCrColumn'] as int?,
        amountColumn: json['amountColumn'] as int,
        accountColumn: json['accountColumn'] as int,
        categoryColumn: json['categoryColumn'] as int?,
        toAccountColumn: json['toAccountColumn'] as int?,
        noteColumn: json['noteColumn'] as int?,
        merchantColumn: json['merchantColumn'] as int?,
        dateFormat: json['dateFormat'] as String,
        hasHeader: json['hasHeader'] as bool? ?? true,
        builtIn: json['builtIn'] as bool? ?? false,
        createdAt: json['createdAt'] as int,
      );
}

/// Device-local store for CSV mapping presets.
class CsvMappingPresetStore {
  static const _key = 'csv_mapping_presets_v1';

  final SharedPreferences sp;

  CsvMappingPresetStore(this.sp);

  /// Built-in presets for common bank CSV exports.
  static List<CsvMappingPreset> get builtInPresets => [
        CsvMappingPreset(
          name: 'App Export (Standard)',
          key: 'app_standard',
          dateColumn: 0,
          typeColumn: 1,
          categoryColumn: 2,
          accountColumn: 3,
          toAccountColumn: 4,
          amountColumn: 5,
          noteColumn: 7,
          merchantColumn: 8,
          dateFormat: 'yyyy-MM-dd',
          hasHeader: true,
          builtIn: true,
          createdAt: 0,
        ),
        CsvMappingPreset(
          name: 'HDFC Bank Statement',
          key: 'hdfc',
          dateColumn: 0,
          typeColumn: 1,
          amountColumn: 2,
          accountColumn: 3,
          noteColumn: 4,
          merchantColumn: 5,
          dateFormat: 'dd/MM/yyyy',
          hasHeader: true,
          builtIn: true,
          createdAt: 0,
        ),
        CsvMappingPreset(
          name: 'ICICI Bank Statement',
          key: 'icici',
          dateColumn: 0,
          typeColumn: 1,
          amountColumn: 2,
          accountColumn: 3,
          noteColumn: 4,
          merchantColumn: 5,
          dateFormat: 'dd/MM/yyyy',
          hasHeader: true,
          builtIn: true,
          createdAt: 0,
        ),
        CsvMappingPreset(
          name: 'SBI Statement',
          key: 'sbi',
          dateColumn: 0,
          typeColumn: 1,
          amountColumn: 2,
          accountColumn: 3,
          noteColumn: 4,
          dateFormat: 'dd/MM/yyyy',
          hasHeader: true,
          builtIn: true,
          createdAt: 0,
        ),
        CsvMappingPreset(
          name: 'Axis Bank Statement',
          key: 'axis',
          dateColumn: 0,
          typeColumn: 1,
          amountColumn: 2,
          accountColumn: 3,
          noteColumn: 4,
          dateFormat: 'dd-MM-yyyy',
          hasHeader: true,
          builtIn: true,
          createdAt: 0,
        ),
        CsvMappingPreset(
          name: 'Kotak Bank Statement',
          key: 'kotak',
          dateColumn: 0,
          typeColumn: 1,
          amountColumn: 2,
          accountColumn: 3,
          noteColumn: 4,
          dateFormat: 'dd/MM/yyyy',
          hasHeader: true,
          builtIn: true,
          createdAt: 0,
        ),
        CsvMappingPreset(
          name: 'Generic Bank CSV (Date, Type, Amount, Account)',
          key: 'generic',
          dateColumn: 0,
          typeColumn: 1,
          amountColumn: 2,
          accountColumn: 3,
          dateFormat: 'yyyy-MM-dd',
          hasHeader: true,
          builtIn: true,
          createdAt: 0,
        ),
      ];

  /// All presets (built-in + custom), with custom presets first (newest first).
  List<CsvMappingPreset> read() {
    final raw = sp.getString(_key);
    final custom = <CsvMappingPreset>[];
    if (raw != null && raw.isNotEmpty) {
      Object? decoded;
      try {
        decoded = jsonDecode(raw);
      } on FormatException {
        // Ignore corrupt data
      }
      if (decoded is List) {
        for (final item in decoded) {
          if (item is Map<String, dynamic>) {
            final preset = CsvMappingPreset.fromJson(item);
            if (!preset.builtIn) custom.add(preset);
          }
        }
      }
    }
    // Custom first (newest first), then built-in
    custom.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return [...custom, ...builtInPresets];
  }

  /// Get a preset by key.
  CsvMappingPreset? getByKey(String key) {
    for (final preset in read()) {
      if (preset.key == key) return preset;
    }
    return null;
  }

  /// Add or update a custom preset.
  Future<void> save(CsvMappingPreset preset) async {
    if (preset.builtIn) return; // Don't save built-in presets
    final list = [...read()];
    list.removeWhere((p) => p.key == preset.key && !p.builtIn);
    list.insert(0, preset);
    await sp.setString(_key, jsonEncode([for (final p in list) p.toJson()]));
  }

  /// Delete a custom preset.
  Future<void> delete(String key) async {
    final list = [...read()];
    list.removeWhere((p) => p.key == key && !p.builtIn);
    if (list.where((p) => !p.builtIn).isEmpty) {
      await sp.remove(_key);
    } else {
      await sp.setString(_key, jsonEncode([for (final p in list) p.toJson()]));
    }
  }

  /// Clear all custom presets.
  Future<void> clear() => sp.remove(_key);
}
