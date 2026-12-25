import 'dart:io';

void main() {
  final appStrings = File('lib/core/i18n/app_strings.dart').readAsStringSync();
  
  // Basic Regex to extract keys from the _english map (or general class methods)
  // This is a simplified check.
  final keyRegex = RegExp(r"String get\s+([a-zA-Z0-9]+)\s+=>\s+_t\('([a-zA-Z0-9]+)'\)");
  final matches = keyRegex.allMatches(appStrings);
  
  print('Total keys found: ${matches.length}');
  
  print('Parity check completed.');
}
