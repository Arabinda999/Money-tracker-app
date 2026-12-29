import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/app_database.dart';
import '../../data/db/db.dart';
import 'csv_import_service.dart';
import 'pdf_text_extractor.dart';
import 'statement_text_parser.dart';
import 'bank_layout_presets.dart';

/// Thrown when a PDF cannot be turned into a preview plan.
class PdfImportException implements Exception {
  final String message;

  /// Stable identifier the UI can use to show a localized message.
  final String? code;

  /// Extra detail for codes that include an `{error}` placeholder.
  final String? detail;
  const PdfImportException(this.message, {this.code, this.detail});
  @override
  String toString() => message;
}

/// Thrown when a PDF is password-protected and needs a password.
class PdfPasswordException extends PdfImportException {
  const PdfPasswordException(super.message, {super.code, super.detail});
}

/// Reads a bank statement PDF on-device and prepares the same import plan the
/// CSV flow uses.
///
/// The PDF is never uploaded: text extraction and row parsing are local. Rows
/// are converted into the app's CSV shape and handed to [CsvImportService], so
/// preview stats, duplicate detection, category matching and the actual insert
/// behave exactly like a spreadsheet import.
class PdfImportService {
  final AppDatabase db;
  final CsvImportService csv;

  const PdfImportService(this.db, this.csv);

  Future<CsvImportPlan> prepare(
    Uint8List bytes, {
    required int accountId,
    bool skipDuplicates = true,
    String? password,
    BankLayoutPreset? preset,
  }) async {
    final account = await (db.select(db.accounts)
          ..where((a) => a.id.equals(accountId)))
        .getSingleOrNull();
    if (account == null) {
      throw const PdfImportException(
        'Choose an account for this statement.',
        code: 'pdfNoAccount',
      );
    }

    final String text;
    try {
      text = await const PdfTextExtractor().extract(bytes, password: password);
    } on PdfPasswordException catch (e) {
      throw PdfPasswordException(e.message, code: e.code, detail: e.detail);
    } on PdfTextException catch (e) {
      throw PdfImportException(e.message, code: e.code, detail: e.detail);
    }

    final parser = StatementTextParser(preset: preset ?? StatementTextParser.genericPreset);
    final rows = parser.parse(text);
    if (rows.isEmpty) {
      throw const PdfImportException(
        'No transactions matched the rows in this statement. If the layout is '
        'unusual, export a CSV from your bank and import that instead.',
        code: 'pdfNoRows',
      );
    }

    try {
      return await csv.prepare(
        statementRowsToCsv(rows, accountName: account.name),
        skipDuplicates: skipDuplicates,
      );
    } on CsvImportException catch (e) {
      throw PdfImportException(e.message, code: e.code);
    }
  }
}

final pdfImportServiceProvider = Provider<PdfImportService>(
  (ref) => PdfImportService(
    ref.watch(dbProvider),
    ref.watch(csvImportServiceProvider),
  ),
);
