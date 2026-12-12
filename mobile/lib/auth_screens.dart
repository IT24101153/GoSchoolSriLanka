import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import 'driver_screens.dart';
import 'map_screens.dart';
import 'parent_screens.dart';
import 'subscription_screens.dart';
import 'widgets.dart';

void _replaceAll(BuildContext context, Widget screen) =>
    Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => screen), (_) => false);

/// Replaces the whole stack with the home screen for [user]'s role and status.
Future<void> enterApp(BuildContext context, Map user) async {
  userName.value = user['fullName'];
  Widget home;
  if (user['role'] == 'Driver') {
    home = switch (user['status']) {
      'Active' => const DriverHome(),
      'Suspended' => const SuspendedScreen(),
      _ => const PendingScreen(),
    };
  } else if (user['role'] == 'Parent') {
    home = const ParentHome();
  } else {
    await api.saveToken(null);
    home = LoginScreen(message: tr('Admin accounts use the web portal.'));
  }
  if (context.mounted) _replaceAll(context, home);
}

Future<void> logout(BuildContext context) async {
  if (!await confirm(context, title: tr('Log out of GoSchool?'), action: tr('Log out'))) return;
  try {
    await api.post('/auth/logout', null, true);
  } catch (_) {}
  await api.saveToken(null);
  unread.value = 0;
  if (context.mounted) _replaceAll(context, const LoginScreen());
}

Future<void> pickLanguage(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(tr('Choose your language'), style: context.text.titleLarge),
              const SizedBox(height: 16),
              for (final MapEntry(key: code, value: name) in languageNames.entries)
                Choice(
                  selected: code == language.value,
                  title: name,
                  onTap: () {
                    Navigator.pop(context);
                    setLanguage(code);
                  },
                ),
            ],
          ),
        ),
      ),
    );

/// Account section at the bottom of both profile tabs. Parents also pass their [home].
List<Widget> accountSection(BuildContext context, Map user, {Map? home}) => [
      SectionTitle(tr('Account')),
      TileGroup(
        tiles: [
          if (user['emailVerified'] != true)
            ListTile(
              leading: Icon(Icons.mark_email_unread_outlined, color: Tone.wait.color),
              title: Text(tr('Verify your email')),
              subtitle: Text(tr('So you can always get back into your account.')),
              trailing: const Icon(Icons.chevron_right_rounded, color: muted),
              onTap: () => open(context, const VerifyEmailScreen()),
            ),
          ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: Text(tr('Edit profile')),
            trailing: const Icon(Icons.chevron_right_rounded, color: muted),
            onTap: () => open(context, EditProfileScreen(user: user, home: home)),
          ),
          ListTile(
            leading: const Icon(Icons.lock_outline_rounded),
            title: Text(tr('Change password')),
            trailing: const Icon(Icons.chevron_right_rounded, color: muted),
            onTap: () => open(context, const ChangePasswordScreen()),
          ),
          ListTile(
            leading: const Icon(Icons.translate_rounded),
            title: Text(tr('Language')),
            trailing: Text(languageNames[language.value]!, style: context.text.bodyLarge!.copyWith(color: muted)),
            onTap: () => pickLanguage(context),
          ),
          ListTile(
            iconColor: Tone.bad.color,
            leading: const Icon(Icons.logout_rounded),
            title: Text(tr('Log out'), style: context.text.titleMedium!.copyWith(color: Tone.bad.color)),
            onTap: () => logout(context),
          ),
        ],
      ),
    ];

/// Photo-less header at the top of both profile tabs.
class ProfileHeader extends StatelessWidget {
  const ProfileHeader(this.user, {super.key, this.extra});
  final Map user;
  final Widget? extra;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 4, 12),
        child: Row(
          children: [
            Person(user['fullName'], radius: 32),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(user['fullName'], style: context.text.titleLarge),
                  Text(user['email'], style: context.text.bodyMedium!.copyWith(color: muted)),
                  Text(user['phoneNumber'], style: context.text.bodyMedium!.copyWith(color: muted)),
                  if (extra != null) ...[const SizedBox(height: 4), extra!],
                ],
              ),
            ),
          ],
        ),
      );
}

/// The GoSchool mark on a white tile: its "GO" is cut out of the blue, so it needs white behind it.
class Logo extends StatelessWidget {
  const Logo({super.key, this.size = 44});
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        padding: EdgeInsets.all(size * 0.16),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(size * 0.28)),
        child: Image.asset('assets/logo.png', semanticLabel: 'GoSchool'),
      );
}

/// First screen: asks for a language once, then sends a remembered session home and anyone else to login.
class StartScreen extends StatefulWidget {
  const StartScreen({super.key});

  @override
  State<StartScreen> createState() => _StartScreenState();
}

class _StartScreenState extends State<StartScreen> {
  Object? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  Future<void> _start() async {
    if (!languageChosen) return _replaceAll(context, const LanguageScreen());
    if (api.token == null) return _replaceAll(context, const LoginScreen());
    try {
      final me = await api.get('/auth/me');
      if (mounted) await enterApp(context, me['user']);
    } catch (e) {
      // A rejected session is already back at login. A bad connection keeps the session and offers a retry.
      if (mounted && api.token != null) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: _error == null ? brand : ground, // continues the blue launch screen
        body: AnnotatedRegion(
          value: _error == null ? barsOnBlue : barsOnLight,
          child: SafeArea(
            child: _error == null
                ? const Center(child: Logo(size: 84))
                : ErrorPage(
                    error: _error!,
                    retry: () {
                      setState(() => _error = null);
                      _start();
                    },
                  ),
          ),
        ),
      );
}

class LanguageScreen extends StatelessWidget {
  const LanguageScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: brand,
        body: AnnotatedRegion(
          value: barsOnBlue,
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Column(
                    children: [
                      const Logo(size: 76),
                      const SizedBox(height: 16),
                      Text('GoSchool', style: context.text.headlineMedium!.copyWith(color: Colors.white)),
                      const SizedBox(height: 28),
                      // Not translated: nobody has chosen a language yet.
                      for (final line in const ['ඔබේ භාෂාව තෝරන්න', 'உங்கள் மொழியைத் தேர்வுசெய்க', 'Choose your language'])
                        Text(line, textAlign: TextAlign.center, style: context.text.bodyLarge!.copyWith(color: Colors.white, height: 1.6)),
                      const SizedBox(height: 24),
                      for (final MapEntry(key: code, value: name) in languageNames.entries)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: SizedBox(
                            width: double.infinity,
                            child: FilledButton(
                              style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: ink, minimumSize: const Size(64, 64)),
                              onPressed: () async {
                                await setLanguage(code);
                                if (context.mounted) _replaceAll(context, const StartScreen());
                              },
                              child: Text(name, style: context.text.titleLarge!.copyWith(height: 1.5)),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}

/// Home, van, school: the strip across the top of the login screen.
class _RoadHeader extends StatelessWidget {
  const _RoadHeader();

  @override
  Widget build(BuildContext context) {
    Widget dashes() => Expanded(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              for (var i = 0; i < 4; i++)
                Container(width: 10, height: 3, decoration: BoxDecoration(color: Colors.white38, borderRadius: BorderRadius.circular(2))),
            ],
          ),
        );
    return Container(
      color: brand,
      padding: EdgeInsets.fromLTRB(24, MediaQuery.paddingOf(context).top + 12, 16, 28),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: Text('GoSchool', style: context.text.titleLarge!.copyWith(color: Colors.white))),
                  TextButton.icon(
                    style: TextButton.styleFrom(foregroundColor: Colors.white),
                    onPressed: () => pickLanguage(context),
                    icon: const Icon(Icons.translate_rounded, size: 20),
                    label: Text(languageNames[language.value]!),
                  ),
                ],
              ),
              const SizedBox(height: 22),
              ExcludeSemantics(
                child: Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Row(
                    children: [
                      const Icon(Icons.home_rounded, color: Colors.white, size: 30),
                      dashes(),
                      const CircleAvatar(radius: 27, backgroundColor: van, child: Icon(Icons.airport_shuttle_rounded, size: 32, color: ink)),
                      dashes(),
                      const Icon(Icons.school_rounded, color: Colors.white, size: 30),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.message});
  final String? message;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();

  Future<void> _login() async {
    if (!_form.currentState!.validate()) return;
    final session = await run(context, () => api.post('/auth/login', {'email': _email.text, 'password': _password.text}));
    if (session == null) return;
    TextInput.finishAutofillContext(); // lets the phone offer to remember the password
    await api.saveToken(session['token']);
    if (mounted) await enterApp(context, session['user']);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.white,
        body: AnnotatedRegion(
          value: barsOnBlue.copyWith(systemNavigationBarColor: Colors.white, systemNavigationBarIconBrightness: Brightness.dark),
          child: SingleChildScrollView(
            child: Column(
              children: [
                const _RoadHeader(),
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 528),
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(24, 28, 24, 24 + MediaQuery.paddingOf(context).bottom),
                      child: AutofillGroup(
                        child: Form(
                          key: _form,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(tr('Welcome back'), style: context.text.headlineMedium),
                              const SizedBox(height: 4),
                              Text(tr('Log in to follow your school van.'), style: context.text.bodyLarge!.copyWith(color: muted)),
                              const SizedBox(height: 24),
                              if (widget.message != null) ...[
                                Notice(tone: Tone.info, icon: Icons.info_rounded, title: widget.message!),
                                const SizedBox(height: 20),
                              ],
                              field(_email, tr('Email'), keyboard: TextInputType.emailAddress, autofill: const [AutofillHints.email], check: isEmail),
                              field(_password, tr('Password'), obscure: true, autofill: const [AutofillHints.password], onDone: _login),
                              BusyButton(onPressed: _login, label: tr('Log in')),
                              const SizedBox(height: 4),
                              TextButton(
                                onPressed: () => open(context, ForgotPasswordScreen(email: _email.text)),
                                child: Text(tr('Forgot password?')),
                              ),
                              const SizedBox(height: 12),
                              const Divider(),
                              const SizedBox(height: 16),
                              Text(tr('New to GoSchool?'), textAlign: TextAlign.center, style: context.text.bodyMedium!.copyWith(color: muted)),
                              const SizedBox(height: 8),
                              OutlinedButton(onPressed: () => open(context, const RegisterScreen()), child: Text(tr('Create account'))),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  String _role = 'Parent';
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _phone = TextEditingController();
  final _address = TextEditingController();
  LatLng? _home;
  final _registration = TextEditingController();
  final _capacity = TextEditingController();
  final _bankName = TextEditingController();
  final _bankBranch = TextEditingController();
  final _bankAccount = TextEditingController();
  List<XFile> _photos = [];

  Map<String, dynamic> get _common => {
        'fullName': _name.text.trim(),
        'email': _email.text.trim(),
        'password': _password.text,
        'phoneNumber': _phone.text.trim(),
      };

  static String? _orNull(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();

  Future<void> _submit() async {
    final session = _role == 'Parent'
        ? await run(context, () => api.post('/auth/register/parent', {
              ..._common,
              'homeAddress': _address.text.trim(),
              'homeLatitude': _home!.latitude,
              'homeLongitude': _home!.longitude,
            }))
        : await run(context, () => api.post('/auth/register/driver', {
              ..._common,
              'registrationNumber': _registration.text.trim(),
              'capacity': parseNum(tr('Number of seats'), _capacity.text).toInt(),
              'bankName': _orNull(_bankName),
              'bankBranch': _orNull(_bankBranch),
              'bankAccountNumber': _orNull(_bankAccount),
            }));
    if (session == null) return;
    await api.saveToken(session['token']);

    // Uploads need a token, so van photos go up right after the account exists.
    if (_photos.isNotEmpty && mounted) {
      final urls = await run(context, () async => [for (final photo in _photos) await api.upload(File(photo.path))]);
      if (urls != null && mounted) await run(context, () => api.put('/auth/vehicle-photos', {'photoUrls': urls}));
    }
    if (mounted) await enterApp(context, session['user']);
  }

  Future<void> _pickPhotos() async {
    final picked = await ImagePicker().pickMultiImage(maxWidth: 1600, imageQuality: 85);
    if (picked.isNotEmpty) setState(() => _photos = picked);
  }

  @override
  Widget build(BuildContext context) => FormPage(
        title: tr('Create account'),
        submit: tr('Create account'),
        onSubmit: _submit,
        children: [
          Choice(
            selected: _role == 'Parent',
            onTap: () => setState(() => _role = 'Parent'),
            leading: const RoundIcon(Icons.family_restroom_rounded),
            title: tr('Parent'),
            detail: tr('Find a van for my child'),
          ),
          Choice(
            selected: _role == 'Driver',
            onTap: () => setState(() => _role = 'Driver'),
            leading: const RoundIcon(Icons.airport_shuttle_rounded),
            title: tr('Driver'),
            detail: tr('Offer seats in my van'),
          ),
          const SizedBox(height: 10),
          field(_name, tr('Full name'), capitals: TextCapitalization.words, autofill: const [AutofillHints.name]),
          field(_phone, tr('Phone number'), keyboard: TextInputType.phone, autofill: const [AutofillHints.telephoneNumber]),
          field(_email, tr('Email'), keyboard: TextInputType.emailAddress, autofill: const [AutofillHints.email], check: isEmail),
          field(_password, tr('Password (6 or more characters)'), obscure: true, autofill: const [AutofillHints.newPassword], check: isPassword),
          // Keys keep one role's fields from inheriting the other's validation state.
          if (_role == 'Parent')
            Column(
              key: const ValueKey('Parent'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SectionTitle(tr('Your home')),
                field(_address, tr('Home address'), capitals: TextCapitalization.words, autofill: const [AutofillHints.fullStreetAddress]),
                LocationField(label: tr('Home on the map'), value: _home, onChanged: (p) => setState(() => _home = p)),
              ],
            )
          else
            Column(
              key: const ValueKey('Driver'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SectionTitle(tr('Your van')),
                field(_registration, tr('Vehicle registration number'), capitals: TextCapitalization.characters),
                field(_capacity, tr('Number of seats'), keyboard: TextInputType.number, check: isNumber),
                Labelled(
                  tr('Van photos'),
                  optional: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_photos.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final photo in _photos)
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: Image.file(File(photo.path), width: 84, height: 84, fit: BoxFit.cover, cacheWidth: 256),
                                ),
                            ],
                          ),
                        ),
                      OutlinedButton.icon(
                        onPressed: _pickPhotos,
                        icon: const Icon(Icons.add_a_photo_outlined),
                        label: Text(_photos.isEmpty ? tr('Add van photos') : tr('Change photos')),
                      ),
                    ],
                  ),
                ),
                SectionTitle(tr('Bank details')),
                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 12),
                  child: Text(tr('Parents use these to pay you. You can add them later.'), style: context.text.bodyMedium!.copyWith(color: muted)),
                ),
                field(_bankName, tr('Bank name'), optional: true, capitals: TextCapitalization.words),
                field(_bankBranch, tr('Branch'), optional: true, capitals: TextCapitalization.words),
                field(_bankAccount, tr('Account number'), optional: true, keyboard: TextInputType.number),
              ],
            ),
        ],
      );
}

class PendingScreen extends StatelessWidget {
  const PendingScreen({super.key});

  Future<void> _check(BuildContext context) async {
    final me = await run(context, () => api.get('/auth/me'));
    if (me == null || !context.mounted) return;
    refreshUnread();
    if (me['user']['status'] == 'Pending') {
      showMessage(context, tr('Still waiting for approval.'));
    } else {
      await enterApp(context, me['user']);
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget step(IconData icon, Tone tone, String title, String? detail) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              RoundIcon(icon, tone: tone),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: context.text.titleMedium!.copyWith(color: tone == Tone.calm ? muted : ink)),
                    if (detail != null) Text(detail, style: context.text.bodyMedium!.copyWith(color: muted)),
                  ],
                ),
              ),
            ],
          ),
        );
    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(icon: const Icon(Icons.translate_rounded), tooltip: tr('Language'), onPressed: () => pickLanguage(context)),
          const NotificationsButton(),
          const SizedBox(width: 8),
        ],
      ),
      body: PageList(
        children: [
          Text(tr('We are checking your details'), style: context.text.headlineMedium),
          const SizedBox(height: 6),
          Text(
            tr('GoSchool checks every driver before parents can see them. We will let you know here when you are approved.'),
            style: context.text.bodyLarge!.copyWith(color: muted),
          ),
          const SizedBox(height: 20),
          Panel(
            child: Column(
              children: [
                step(Icons.check_rounded, Tone.good, tr('Account created'), null),
                step(Icons.hourglass_top_rounded, Tone.wait, tr('Waiting for approval'), tr('You do not need to do anything.')),
                step(Icons.airport_shuttle_rounded, Tone.calm, tr('Add your routes and start driving'), null),
              ],
            ),
          ),
          const SizedBox(height: 8),
          BusyButton(onPressed: () => _check(context), label: tr('Check again')),
          const SizedBox(height: 4),
          TextButton(onPressed: () => logout(context), child: Text(tr('Log out'))),
        ],
      ),
    );
  }
}

/// Two steps on one screen: ask for a code by email, then enter the code with a new password.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key, this.email = ''});
  final String email;

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  late final _email = TextEditingController(text: widget.email);
  final _code = TextEditingController();
  final _password = TextEditingController();
  bool _sent = false;

  Future<void> _send() async {
    final result = await run(context, () => api.post('/auth/forgot-password', {'email': _email.text}));
    if (result == null || !mounted) return;
    setState(() => _sent = true);
    showMessage(context, trServer(result['message']));
  }

  Future<void> _reset() async {
    final body = {'email': _email.text, 'code': _code.text, 'newPassword': _password.text};
    final result = await run(context, () => api.post('/auth/reset-password', body));
    if (result != null && mounted) _replaceAll(context, LoginScreen(message: trServer(result['message'])));
  }

  @override
  Widget build(BuildContext context) => FormPage(
        key: ValueKey(_sent),
        title: tr('Reset password'),
        submit: _sent ? tr('Reset password') : tr('Send code'),
        onSubmit: _sent ? _reset : _send,
        footer: [
          if (_sent) TextButton(onPressed: () => setState(() => _sent = false), child: Text(tr('Send a new code'))),
        ],
        children: [
          Text(
            _sent
                ? tr('Enter the 6-digit code we emailed to {email} and choose a new password. The code works for 10 minutes.', {'email': _email.text.trim()})
                : tr('Enter your account email and we will send you a 6-digit code.'),
            style: context.text.bodyLarge!.copyWith(color: muted),
          ),
          const SizedBox(height: 20),
          if (!_sent)
            field(_email, tr('Email'), keyboard: TextInputType.emailAddress, autofill: const [AutofillHints.email], check: isEmail)
          else ...[
            field(_code, tr('6-digit code'), keyboard: TextInputType.number, autofill: const [AutofillHints.oneTimeCode]),
            field(_password, tr('New password (6 or more characters)'), obscure: true, autofill: const [AutofillHints.newPassword], check: isPassword),
          ],
        ],
      );
}

class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _current = TextEditingController();
  final _next = TextEditingController();

  Future<void> _save() async {
    final body = {'currentPassword': _current.text, 'newPassword': _next.text};
    if (await run(context, () => api.post('/auth/change-password', body)) == null || !mounted) return;
    showMessage(context, tr('Password changed'));
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => FormPage(
        title: tr('Change password'),
        submit: tr('Change password'),
        onSubmit: _save,
        children: [
          field(_current, tr('Current password'), obscure: true, autofill: const [AutofillHints.password]),
          field(_next, tr('New password (6 or more characters)'), obscure: true, autofill: const [AutofillHints.newPassword], check: isPassword),
        ],
      );
}

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key, required this.user, this.home});
  final Map user;

  /// A parent's home address and location; drivers have none.
  final Map? home;

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  late final _name = TextEditingController(text: widget.user['fullName']);
  late final _phone = TextEditingController(text: widget.user['phoneNumber']);
  late final _whatsApp = TextEditingController(text: widget.user['whatsAppNumber'] ?? '');
  late final _address = TextEditingController(text: widget.home?['homeAddress'] ?? '');
  late LatLng? _home = latLngOf(widget.home?['homeLatitude'], widget.home?['homeLongitude']);

  Future<void> _save() async {
    final saved = await run(context, () => api.put('/auth/profile', {
          'fullName': _name.text.trim(),
          'phoneNumber': _phone.text.trim(),
          'whatsAppNumber': _whatsApp.text.trim(),
          if (widget.home != null) ...{
            'homeAddress': _address.text.trim(),
            'homeLatitude': _home!.latitude,
            'homeLongitude': _home!.longitude,
          },
        }));
    if (saved == null || !mounted) return;
    userName.value = _name.text.trim();
    showMessage(context, tr('Profile saved'));
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => FormPage(
        title: tr('Edit profile'),
        submit: tr('Save'),
        onSubmit: _save,
        children: [
          field(_name, tr('Full name'), capitals: TextCapitalization.words, autofill: const [AutofillHints.name]),
          field(_phone, tr('Phone number'), keyboard: TextInputType.phone, autofill: const [AutofillHints.telephoneNumber]),
          field(_whatsApp, tr('WhatsApp number'), keyboard: TextInputType.phone, optional: true, hint: tr('Leave empty to use your phone number')),
          if (widget.home != null) ...[
            field(_address, tr('Home address'), capitals: TextCapitalization.words),
            LocationField(label: tr('Home on the map'), value: _home, onChanged: (p) => setState(() => _home = p)),
          ],
        ],
      );
}

/// Emails a 6-digit code to the signed-in user and confirms it.
class VerifyEmailScreen extends StatefulWidget {
  const VerifyEmailScreen({super.key});

  @override
  State<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends State<VerifyEmailScreen> {
  final _code = TextEditingController();
  bool _sent = false;

  Future<void> _send() async {
    final result = await run(context, () => api.post('/auth/verify-email/send'));
    if (result == null || !mounted) return;
    setState(() => _sent = true);
    showMessage(context, trServer(result['message']));
  }

  Future<void> _verify() async {
    if (await run(context, () => api.post('/auth/verify-email', {'code': _code.text})) == null || !mounted) return;
    showMessage(context, tr('Email verified'));
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => FormPage(
        title: tr('Verify your email'),
        submit: _sent ? tr('Verify') : tr('Send code'),
        onSubmit: _sent ? _verify : _send,
        children: [
          Text(
            _sent ? tr('Enter the 6-digit code we emailed you. It works for 10 minutes.') : tr('We will email a 6-digit code to the address on your account.'),
            style: context.text.bodyLarge!.copyWith(color: muted),
          ),
          const SizedBox(height: 20),
          if (_sent) field(_code, tr('6-digit code'), keyboard: TextInputType.number, autofill: const [AutofillHints.oneTimeCode]),
        ],
      );
}
