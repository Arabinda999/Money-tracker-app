import 'dart:convert';

import 'package:csv/csv.dart';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/category_presets.dart';
import '../../core/formatting/app_date.dart';
import '../../data/db/app_database.dart';
import '../../data/db/db.dart';
import '../../domain/models/enums.dart';
import 'csv_mapping_presets.dart';
import 'import_safety.dart';

class CsvImportException implements Exception {
  final String message;

  /// Stable identifier the UI can use to show a localized message.
  final String? code;
  const CsvImportException(this.message, {this.code});
  @override
  String toString() => message;
}

/// One resolvable transaction parsed from the CSV.
class CsvImportRow {
  final TxKind kind;
  final int amountMinor;
  final int accountId;
  final int? toAccountId;
  final CategoryKind? categoryKind;
  final String? categoryName;
  final String dateKey;
  final String? note;
  final String? merchant;
  final bool kindInferred; // true if kind was inferred from amount sign

  const CsvImportRow({
    required this.kind,
    required this.amountMinor,
    required this.accountId,
    required this.dateKey,
    this.toAccountId,
    this.categoryKind,
    this.categoryName,
    this.note,
    this.merchant,
    this.kindInferred = false,
  });
}

/// A dry-run of an import: what will be inserted, skipped or created.
class CsvImportPlan {
  final List<CsvImportRow> rows;
  final int totalRows;
  final int duplicateCount;
  final int errorCount;
  final List<String> errorSamples;
  final List<String> newCategories;

  /// Account display name -> rows that fell back to it.
  final Map<String, int> fallbackAccounts;

  const CsvImportPlan({
    required this.rows,
    required this.totalRows,
    required this.duplicateCount,
    required this.errorCount,
    required this.errorSamples,
    required this.newCategories,
    required this.fallbackAccounts,
  });

  int get importCount => rows.length;
  bool get canImport => rows.isNotEmpty;
}

class CsvImportResult {
  final int imported;
  final int skippedDuplicates;
  final int createdCategories;
  final int failedRows;

  /// Ids created by this run, used by [CsvImportService.undo].
  final List<int> importedIds;
  final List<int> createdCategoryIds;

  const CsvImportResult({
    required this.imported,
    required this.skippedDuplicates,
    required this.createdCategories,
    required this.failedRows,
    this.importedIds = const [],
    this.createdCategoryIds = const [],
  });
}

class CsvImportService {
  final AppDatabase db;

  /// Called once before rows are inserted (writes a pre-import snapshot).
  final Future<void> Function()? beforeImport;

  CsvImportService(this.db, {this.beforeImport});

  Future<CsvImportPlan> prepare(
    String source, {
    bool skipDuplicates = true,
    CsvMappingPreset? preset,
  }) async {
    final text = source.startsWith('\uFEFF') ? source.substring(1) : source;
    final List<List<dynamic>> csvRows;
    try {
      csvRows = decodeRows(text);
    } catch (_) {
      throw const CsvImportException(
        'This file could not be read as CSV. Export a statement from the '
        'app and try that file.',
        code: 'csvInvalid',
      );
    }
    if (csvRows.isEmpty) {
      throw const CsvImportException(
        'The CSV file is empty.',
        code: 'csvEmpty',
      );
    }

    // Use preset column indices if provided, otherwise auto-detect from header
    int? dateCol;
    int? typeCol;
    int? drCrCol; // DR/CR indicator column
    int? debitCol; // separate debit/withdrawal amount column
    int? creditCol; // separate credit/deposit amount column
    int? accountCol;
    int? amountCol;
    int? categoryCol;
    int? toAccountCol;
    int? noteCol;
    int? merchantCol;

    if (preset != null) {
      dateCol = preset.dateColumn;
      typeCol = preset.typeColumn;
      drCrCol = preset.drCrColumn;
      amountCol = preset.amountColumn;
      // Presets describe a single amount column; separate debit/credit columns
      // are only auto-detected.
      accountCol = preset.accountColumn;
      categoryCol = preset.categoryColumn;
      toAccountCol = preset.toAccountColumn;
      noteCol = preset.noteColumn;
      merchantCol = preset.merchantColumn;
    } else {
      final header = csvRows.first.map(_headerKey).toList();
      int? column(List<String> aliases) {
        for (final alias in aliases) {
          final at = header.indexOf(alias);
          if (at >= 0) return at;
        }
        return null;
      }

      dateCol = column(['date']);
      typeCol = column(['type', 'kind']);
      drCrCol = column([
        'dr/cr',
        'dr cr',
        'drcr',
        'dr',
        'cr',
        'debit/credit',
        'debit credit',
        'txn type',
        'transaction type',
      ]);
      accountCol = column(['account', 'from account']);
      amountCol = column(['amount inr', 'amount', 'transaction amount']);
      debitCol = column([
        'debit amount',
        'debit amt',
        'withdrawal amount',
        'withdrawal amt',
        'withdrawal',
        'withdrawals',
        'debit',
      ]);
      creditCol = column([
        'credit amount',
        'credit amt',
        'deposit amount',
        'deposit amt',
        'deposit',
        'deposits',
        'credit',
      ]);
      // Only treat debit/credit as amount columns when both exist. A lone
      // "Debit" column is usually a DR/CR indicator, not an amount.
      if (debitCol == null || creditCol == null || debitCol == creditCol) {
        debitCol = null;
        creditCol = null;
      }

      // The type can come from a Type column, a DR/CR indicator, separate
      // debit/credit columns, or the sign of the amount. Only the date,
      // account and some amount source are structurally required.
      final hasAmount =
          amountCol != null || debitCol != null || creditCol != null;
      if (dateCol == null || accountCol == null || !hasAmount) {
        throw const CsvImportException(
          'This CSV needs Date, Account and an Amount column. Use the app\'s '
          'own CSV export, a preset, or map the columns yourself.',
          code: 'csvMissingColumns',
        );
      }
      categoryCol = column(['category']);
      toAccountCol = column(['to account']);
      noteCol = column([
        'note',
        'notes',
        'narration',
        'description',
        'particulars',
        'remarks',
        'details',
      ]);
      merchantCol = column(['merchant', 'payee']);
    }

    final accounts =
        await (db.select(db.accounts)..orderBy([
              (a) => OrderingTerm.asc(a.sortOrder),
              (a) => OrderingTerm.asc(a.id),
            ]))
            .get();
    if (accounts.isEmpty) {
      throw const CsvImportException(
        'Create at least one account before importing transactions.',
        code: 'csvNoAccounts',
      );
    }
    final fallbackAccount = accounts.firstWhere(
      (a) => !a.isArchived,
      orElse: () => accounts.first,
    );
    final accountsByName = <String, Account>{
      for (final a in accounts) a.name.trim().toLowerCase(): a,
    };

    final categories = await db.select(db.categories).get();
    final categoryIds = <String, int>{
      for (final c in categories)
        '${c.kind.index}\u0001${c.name.trim().toLowerCase()}': c.id,
    };
    final categoryNamesById = <int, String>{
      for (final c in categories) c.id: c.name.trim().toLowerCase(),
    };

    // Pre-load signatures so a second import of the same statement is safe.
    final existing = await db.select(db.transactions).get();
    final signatures = <String>{
      for (final t in existing)
        _signature(
          dateKey: t.dateKey,
          kind: t.kind,
          amountMinor: t.amountMinor,
          accountId: t.accountId,
          toAccountId: t.toAccountId,
          categoryName: t.categoryId == null
              ? ''
              : (categoryNamesById[t.categoryId] ?? ''),
          note: t.note ?? '',
          merchant: t.merchant ?? '',
        ),
    };

    final rows = <CsvImportRow>[];
    final newCategoryKeys = <String, (CategoryKind, String)>{};
    final fallbacks = <String, int>{};
    final errors = <String>[];
    var errorCount = 0;
    var duplicates = 0;
    var totalRows = 0;

    void addError(int line, String reason) {
      errorCount++;
      if (errors.length < 12) errors.add('Row $line: $reason');
    }

    // Presets with a header (and the default auto-detect path) start at row 1;
    // header-less presets treat the first row as data.
    final startRow = (preset?.hasHeader ?? true) ? 1 : 0;

    for (var i = startRow; i < csvRows.length; i++) {
      final raw = csvRows[i];
      if (raw.every((v) => v == null || v.toString().trim().isEmpty)) {
        continue;
      }
      totalRows++;
      final line = i + 1;

      final dateFormat = preset?.dateFormat ?? 'yyyy-MM-dd';
      final date = _parseDate(_cell(raw, dateCol), format: dateFormat);
      if (date == null) {
        addError(line, 'invalid date (use $dateFormat)');
        continue;
      }
      final typeRaw = _cell(raw, typeCol);
      var kind = _parseKind(typeRaw);
      final drCrRaw = _cell(raw, drCrCol);

      // Separate debit/credit amount columns are unambiguous and take priority
      // over a single signed amount column.
      int? amountMinor;
      TxKind? amountKind;
      if (debitCol != null || creditCol != null) {
        final debit = _parseAmount(_cell(raw, debitCol));
        final credit = _parseAmount(_cell(raw, creditCol));
        if (debit != null && credit != null) {
          addError(line, 'both debit and credit amounts are filled in');
          continue;
        }
        if (debit != null) {
          amountMinor = debit;
          amountKind = TxKind.expense;
        } else if (credit != null) {
          amountMinor = credit;
          amountKind = TxKind.income;
        }
      }
      if (amountMinor == null) {
        final amountRaw = _cell(raw, amountCol);
        amountMinor = _parseAmount(amountRaw);
        if (amountMinor != null) {
          amountKind = _inferKindFromAmount(amountRaw, drCrRaw);
        }
      }
      if (amountMinor == null) {
        addError(line, 'invalid amount');
        continue;
      }

      if (kind == null) {
        if (typeRaw.trim().isNotEmpty) {
          // A Type column has a value but it is unrecognized.
          addError(line, 'unknown type (use Expense, Income or Transfer)');
          continue;
        }
        kind = _kindFromIndicator(drCrRaw) ?? amountKind;
        if (kind == null) {
          addError(
            line,
            'cannot tell debit from credit (add a Type or DR/CR column)',
          );
          continue;
        }
      }

      final accountName = _cell(raw, accountCol).trim();
      var account = accountsByName[accountName.toLowerCase()];
      if (account == null) {
        account = fallbackAccount;
        fallbacks.update(fallbackAccount.name, (n) => n + 1, ifAbsent: () => 1);
      }

      int? toAccountId;
      if (kind == TxKind.transfer) {
        final toName = toAccountCol == null
            ? ''
            : _cell(raw, toAccountCol).trim();
        var to = accountsByName[toName.toLowerCase()];
        if (to == null || to.id == account.id) {
          Account? alternative;
          for (final a in accounts) {
            if (a.id != account.id) {
              alternative = a;
              break;
            }
          }
          if (alternative == null) {
            addError(line, 'a transfer needs a second account');
            continue;
          }
          to = alternative;
          fallbacks.update(to.name, (n) => n + 1, ifAbsent: () => 1);
        }
        toAccountId = to.id;
      }

      CategoryKind? categoryKind;
      String? categoryName;
      if (kind != TxKind.transfer) {
        final rawCategory = categoryCol == null
            ? ''
            : _cell(raw, categoryCol).trim();
        if (rawCategory.isNotEmpty) {
          categoryKind = kind == TxKind.income
              ? CategoryKind.income
              : CategoryKind.expense;
          final key = '${categoryKind.index}\u0001${rawCategory.toLowerCase()}';
          final existingId = categoryIds[key];
          if (existingId != null) {
            categoryName = rawCategory;
          } else {
            // Canonicalise against a preset ("food" -> "Food & Dining") so
            // repeated imports do not create near-duplicates.
            final preset = _presetFor(rawCategory, categoryKind);
            final canonical = preset?.name ?? rawCategory;
            categoryName = canonical;
            newCategoryKeys.putIfAbsent(
              '${categoryKind.index}\u0001${canonical.toLowerCase()}',
              () => (categoryKind!, canonical),
            );
          }
        }
      }

      final note = noteCol == null ? '' : _cell(raw, noteCol).trim();
      final merchant = merchantCol == null
          ? ''
          : _cell(raw, merchantCol).trim();

      final signature = _signature(
        dateKey: AppDate.dateKey(date),
        kind: kind,
        amountMinor: amountMinor,
        accountId: account.id,
        toAccountId: toAccountId,
        categoryName: categoryName ?? '',
        note: note,
        merchant: merchant,
      );
      if (skipDuplicates && signatures.contains(signature)) {
        duplicates++;
        continue;
      }
      if (skipDuplicates) signatures.add(signature);

      rows.add(
        CsvImportRow(
          kind: kind,
          amountMinor: amountMinor,
          accountId: account.id,
          toAccountId: toAccountId,
          categoryKind: categoryKind,
          categoryName: categoryName,
          dateKey: AppDate.dateKey(date),
          note: note.isEmpty ? null : note,
          merchant: merchant.isEmpty ? null : merchant,
        ),
      );
    }

    final newCategories = newCategoryKeys.values.map((v) => v.$2).toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

    return CsvImportPlan(
      rows: rows,
      totalRows: totalRows,
      duplicateCount: duplicates,
      errorCount: errorCount,
      errorSamples: errors,
      newCategories: newCategories,
      fallbackAccounts: fallbacks,
    );
  }

  Future<CsvImportResult> execute(CsvImportPlan plan) async {
    if (plan.rows.isEmpty) {
      return CsvImportResult(
        imported: 0,
        skippedDuplicates: plan.duplicateCount,
        createdCategories: 0,
        failedRows: plan.errorCount,
      );
    }

    // Snapshot before anything is written. Best-effort by design.
    await beforeImport?.call();

    final now = DateTime.now().millisecondsSinceEpoch;
    var created = 0;
    final createdCategoryIds = <int>[];
    final importedIds = <int>[];

    await db.transaction(() async {
      final before = await db
          .customSelect('SELECT COALESCE(MAX(id), 0) AS m FROM transactions')
          .getSingle();
      final maxIdBefore = (before.data['m'] as num?)?.toInt() ?? 0;

      final categories = await db.select(db.categories).get();
      final ids = <String, int>{
        for (final c in categories)
          '${c.kind.index}\u0001${c.name.trim().toLowerCase()}': c.id,
      };
      final nextSort = <CategoryKind, int>{};
      for (final kind in CategoryKind.values) {
        final maxSort = categories
            .where((c) => c.kind == kind)
            .fold<int>(-1, (m, c) => c.sortOrder > m ? c.sortOrder : m);
        nextSort[kind] = maxSort + 1;
      }

      for (final row in plan.rows) {
        final kind = row.categoryKind;
        final name = row.categoryName;
        if (kind == null || name == null) continue;
        final key = '${kind.index}\u0001${name.toLowerCase()}';
        if (ids.containsKey(key)) continue;
        final preset = _presetFor(name, kind);
        final sort = nextSort[kind]!;
        nextSort[kind] = sort + 1;
        final id = await db
            .into(db.categories)
            .insert(
              CategoriesCompanion.insert(
                name: name,
                kind: kind,
                emoji: preset?.emoji ?? '🏷️',
                colorValue:
                    preset?.color ??
                    _categoryPalette[name.hashCode.abs() %
                        _categoryPalette.length],
                sortOrder: Value(sort),
              ),
            );
        ids[key] = id;
        createdCategoryIds.add(id);
        created++;
      }

      await db.batch((batch) {
        for (final row in plan.rows) {
          final date = AppDate.parseKey(row.dateKey);
          batch.insert(
            db.transactions,
            TransactionsCompanion.insert(
              kind: row.kind,
              amountMinor: row.amountMinor,
              categoryId: Value(
                row.categoryKind == null || row.categoryName == null
                    ? null
                    : ids['${row.categoryKind!.index}\u0001${row.categoryName!.toLowerCase()}'],
              ),
              accountId: row.accountId,
              toAccountId: Value(row.toAccountId),
              dateKey: row.dateKey,
              occurredAt: DateTime(
                date.year,
                date.month,
                date.day,
                12,
              ).millisecondsSinceEpoch,
              note: Value(row.note),
              merchant: Value(row.merchant),
              currency: 'INR',
              source: const Value(DataSource.import),
              createdAt: now,
              updatedAt: now,
            ),
          );
        }
      });

      // AUTOINCREMENT ids only move forward, so everything above the captured
      // maximum belongs to this import and can be undone atomically.
      final inserted = await db
          .customSelect(
            'SELECT id FROM transactions WHERE id > ? ORDER BY id',
            variables: [Variable(maxIdBefore)],
          )
          .get();
      importedIds.addAll(
        inserted.map((row) => (row.data['id'] as num).toInt()),
      );
    });

    return CsvImportResult(
      imported: importedIds.length,
      skippedDuplicates: plan.duplicateCount,
      createdCategories: created,
      failedRows: plan.errorCount,
      importedIds: importedIds,
      createdCategoryIds: createdCategoryIds,
    );
  }

  /// Removes the transactions created by [execute], and any categories that
  /// only existed for that import. Returns the number of transactions removed.
  Future<int> undo(CsvImportResult result) async {
    if (result.importedIds.isEmpty && result.createdCategoryIds.isEmpty) {
      return 0;
    }
    var removed = 0;
    await db.transaction(() async {
      final ids = result.importedIds;
      for (var i = 0; i < ids.length; i += 500) {
        final end = i + 500 < ids.length ? i + 500 : ids.length;
        final chunk = ids.sublist(i, end);
        if (chunk.isEmpty) continue;
        removed += await (db.delete(
          db.transactions,
        )..where((t) => t.id.isIn(chunk))).go();
      }
      for (final categoryId in result.createdCategoryIds) {
        final row = await db
            .customSelect(
              'SELECT COUNT(*) AS c FROM transactions WHERE category_id = ?',
              variables: [Variable(categoryId)],
            )
            .getSingle();
        final count = (row.data['c'] as num?)?.toInt() ?? 0;
        if (count == 0) {
          await (db.delete(
            db.categories,
          )..where((c) => c.id.equals(categoryId))).go();
        }
      }
    });
    return removed;
  }

  // -------------------------------------------------------------------------

  static String _cell(List<dynamic> row, int? index) =>
      index != null && index < row.length ? (row[index]?.toString() ?? '') : '';

  static String _headerKey(dynamic value) => (value?.toString() ?? '')
      .replaceAll('\uFEFF', '')
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .trim();

  /// Column labels for the mapping editor: the header row when present,
  /// otherwise generic labels based on the widest row.
  static List<String> columnLabels(String source) {
    final text = source.startsWith('\uFEFF') ? source.substring(1) : source;
    final List<List<dynamic>> rows;
    try {
      rows = decodeRows(text);
    } catch (_) {
      return const [];
    }
    if (rows.isEmpty) return const [];
    final width = rows
        .map((row) => row.length)
        .fold<int>(0, (max, length) => length > max ? length : max);
    final header = rows.first;
    return [
      for (var i = 0; i < width; i++)
        i < header.length && header[i].toString().trim().isNotEmpty
            ? header[i].toString().trim()
            : 'Column ${i + 1}',
    ];
  }

  static DateTime? _parseDate(String raw, {String format = 'yyyy-MM-dd'}) {
    final text = raw.trim();

    // Support common formats
    RegExp pattern;
    switch (format) {
      case 'dd/MM/yyyy':
        pattern = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{4})');
        break;
      case 'dd-MM-yyyy':
        pattern = RegExp(r'^(\d{1,2})-(\d{1,2})-(\d{4})');
        break;
      case 'dd/MM/yy':
        pattern = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{2})');
        break;
      case 'dd-MM-yy':
        pattern = RegExp(r'^(\d{1,2})-(\d{1,2})-(\d{2})');
        break;
      case 'yyyy-MM-dd':
      default:
        pattern = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})');
        break;
    }

    final m = pattern.firstMatch(text);
    if (m == null) return null;

    int year, month, day;
    if (format.startsWith('yyyy')) {
      year = int.parse(m.group(1)!);
      month = int.parse(m.group(2)!);
      day = int.parse(m.group(3)!);
    } else {
      day = int.parse(m.group(1)!);
      month = int.parse(m.group(2)!);
      final yearStr = m.group(3)!;
      year = yearStr.length == 2
          ? (int.parse(yearStr) < 70
                ? 2000 + int.parse(yearStr)
                : 1900 + int.parse(yearStr))
          : int.parse(yearStr);
    }

    final date = DateTime(year, month, day);
    if (date.year != year || date.month != month || date.day != day) {
      return null;
    }
    return date;
  }

  /// Decodes CSV bytes from UTF-8 (with or without BOM), UTF-16 LE/BE with a
  /// BOM, or falls back to Latin-1 so legacy bank exports still open.
  static String decodeBytes(Uint8List bytes) {
    if (bytes.isEmpty) return '';
    if (bytes.length >= 3 &&
        bytes[0] == 0xEF &&
        bytes[1] == 0xBB &&
        bytes[2] == 0xBF) {
      return utf8.decode(bytes.sublist(3));
    }
    if (bytes.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE) {
      return _decodeUtf16(bytes.sublist(2), littleEndian: true);
    }
    if (bytes.length >= 2 && bytes[0] == 0xFE && bytes[1] == 0xFF) {
      return _decodeUtf16(bytes.sublist(2), littleEndian: false);
    }
    try {
      return utf8.decode(bytes);
    } on FormatException {
      return latin1.decode(bytes);
    }
  }

  static String _decodeUtf16(List<int> bytes, {required bool littleEndian}) {
    final units = <int>[];
    for (var i = 0; i + 1 < bytes.length; i += 2) {
      final a = bytes[i];
      final b = bytes[i + 1];
      units.add(littleEndian ? (a | (b << 8)) : ((a << 8) | b));
    }
    return String.fromCharCodes(units);
  }

  /// Splits CSV text using the delimiter that appears most often outside
  /// quotes (comma, tab, semicolon or pipe). Indian bank exports often use
  /// tabs or semicolons rather than commas.
  static List<List<dynamic>> decodeRows(String text) {
    final delimiter = _detectDelimiter(text);
    if (delimiter == ',') return csv.decode(text);
    return CsvDecoder(fieldDelimiter: delimiter).convert(text);
  }

  static String _detectDelimiter(String text) {
    final sample = text
        .split(RegExp(r'\r?\n'))
        .where((line) => line.trim().isNotEmpty)
        .take(5)
        .join('\n');
    if (sample.isEmpty) return ',';
    final counts = <String, int>{',': 0, '\t': 0, ';': 0, '|': 0};
    var quoted = false;
    for (var i = 0; i < sample.length; i++) {
      final ch = sample[i];
      if (ch == '"') {
        quoted = !quoted;
        continue;
      }
      if (quoted) continue;
      if (counts.containsKey(ch)) counts[ch] = counts[ch]! + 1;
    }
    var best = ',';
    var bestCount = 0;
    counts.forEach((delimiter, count) {
      if (count > bestCount) {
        best = delimiter;
        bestCount = count;
      }
    });
    return bestCount == 0 ? ',' : best;
  }

  /// Parses an explicit kind from a Type/Kind column.
  /// Returns null if the value is not recognized.
  static TxKind? _parseKind(String raw) {
    final value = raw.trim().toLowerCase();
    if (value.isEmpty) return null;
    if (value.contains('transfer')) return TxKind.transfer;
    if (value == 'expense') return TxKind.expense;
    if (value == 'income') return TxKind.income;
    return _kindFromIndicator(value);
  }

  /// Maps Debit/Credit style words to a transaction kind. Token-based so
  /// "Withdrawal", "ATM WDL", "Deposit", "DR", "CR" and "credit card payment"
  /// all resolve predictably.
  static TxKind? _kindFromIndicator(String raw) {
    final tokens = raw
        .trim()
        .toLowerCase()
        .split(RegExp(r'[^a-z]+'))
        .where((t) => t.isNotEmpty)
        .toSet();
    if (tokens.isEmpty) return null;
    if (tokens.contains('debit') ||
        tokens.contains('dr') ||
        tokens.contains('withdrawal') ||
        tokens.contains('withdraw') ||
        tokens.contains('wdl') ||
        tokens.contains('payment') ||
        tokens.contains('paid')) {
      return TxKind.expense;
    }
    if (tokens.contains('credit') ||
        tokens.contains('cr') ||
        tokens.contains('deposit') ||
        tokens.contains('received') ||
        tokens.contains('refund')) {
      return TxKind.income;
    }
    return null;
  }

  /// Infers transaction kind from a DR/CR indicator, a Dr/Cr suffix on the
  /// amount, or a negative/parenthesised amount. A bare positive amount is
  /// ambiguous, so it returns null instead of silently turning debits into
  /// income.
  static TxKind? _inferKindFromAmount(String amountRaw, String? drCrRaw) {
    final indicator = _kindFromIndicator(drCrRaw ?? '');
    if (indicator != null) return indicator;

    final text = amountRaw.trim();
    if (text.isEmpty) return null;

    final suffix = _kindFromIndicator(text);
    if (suffix != null) return suffix;

    if (text.startsWith('-') || (text.startsWith('(') && text.endsWith(')'))) {
      return TxKind.expense;
    }
    return null;
  }

  /// Parses an amount, accepting negatives, Indian comma grouping, a Dr/Cr
  /// suffix and accounting parentheses. Returns the absolute minor amount.
  static int? _parseAmount(String raw) {
    final text = raw.trim().replaceAll(RegExp(r'[()]'), '');
    final cleaned = text.replaceAll(RegExp(r'[^0-9.]'), '');
    if (cleaned.isEmpty || cleaned.indexOf('.') != cleaned.lastIndexOf('.')) {
      return null;
    }
    final value = double.tryParse(cleaned);
    if (value == null || !value.isFinite || value <= 0) return null;
    final minor = (value * 100).round();
    return minor > 0 ? minor : null;
  }

  static CategoryPreset? _presetFor(String name, CategoryKind kind) {
    final all = kind == CategoryKind.expense
        ? defaultExpenseCategories
        : defaultIncomeCategories;
    final key = name.trim().toLowerCase();
    for (final preset in all) {
      if (preset.name.toLowerCase() == key) return preset;
    }
    // Common aliases from other apps' exports.
    final aliases = <String, String>{
      'food': 'Food & Dining',
      'dining': 'Food & Dining',
      'groceries': 'Groceries',
      'grocery': 'Groceries',
      'fuel': 'Transport',
      'travel': 'Travel',
      'salary': 'Salary',
      'rent': 'Rent',
      'shopping': 'Shopping',
      'health': 'Health',
      'utilities': 'Utilities',
      'entertainment': 'Entertainment',
      'other': kind == CategoryKind.expense ? 'Other' : 'Other Income',
    };
    final canonical = aliases[key];
    if (canonical == null) return null;
    for (final preset in all) {
      if (preset.name == canonical) return preset;
    }
    return null;
  }

  static const _categoryPalette = [
    0xFFF0742A,
    0xFF2E9E6B,
    0xFF0E9BD8,
    0xFF8B5CF6,
    0xFFF5A524,
    0xFFE05780,
    0xFFE5484D,
    0xFF00897B,
    0xFF546E7A,
  ];

  static String _signature({
    required String dateKey,
    required TxKind kind,
    required int amountMinor,
    required int accountId,
    int? toAccountId,
    String categoryName = '',
    String note = '',
    String merchant = '',
  }) {
    return [
      dateKey,
      kind.name,
      amountMinor,
      accountId,
      toAccountId ?? '',
      categoryName.trim().toLowerCase(),
      note.trim().toLowerCase(),
      merchant.trim().toLowerCase(),
    ].join('\u0001');
  }
}

final csvImportServiceProvider = Provider<CsvImportService>((ref) {
  final safety = ref.watch(importSafetyServiceProvider);
  return CsvImportService(ref.watch(dbProvider), beforeImport: safety.capture);
});
