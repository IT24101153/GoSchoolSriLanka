import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:goschool_mobile/auth_screens.dart';
import 'package:goschool_mobile/driver_screens.dart';
import 'package:goschool_mobile/map_screens.dart';
import 'package:goschool_mobile/parent_screens.dart';
import 'package:goschool_mobile/translations.dart';
import 'package:goschool_mobile/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_api.dart';
import 'screens_test.dart' show loadFonts, show;

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await loadFonts();
  });
  tearDown(() => language.value = 'en');

  testWidgets('login screen offers email, password, login and sign-up', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
    expect(find.text('Email'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.text('Log in'), findsOneWidget);
    expect(find.text('Create account'), findsOneWidget);
    expect(find.text('Forgot password?'), findsOneWidget);
  });

  testWidgets('register screen switches between parent and driver fields', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: RegisterScreen()));
    expect(find.text('Home address'), findsOneWidget);
    expect(find.text('Vehicle registration number'), findsNothing);
    await tester.tap(find.text('Driver'));
    await tester.pumpAndSettle();
    expect(find.text('Vehicle registration number'), findsOneWidget);
    expect(find.text('Home address'), findsNothing);
  });

  testWidgets('a form with missing fields says so and sends nothing', (tester) async {
    final server = await show(tester, const StudentForm());
    await tester.ensureVisible(find.text('Save'));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('This is required'), findsNWidgets(5));
    expect(find.text('Pick the place on the map'), findsOneWidget);
    expect(server.sent, isEmpty);
  });

  testWidgets('a parent pays a late month in cash', (tester) async {
    final owed = fee('Overdue');
    final server = await show(tester, PayScreen(seat: seat(1, 1, 'Nethmi Perera', 'Accepted'), fee: owed));
    await tester.tap(find.text('Send to the driver'));
    await tester.pump(const Duration(milliseconds: 800));
    expect(find.text('Add a photo of the bank slip first.'), findsOneWidget);
    expect(server.sent, isEmpty);

    await tester.ensureVisible(find.text('Cash'));
    await tester.tap(find.text('Cash'));
    await tester.pump();
    await tester.tap(find.text('Send to the driver'));
    await tester.pump();
    expect(server.sent.single, startsWith('POST /parent/payments {"applicationId":1,"billingYear":${owed['year']},"billingMonth":${owed['month']},"method":"Cash"'));
  });

  testWidgets('the trip screen offers each child\'s next step', (tester) async {
    tester.view.physicalSize = const Size(1200, 6000);
    addTearDown(tester.view.reset);
    final server = await show(tester, const TripScreen(), answers: driverAnswers());
    final mark = find.descendant(of: find.byType(BusyButton), matching: find.text('Picked up'));
    expect(mark, findsOneWidget); // Sahan is waiting, Sethmi is in the van, Nethmi has got off
    expect(find.descendant(of: find.byType(BusyButton), matching: find.text('Dropped off')), findsOneWidget);
    await tester.tap(mark);
    await tester.pump();
    expect(server.sent.last, 'POST /driver/trip/mark {"applicationId":1,"type":"PickedUp"}');
  });

  testWidgets('switching language changes the words on the screen already open', (tester) async {
    await show(tester, const ParentHome(), answers: parentAnswers());
    expect(find.text('Home'), findsOneWidget);
    language.value = 'si';
    await tester.pump();
    expect(find.text('Home'), findsNothing);
    expect(find.text('මුල් පිටුව'), findsOneWidget);
  });

  test('every phrase in the app has Sinhala and Tamil', () {
    final phrases = {
      for (final file in Directory('lib').listSync().whereType<File>())
        if (!file.path.endsWith('i18n.dart') && !file.path.endsWith('translations.dart'))
          for (final m in RegExp(r'''\btr\(\s*(?:'((?:[^'\\]|\\.)*)'|"((?:[^"\\]|\\.)*)")''').allMatches(file.readAsStringSync())) m[1] ?? m[2]!,
    };
    expect(phrases.length, greaterThan(250));
    expect(phrases.difference(translations.keys.toSet()), isEmpty);
    for (final MapEntry(key: english, value: both) in {...translations, ...serverMessages}.entries) {
      expect(both, hasLength(2), reason: english);
      for (final text in both) {
        expect(text.trim(), isNotEmpty, reason: english);
        // A gap the translation forgot or misspelt would show up as {name} on screen.
        final gaps = RegExp(r'\{\w+\}').allMatches(text).map((m) => m[0]!);
        expect(gaps.every(english.contains), isTrue, reason: '$english -> $text');
      }
    }
  });

  test('words come out in the chosen language, names as they are', () {
    expect(tr('{n} seats free', {'n': 3}), '3 seats free');
    language.value = 'si';
    expect(tr('Log in'), 'පිවිසෙන්න');
    expect(tr('Nimali Silva'), 'Nimali Silva');
    expect(trServer('Nethmi Perera was picked up at 07:21.'), '07:21ට Nethmi Perera වෑන් රථයට නංවා ගත්තා.');
    expect(trServer('Vehicle is full'), 'වෑන් රථයේ ආසන පිරී ඇත');
    expect(trServer('A parent marked 2026-12 for Sahan Silva as paid via Bank. Please confirm.'), contains('දෙමාපියෙක්'));
    expect(trServer('Something the server never said before'), 'Something the server never said before');
    language.value = 'ta';
    expect(tr('Log in'), 'உள்நுழைக');
  });

  test('a ride is waiting, on the way, picked up or dropped off', () {
    Map event(String type, Duration ago) => {'type': type, 'at': DateTime.now().subtract(ago).toUtc().toIso8601String()};
    expect(rideStep(false, null), 0);
    expect(rideStep(true, null), 1);
    expect(rideStep(true, event('PickedUp', const Duration(minutes: 5))), 2);
    expect(rideStep(true, event('DroppedOff', const Duration(minutes: 5))), 3);
    expect(rideStep(false, event('DroppedOff', const Duration(hours: 5))), 3);
    // This morning's drop-off must not hide that the van is out again in the afternoon.
    expect(rideStep(true, event('DroppedOff', const Duration(hours: 5))), 1);
  });

  test('formatting helpers', () {
    expect(ym(2026, 3), '2026-03');
    expect(hhmm('07:15:00'), '07:15');
    expect(money(15000.0), 'LKR 15,000');
    expect(money(1234567.5), 'LKR 1,234,567.50');
    expect(() => parseNum('Capacity', 'abc'), throwsA(isA<Object>()));
    expect(parseNum('Capacity', ' 12 '), 12);
  });

  test('a WhatsApp link keeps the message as typed', () {
    expect('${whatsAppUri('94771234567', 'Hi Kamal & co')}', 'https://wa.me/94771234567?text=Hi%20Kamal%20%26%20co');
    expect('${whatsAppUri('94771234567')}', 'https://wa.me/94771234567');
  });
}
