import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'driver_screens.dart';
import 'parent_screens.dart';
import 'widgets.dart';

/// Replaces the whole stack with the home screen for [user]'s role and status.
Future<void> enterApp(BuildContext context, Map user) async {
  Widget home;
  if (user['role'] == 'Driver') {
    home = user['status'] == 'Active' ? const DriverHome() : const PendingScreen();
  } else if (user['role'] == 'Parent') {
    home = const ParentHome();
  } else {
    await api.saveToken(null);
    home = const LoginScreen(message: 'Admin accounts use the web portal.');
  }
  if (!context.mounted) return;
  Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => home), (_) => false);
}

Future<void> logout(BuildContext context) async {
  try {
    await api.post('/auth/logout');
  } catch (_) {}
  await api.saveToken(null);
  if (!context.mounted) return;
  Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const LoginScreen()), (_) => false);
}

/// Change password and log out, shown at the bottom of both profile tabs.
List<Widget> accountActions(BuildContext context) => [
      OutlinedButton.icon(
        onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ChangePasswordScreen())),
        icon: const Icon(Icons.lock_outline_rounded),
        label: const Text('Change password'),
      ),
      const SizedBox(height: 12),
      OutlinedButton.icon(onPressed: () => logout(context), icon: const Icon(Icons.logout_rounded), label: const Text('Log out')),
    ];

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.message});
  final String? message;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();

  Future<void> _login() async {
    final session = await run(context, () => api.post('/auth/login', {'email': _email.text, 'password': _password.text}));
    if (session == null) return;
    await api.saveToken(session['token']);
    if (mounted) await enterApp(context, session['user']);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Center(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.all(24),
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(color: navy, borderRadius: BorderRadius.circular(16)),
                    child: const Icon(Icons.directions_bus_rounded, color: Colors.white, size: 30),
                  ),
                ),
                const SizedBox(height: 20),
                Text('Welcome back', style: Theme.of(context).textTheme.headlineMedium),
                const SizedBox(height: 4),
                const Text('Log in to GoSchool to manage school rides.', style: TextStyle(color: muted)),
                const SizedBox(height: 28),
                if (widget.message != null)
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: skySoft, borderRadius: BorderRadius.circular(12)),
                    child: Text(widget.message!, style: const TextStyle(color: navy)),
                  ),
                field(_email, 'Email', keyboard: TextInputType.emailAddress),
                field(_password, 'Password', obscure: true),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ForgotPasswordScreen(email: _email.text))),
                    child: const Text('Forgot password?'),
                  ),
                ),
                const SizedBox(height: 4),
                BusyButton(onPressed: _login, label: 'Log in'),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text('New to GoSchool?', style: TextStyle(color: muted)),
                    TextButton(
                      onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const RegisterScreen())),
                      child: const Text('Create account'),
                    ),
                  ],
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
  final _latitude = TextEditingController();
  final _longitude = TextEditingController();
  final _registration = TextEditingController();
  final _capacity = TextEditingController();
  final _bankName = TextEditingController();
  final _bankBranch = TextEditingController();
  final _bankAccount = TextEditingController();
  List<XFile> _photos = [];

  Map<String, dynamic> get _common => {
        'fullName': _name.text,
        'email': _email.text,
        'password': _password.text,
        'phoneNumber': _phone.text,
      };

  Future<void> _submit() async {
    final session = _role == 'Parent'
        ? await run(context, () => api.post('/auth/register/parent', {
              ..._common,
              'homeAddress': _address.text,
              'homeLatitude': parseNum('Home latitude', _latitude.text),
              'homeLongitude': parseNum('Home longitude', _longitude.text),
            }))
        : await run(context, () => api.post('/auth/register/driver', {
              ..._common,
              'registrationNumber': _registration.text,
              'capacity': parseNum('Passenger capacity', _capacity.text).toInt(),
              'bankName': _bankName.text.isEmpty ? null : _bankName.text,
              'bankBranch': _bankBranch.text.isEmpty ? null : _bankBranch.text,
              'bankAccountNumber': _bankAccount.text.isEmpty ? null : _bankAccount.text,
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
    final picked = await ImagePicker().pickMultiImage();
    if (picked.isNotEmpty) setState(() => _photos = picked);
  }

  Widget _roleCard(String role, IconData icon, String description) {
    final selected = _role == role;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: () => setState(() => _role = role),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: selected ? navy : cloud, borderRadius: BorderRadius.circular(22)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: selected ? Colors.white : navy),
              const SizedBox(height: 12),
              Text(role, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: selected ? Colors.white : ink)),
              Text(description, style: TextStyle(fontSize: 12, color: selected ? line : muted)),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Create account')),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text('I am a', style: TextStyle(color: muted)),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(child: _roleCard('Parent', Icons.family_restroom_rounded, 'Find a van for my child')),
                const SizedBox(width: 12),
                Expanded(child: _roleCard('Driver', Icons.directions_bus_rounded, 'Offer seats on my route')),
              ],
            ),
            const SizedBox(height: 12),
            field(_name, 'Full name'),
            field(_email, 'Email', keyboard: TextInputType.emailAddress),
            field(_password, 'Password (6+ characters)', obscure: true),
            field(_phone, 'Phone number', keyboard: TextInputType.phone),
            if (_role == 'Parent') ...[
              sectionTitle('Home'),
              field(_address, 'Home address'),
              field(_latitude, 'Home latitude', keyboard: coordinateKeyboard),
              field(_longitude, 'Home longitude', keyboard: coordinateKeyboard),
            ] else ...[
              sectionTitle('Van'),
              field(_registration, 'Vehicle registration number'),
              field(_capacity, 'Passenger capacity', keyboard: TextInputType.number),
              const SizedBox(height: 6),
              OutlinedButton.icon(
                onPressed: _pickPhotos,
                icon: const Icon(Icons.add_a_photo_outlined),
                label: Text(_photos.isEmpty ? 'Add van photos' : '${_photos.length} photo(s) selected'),
              ),
              sectionTitle('Bank details'),
              field(_bankName, 'Bank name (optional)'),
              field(_bankBranch, 'Bank branch (optional)'),
              field(_bankAccount, 'Bank account number (optional)'),
            ],
            const SizedBox(height: 8),
            BusyButton(onPressed: _submit, label: 'Register'),
          ],
        ),
      );
}

class PendingScreen extends StatelessWidget {
  const PendingScreen({super.key});

  Future<void> _check(BuildContext context) async {
    final me = await run(context, () => api.get('/auth/me'));
    if (me == null || !context.mounted) return;
    if (me['user']['status'] == 'Pending') {
      showMessage(context, 'Still waiting for admin approval.');
    } else {
      await enterApp(context, me['user']);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Account under review'), actions: [notificationsButton(context)]),
        body: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              iconBadge(Icons.hourglass_top_rounded, radius: 44),
              const SizedBox(height: 20),
              const Text(
                'Your driver account is waiting for GoSchool admin approval. '
                'You will be able to set up routes once it is approved.',
                textAlign: TextAlign.center,
                style: TextStyle(color: muted, height: 1.5),
              ),
              const SizedBox(height: 24),
              SizedBox(width: double.infinity, child: FilledButton(onPressed: () => _check(context), child: const Text('Check status'))),
              TextButton(onPressed: () => logout(context), child: const Text('Log out')),
            ],
          ),
        ),
      );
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
    showMessage(context, result['message']);
  }

  Future<void> _reset() async {
    final body = {'email': _email.text, 'code': _code.text, 'newPassword': _password.text};
    final result = await run(context, () => api.post('/auth/reset-password', body));
    if (result == null || !mounted) return;
    Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => LoginScreen(message: result['message'])), (_) => false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Reset password')),
        body: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Align(alignment: Alignment.centerLeft, child: iconBadge(Icons.lock_reset_rounded, radius: 28)),
            const SizedBox(height: 16),
            Text(
              _sent
                  ? 'Enter the 6-digit code we emailed to ${_email.text.trim()} and choose a new password. The code expires in 10 minutes.'
                  : 'Enter your account email and we will send you a 6-digit code to reset your password.',
              style: const TextStyle(color: muted, height: 1.5),
            ),
            const SizedBox(height: 16),
            if (!_sent) ...[
              field(_email, 'Email', keyboard: TextInputType.emailAddress),
              const SizedBox(height: 12),
              BusyButton(onPressed: _send, label: 'Send code'),
            ] else ...[
              field(_code, '6-digit code', keyboard: TextInputType.number),
              field(_password, 'New password (6+ characters)', obscure: true),
              const SizedBox(height: 12),
              BusyButton(onPressed: _reset, label: 'Reset password'),
              const SizedBox(height: 4),
              TextButton(onPressed: () => setState(() => _sent = false), child: const Text('Use a different email or resend')),
            ],
          ],
        ),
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
    showMessage(context, 'Password changed');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Change password')),
        body: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            field(_current, 'Current password', obscure: true),
            field(_next, 'New password (6+ characters)', obscure: true),
            const SizedBox(height: 12),
            BusyButton(onPressed: _save, label: 'Change password'),
          ],
        ),
      );
}
