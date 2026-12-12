import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:goschool_mobile/api.dart';
import 'package:goschool_mobile/auth_screens.dart';
import 'package:goschool_mobile/driver_screens.dart';
import 'package:goschool_mobile/main.dart';
import 'package:goschool_mobile/map_screens.dart';
import 'package:goschool_mobile/parent_screens.dart';
import 'package:goschool_mobile/subscription_screens.dart';
import 'package:goschool_mobile/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_api.dart';

/// Every screen in the app: its name, the server behind it, the widget, and the tab to open.
final screens = <(String, Map<String, Object?>, Widget, int)>[
  ('language', const {}, const LanguageScreen(), 0),
  ('login', const {}, const LoginScreen(message: 'Admin accounts use the web portal.'), 0),
  ('register', const {}, const RegisterScreen(), 0),
  ('pending', const {}, const PendingScreen(), 0),
  ('forgot', const {}, const ForgotPasswordScreen(), 0),
  ('password', const {}, const ChangePasswordScreen(), 0),
  ('verify', const {}, const VerifyEmailScreen(), 0),
  ('profile-form', const {}, EditProfileScreen(user: user('Parent'), home: home), 0),
  ('notifications', parentAnswers(), const NotificationsScreen(), 0),
  ('picker', const {}, const LocationPicker(title: 'Home on the map'), 0),

  ('parent-home', parentAnswers(), const ParentHome(), 0),
  ('parent-find', parentAnswers(), const ParentHome(), 1),
  ('parent-payments', parentAnswers(), const ParentHome(), 2),
  ('parent-profile', parentAnswers(), const ParentHome(), 3),
  ('parent-empty', const {'/parent/students': [], '/parent/applications': [], '/parent/payments': []}, const ParentHome(), 0),
  ('parent-nothing-due', const {'/parent/applications': [], '/parent/payments': [], '/parent/students': []}, const ParentHome(), 2),
  for (var id = 1; id <= 5; id++) ('child-$id', parentAnswers(), ChildScreen(id: id), 0),
  ('student-form', const {}, const StudentForm(), 0),
  ('van', parentAnswers(), const VanScreen(card: card), 0),
  ('request', parentAnswers(), const RequestScreen(card: card), 0),
  ('pay', parentAnswers(), PayScreen(seat: seat(1, 1, 'Nethmi Perera', 'Accepted'), fee: fee('Overdue')), 0),
  ('pay-daily', parentAnswers(), PayScreen(seat: seat(2, 2, 'Kavindu Perera', 'Accepted'), fee: fee('Due', days: 12)), 0),
  ('rate', parentAnswers(), const RateScreen(driver: driver), 0),
  ('tracking', parentAnswers(), TrackingScreen(seat: seat(1, 1, 'Nethmi Perera', 'Accepted')), 0),

  ('driver-today', driverAnswers(), const DriverHome(), 0),
  ('driver-new', driverAnswers(onTrip: false), const DriverHome(), 0),
  ('driver-students', driverAnswers(), const DriverHome(), 1),
  ('driver-payments', driverAnswers(), const DriverHome(), 2),
  ('driver-profile', driverAnswers(), const DriverHome(), 3),
  ('trip', driverAnswers(), const TripScreen(), 0),
  ('route', driverAnswers(), const RouteScreen(id: 1), 0),
  ('route-form', const {}, const RouteForm(route: route), 0),
  ('stop-form', const {}, const StopForm(routeId: 1, sequence: 1), 0),
  ('bank', const {}, BankScreen(bank: driver['bank']! as Map), 0),
  ('vehicle', const {}, const EditVehicleScreen(vehicle: vehicle), 0),
  ('photo', const {}, const PhotoScreen(title: 'Bank slip', url: 'https://example.com/slip.jpg'), 0),
  ('suspended', driverAnswers(), const SuspendedScreen(), 0),
  ('suspended-to-pay', {'/driver/subscription': {...subscriptionAnswer, 'waiting': null}}, const SuspendedScreen(), 0),
  ('subscription-pay', const {}, SubscriptionPayScreen(data: {...subscriptionAnswer, 'waiting': null}), 0),
];

/// The app's real fonts, or every letter would be a wide square and nothing would fit.
Future<void> loadFonts() async {
  for (final family in jsonDecode(await rootBundle.loadString('FontManifest.json')) as List) {
    final loader = FontLoader(family['family']);
    for (final font in family['fonts']) {
      loader.addFont(rootBundle.load(font['asset']));
    }
    await loader.load();
  }
}

Future<FakeApi> show(WidgetTester tester, Widget screen, {Map<String, Object?> answers = const {}, int tab = 0}) async {
  final fake = Api.instance = FakeApi(answers);
  userName.value = 'Nimali Perera';
  await tester.pumpWidget(GoSchoolApp(key: UniqueKey(), home: screen));
  if (tab > 0) HomeShell.go(tester.element(find.byType(HomeShell)), tab);
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return fake;
}

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    // The map asks for a folder to cache its tiles in; left without an answer, it just waits.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (_) => Completer<Object?>().future);
    await loadFonts();
  });
  tearDown(() => language.value = 'en');

  // Tall, so that lists build all of their rows.
  for (final (device, size, textScale) in const [
    ('a small phone with large text', Size(320, 4000), 1.5),
    ('a normal phone', Size(390, 3000), 1.0),
    ('a tablet', Size(1024, 2000), 1.0),
  ]) {
    for (final code in languageNames.keys) {
      testWidgets('every screen fits $device in $code', (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        tester.platformDispatcher.textScaleFactorTestValue = textScale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        language.value = code;
        final problems = <String>[];
        for (final (name, answers, screen, tab) in screens) {
          await show(tester, screen, answers: answers, tab: tab);
          final problem = tester.takeException();
          if (problem != null) problems.add('$name: ${'$problem'.split('\n').first}');
        }
        expect(problems, isEmpty);
      });
    }
  }

  testWidgets('every button is big enough to tap, has a label, and all text is readable', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    final semantics = tester.ensureSemantics();
    final problems = <String>[];
    for (final (name, answers, screen, tab) in screens) {
      await show(tester, screen, answers: answers, tab: tab);
      for (final guideline in [androidTapTargetGuideline, labeledTapTargetGuideline, textContrastGuideline]) {
        final result = await guideline.evaluate(tester);
        if (!result.passed) problems.add('$name: ${result.reason}');
      }
    }
    expect(problems, isEmpty);
    semantics.dispose();
  });
}
