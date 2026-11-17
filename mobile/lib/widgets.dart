import 'package:flutter/material.dart';

import 'api.dart';
import 'i18n.dart';
import 'theme.dart';

export 'i18n.dart';
export 'theme.dart';

final api = Api.instance;

String ym(Object year, Object month) => '$year-${month.toString().padLeft(2, '0')}';
String hhmm(String time) => time.length >= 5 ? time.substring(0, 5) : time;
String money(Object? amount) => 'LKR $amount';

num parseNum(String label, String text) {
  final value = num.tryParse(text.trim());
  if (value == null) throw ApiException(0, 'Enter a number for $label');
  return value;
}

void showMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr(message))));
}

/// Runs [action]; on failure shows the error as a snackbar and returns null.
Future<T?> run<T>(BuildContext context, Future<T> Function() action) async {
  try {
    return await action();
  } catch (e) {
    if (context.mounted) showMessage(context, e.toString());
    return null;
  }
}

Future<bool> confirm(BuildContext context, String message) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(message),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(tr('Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(tr('OK'))),
        ],
      ),
    ) ??
    false;

Widget field(TextEditingController controller, String label, {TextInputType? keyboard, bool obscure = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: obscure
          ? _PasswordField(controller: controller, label: label)
          : TextField(controller: controller, keyboardType: keyboard, decoration: InputDecoration(labelText: tr(label))),
    );

class _PasswordField extends StatefulWidget {
  const _PasswordField({required this.controller, required this.label});
  final TextEditingController controller;
  final String label;

  @override
  State<_PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<_PasswordField> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) => TextField(
        controller: widget.controller,
        obscureText: _hidden,
        decoration: InputDecoration(
          labelText: tr(widget.label),
          suffixIcon: IconButton(
            icon: Icon(_hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined),
            tooltip: tr(_hidden ? 'Show password' : 'Hide password'),
            onPressed: () => setState(() => _hidden = !_hidden),
          ),
        ),
      );
}

/// Primary button for an async action: shows a spinner and ignores taps until [onPressed] finishes.
class BusyButton extends StatefulWidget {
  const BusyButton({super.key, required this.onPressed, required this.label});
  final Future<void> Function() onPressed;
  final String label;

  @override
  State<BusyButton> createState() => _BusyButtonState();
}

class _BusyButtonState extends State<BusyButton> {
  bool _busy = false;

  Future<void> _run() async {
    setState(() => _busy = true);
    try {
      await widget.onPressed();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => FilledButton(
        onPressed: _busy ? null : _run,
        child: _busy ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.5)) : Text(tr(widget.label)),
      );
}

Widget sectionTitle(String text) => Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 8),
      child: Text(tr(text), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
    );

/// Status label. Positive states are light blue, negative ones black, the rest outlined.
Widget pill(String status) {
  final good = const {'Active', 'Completed', 'Accepted'}.contains(status);
  final bad = const {'Suspended', 'Rejected', 'Overdue', 'Declined', 'Unpaid'}.contains(status);
  final fill = good ? skyTint : (bad ? ink : Colors.white);
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(999), border: Border.all(color: good || bad ? fill : line)),
    child: Text(tr(status), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: good ? navy : (bad ? Colors.white : ink))),
  );
}

/// Small light-blue fact chip, e.g. distance or seats free.
Widget chip(IconData icon, String text) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: navy),
          const SizedBox(width: 4),
          Text(text, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: navy)),
        ],
      ),
    );

Widget avatar(String name, {double radius = 20}) => CircleAvatar(
      radius: radius,
      backgroundColor: skyTint,
      child: Text(
        name.isEmpty ? '?' : name[0].toUpperCase(),
        style: TextStyle(fontSize: radius * 0.8, fontWeight: FontWeight.w700, color: navy),
      ),
    );

Widget iconBadge(IconData icon, {double radius = 20, bool solid = false}) => CircleAvatar(
      radius: radius,
      backgroundColor: solid ? navy : skyTint,
      child: Icon(icon, size: radius, color: solid ? Colors.white : navy),
    );

/// Avatar, name and contact line at the top of a profile tab.
Widget stars(num? average, int count) => chip(Icons.star_rounded, average == null ? tr('No ratings yet') : '$average ($count)');

Widget profileHeader(Map user) => Row(
      children: [
        avatar(user['fullName'], radius: 30),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(user['fullName'], style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -0.4)),
              Text('${user['email']} · ${user['phoneNumber']}', style: const TextStyle(color: muted)),
            ],
          ),
        ),
      ],
    );

Widget emptyState(IconData icon, String text) => Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            iconBadge(icon, radius: 36),
            const SizedBox(height: 16),
            Text(tr(text), textAlign: TextAlign.center, style: const TextStyle(color: muted)),
          ],
        ),
      ),
    );

Widget statCard(IconData icon, String label, String value) => Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: navy),
            const SizedBox(height: 12),
            Text(value, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -0.4)),
            Text(tr(label), style: const TextStyle(fontSize: 13, color: muted)),
          ],
        ),
      ),
    );

/// One numbered stop on a route.
Widget stopTile(Map s, {VoidCallback? onTap, Widget? trailing}) => ListTile(
      dense: true,
      leading: CircleAvatar(
        radius: 14,
        backgroundColor: skyTint,
        child: Text('${s['sequence']}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: navy)),
      ),
      title: Text('${s['school']} · ${hhmm(s['arrivalTime'])}'),
      subtitle: Text(s['pickupAddress']),
      onTap: onTap,
      trailing: trailing,
    );

/// Month stepper; [shift] receives -1 or +1.
Widget periodPicker(DateTime period, void Function(int months) shift) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(icon: const Icon(Icons.chevron_left), tooltip: 'Previous month', onPressed: () => shift(-1)),
        Text(ym(period.year, period.month), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
        IconButton(icon: const Icon(Icons.chevron_right), tooltip: 'Next month', onPressed: () => shift(1)),
      ],
    );

Widget notificationsButton(BuildContext context) => IconButton(
      icon: const Icon(Icons.notifications_none_rounded),
      tooltip: tr('Notifications'),
      onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const NotificationsScreen())),
    );

/// Signed-in frame shared by drivers and parents: title bar, tab body, bottom navigation.
/// Each page is (title, icon, nav label, body).
class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.pages});
  final List<(String, IconData, String, Widget)> pages;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final (title, _, _, body) = widget.pages[_tab];
    return Scaffold(
      appBar: AppBar(title: Text(tr(title)), actions: [notificationsButton(context), const SizedBox(width: 8)]),
      body: body,
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(border: Border(top: BorderSide(color: line))),
        child: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (i) => setState(() => _tab = i),
          destinations: [for (final (_, icon, label, _) in widget.pages) NavigationDestination(icon: Icon(icon), label: tr(label))],
        ),
      ),
    );
  }
}

/// Loads data once and renders it; shows a spinner, or the error with a Retry button.
class Loader<T> extends StatefulWidget {
  const Loader({super.key, required this.load, required this.builder});
  final Future<T> Function() load;
  final Widget Function(BuildContext context, T data, VoidCallback reload) builder;

  @override
  State<Loader<T>> createState() => _LoaderState<T>();
}

class _LoaderState<T> extends State<Loader<T>> {
  late Future<T> _future = widget.load();

  void _reload() {
    if (mounted) setState(() => _future = widget.load());
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  emptyState(Icons.cloud_off_rounded, '${snapshot.error}'),
                  OutlinedButton(onPressed: _reload, child: Text(tr('Retry'))),
                ],
              ),
            );
          }
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
          return RefreshIndicator(
            onRefresh: () {
              _reload();
              return _future.then((_) {}, onError: (_) {});
            },
            child: widget.builder(context, snapshot.data as T, _reload),
          );
        },
      );
}

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr('Notifications'))),
        body: Loader<dynamic>(
          load: () => api.get('/notifications'),
          builder: (context, data, reload) {
            final items = data as List;
            if (items.isEmpty) return emptyState(Icons.notifications_none_rounded, 'No notifications');
            return ListView(
              children: [
                for (final n in items)
                  ListTile(
                    leading: iconBadge(n['isRead'] == true ? Icons.drafts_outlined : Icons.mark_email_unread_outlined, solid: n['isRead'] != true),
                    title: Text(n['message'], style: TextStyle(fontWeight: n['isRead'] == true ? FontWeight.w400 : FontWeight.w600)),
                    subtitle: Text(n['createdAt'].toString().substring(0, 16).replaceFirst('T', ' ')),
                    onTap: n['isRead'] == true
                        ? null
                        : () async {
                            if (await run(context, () => api.post('/notifications/${n['id']}/read')) != null) reload();
                          },
                  ),
              ],
            );
          },
        ),
      );
}
