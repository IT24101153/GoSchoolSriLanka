import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'translations.dart';

/// App language code: 'en', 'si' (Sinhala) or 'ta' (Tamil). The whole app rebuilds when it changes.
final language = ValueNotifier<String>('en');

const languageNames = {'en': 'English', 'si': 'සිංහල', 'ta': 'தமிழ்'};

Future<void> loadLanguage() async {
  final saved = (await SharedPreferences.getInstance()).getString('language');
  if (languageNames.containsKey(saved)) language.value = saved!;
}

Future<void> setLanguage(String code) async {
  language.value = code;
  await (await SharedPreferences.getInstance()).setString('language', code);
}

/// Translates a fixed English UI string. Text that is not in the table (names, server messages) is shown as it is.
// shortcut: keyed by the English text and no plural or sentence-order rules; move to Flutter's gen-l10n ARB files if translators need those
String tr(String english) {
  final index = language.value == 'si' ? 0 : (language.value == 'ta' ? 1 : -1);
  if (index < 0) return english;
  return translations[english]?[index] ?? english;
}
