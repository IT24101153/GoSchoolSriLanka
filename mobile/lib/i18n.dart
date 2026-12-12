import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'translations.dart';

/// App language code: 'en', 'si' (Sinhala) or 'ta' (Tamil). The whole app rebuilds when it changes.
final language = ValueNotifier<String>('en');

/// False until the user has picked a language, so the first run can ask.
bool languageChosen = false;

const languageNames = {'si': 'සිංහල', 'ta': 'தமிழ்', 'en': 'English'};

Future<void> loadLanguage() async {
  final saved = (await SharedPreferences.getInstance()).getString('language');
  languageChosen = languageNames.containsKey(saved);
  if (languageChosen) language.value = saved!;
}

Future<void> setLanguage(String code) async {
  languageChosen = true;
  language.value = code;
  await (await SharedPreferences.getInstance()).setString('language', code);
}

String _lookup(Map<String, List<String>> table, String english) {
  final index = language.value == 'si' ? 0 : (language.value == 'ta' ? 1 : -1);
  return index < 0 ? english : (table[english]?[index] ?? english);
}

/// Translates a fixed English UI string and fills in its {placeholders}.
/// Text that is not in the table, such as a person's name, is shown as it is.
// shortcut: keyed by the English text; move to Flutter's gen-l10n ARB files if professional translators need tooling or plural rules
String tr(String english, [Map<String, Object?> values = const {}]) {
  var text = _lookup(translations, english);
  values.forEach((name, value) => text = text.replaceAll('{$name}', '$value'));
  return text;
}

/// "Seat request for {child}…" as a pattern that matches the finished sentence.
final _serverPatterns = {
  for (final template in serverMessages.keys)
    if (template.contains('{'))
      template: RegExp(
        '^${template.splitMapJoin(RegExp(r'\{\w+\}'), onMatch: (_) => '(.+?)', onNonMatch: RegExp.escape)}\$',
      ),
};

/// Translates a sentence the server wrote in English: a notification or an error.
String trServer(String message) {
  if (language.value == 'en') return message;
  for (final MapEntry(key: template, value: pattern) in _serverPatterns.entries) {
    final match = pattern.firstMatch(message);
    if (match == null) continue;
    var text = _lookup(serverMessages, template);
    for (final (i, name) in RegExp(r'\{\w+\}').allMatches(template).indexed) {
      text = text.replaceAll(name[0]!, tr(match[i + 1]!));
    }
    return text;
  }
  final fixed = _lookup(serverMessages, message);
  return fixed == message ? tr(message) : fixed;
}
