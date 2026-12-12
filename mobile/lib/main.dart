import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'auth_screens.dart';
import 'widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Future.wait([api.loadToken(), loadLanguage()]);
  runApp(const GoSchoolApp());
}

class GoSchoolApp extends StatefulWidget {
  const GoSchoolApp({super.key, this.home = const StartScreen()});
  final Widget home;

  @override
  State<GoSchoolApp> createState() => _GoSchoolAppState();
}

class _GoSchoolAppState extends State<GoSchoolApp> {
  final _navigator = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    language.addListener(_languageChanged);
    api.onSignedOut = () => _navigator.currentState?.pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => LoginScreen(message: tr('Session expired. Please log in again.'))),
          (_) => false,
        );
  }

  @override
  void dispose() {
    language.removeListener(_languageChanged);
    super.dispose();
  }

  // Screens look up their words while building, so a new language has to rebuild all of them, const ones included.
  void _languageChanged() {
    void rebuild(Element element) {
      element.markNeedsBuild();
      element.visitChildren(rebuild);
    }

    (context as Element).visitChildren(rebuild);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
        navigatorKey: _navigator,
        title: 'GoSchool',
        debugShowCheckedModeBanner: false,
        theme: appTheme(language.value),
        locale: language.value == 'en' ? const Locale('en', 'GB') : Locale(language.value),
        supportedLocales: const [Locale('en', 'GB'), Locale('si'), Locale('ta')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: widget.home,
      );
}
