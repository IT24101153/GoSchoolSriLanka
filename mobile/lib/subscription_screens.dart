import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import 'auth_screens.dart';
import 'widgets.dart';

// A driver's GoSchool subscription: one payment covers 30 days, and the admin approves each receipt.

/// Where the driver stands: paid until a day, late, suspended, or waiting for the admin.
Pill subscriptionPill(BuildContext context, Map data) {
  final state = data['state'] as Map;
  if (data['waiting'] != null) return Pill(Tone.wait, Icons.schedule_rounded, tr('Waiting for approval'));
  return switch (state['status']) {
    'Suspended' => Pill.status('Suspended'),
    'Active' => Pill(Tone.good, Icons.check_circle_rounded, tr('Paid until {date}', {'date': date(context, state['paidUntil'])})),
    _ when state['daysOverdue'] != null => Pill(Tone.bad, Icons.error_rounded, tr('Overdue {n} days', {'n': state['daysOverdue']})),
    _ => Pill(Tone.wait, Icons.schedule_rounded, tr('Not paid yet')),
  };
}

String _goSchoolMessage(Map data) => tr('Hello GoSchool, I am paying my subscription of {price}.', {'price': money(data['price'])});

Widget _whatsAppGoSchool(BuildContext context, Map data) => OutlinedButton.icon(
      onPressed: () => openWhatsApp(context, data['whatsApp'], _goSchoolMessage(data)),
      icon: const Icon(Icons.chat_rounded),
      label: Text(tr('WhatsApp GoSchool')),
    );

/// The "GoSchool subscription" part of the driver's profile, from /driver/subscription.
class SubscriptionSection extends StatelessWidget {
  const SubscriptionSection({super.key, required this.data});
  final Map data;

  @override
  Widget build(BuildContext context) {
    final payments = data['payments'] as List;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(tr('GoSchool subscription')),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(alignment: Alignment.centerLeft, child: subscriptionPill(context, data)),
              const SizedBox(height: 10),
              Text(tr('{price} for 30 days', {'price': money(data['price'])}), style: context.text.titleMedium),
              const SizedBox(height: 14),
              if (data['waiting'] == null) ...[
                FilledButton.icon(
                  onPressed: () => open(context, SubscriptionPayScreen(data: data)),
                  icon: const Icon(Icons.payments_rounded),
                  label: Text(tr('Pay')),
                ),
                const SizedBox(height: 8),
              ],
              if ('${data['whatsApp'] ?? ''}'.isNotEmpty) _whatsAppGoSchool(context, data),
            ],
          ),
        ),
        if (payments.isNotEmpty)
          TileGroup(
            tiles: [
              for (final p in payments)
                ListTile(
                  title: Text(money(p['amount'])),
                  subtitle: Text(tr('{from} to {to}', {'from': date(context, p['coversFrom']), 'to': date(context, p['coversTo'])})),
                  trailing: p['invoiceUrl'] == null
                      ? null
                      : TextButton(onPressed: () => openInvoice(context, p['invoiceUrl']), child: Text(tr('Invoice'))),
                ),
            ],
          ),
      ],
    );
  }
}

/// The price, GoSchool's bank account, a photo of the receipt and Send; or, once sent, that it is waiting.
class _PayGoSchool extends StatefulWidget {
  const _PayGoSchool({required this.data, required this.onSent});
  final Map data;
  final VoidCallback onSent;

  @override
  State<_PayGoSchool> createState() => _PayGoSchoolState();
}

class _PayGoSchoolState extends State<_PayGoSchool> {
  XFile? _photo;
  String? _url;

  Future<void> _pick() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1600, imageQuality: 85);
    if (picked == null || !mounted) return;
    final url = await run(context, () => api.upload(File(picked.path)));
    if (url == null || !mounted) return;
    setState(() {
      _photo = picked;
      _url = url;
    });
  }

  Future<void> _send() async {
    if (_url == null) return showMessage(context, tr('Add a photo of the receipt first.'), bad: true);
    if (await run(context, () => api.post('/driver/subscription/payments', {'slipImageUrl': _url})) == null || !mounted) return;
    showMessage(context, tr('Sent. GoSchool will check your payment.'));
    widget.onSent();
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final bank = '${data['bankDetails'] ?? ''}';
    final hasWhatsApp = '${data['whatsApp'] ?? ''}'.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Panel(
          child: Column(
            children: [
              Text(tr('GoSchool subscription'), textAlign: TextAlign.center, style: context.text.bodyMedium!.copyWith(color: muted)),
              const SizedBox(height: 4),
              Text(money(data['price']), style: context.text.headlineMedium),
              Text(tr('for 30 days'), style: context.text.bodyMedium!.copyWith(color: muted)),
              const SizedBox(height: 10),
              subscriptionPill(context, data),
            ],
          ),
        ),
        if (data['waiting'] != null)
          Notice(
            tone: Tone.wait,
            icon: Icons.hourglass_top_rounded,
            title: tr('Your payment is waiting for approval'),
            body: tr('GoSchool will check your receipt and let you know.'),
          )
        else ...[
          SectionTitle(tr("GoSchool's bank account")),
          if (bank.isEmpty)
            Notice(tone: Tone.wait, icon: Icons.info_rounded, title: tr('GoSchool has not added bank details yet. Message GoSchool on WhatsApp.'))
          else
            Panel(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
              child: Row(
                children: [
                  Expanded(child: Text(bank, style: context.text.titleMedium)),
                  TextButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: bank));
                      if (context.mounted) showMessage(context, tr('Bank details copied'));
                    },
                    icon: const Icon(Icons.copy_rounded, size: 20),
                    label: Text(tr('Copy')),
                  ),
                ],
              ),
            ),
          SectionTitle(tr('Payment receipt')),
          if (_photo != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Image.file(File(_photo!.path), height: 180, width: double.infinity, fit: BoxFit.cover, cacheWidth: 900),
              ),
            ),
          BusyButton(
            outlined: true,
            onPressed: _pick,
            icon: Icons.add_a_photo_outlined,
            label: _photo == null ? tr('Add a photo of the receipt') : tr('Change the photo'),
          ),
          const SizedBox(height: 12),
          BusyButton(onPressed: _send, label: tr('Send to GoSchool')),
        ],
        if (hasWhatsApp) ...[const SizedBox(height: 8), _whatsAppGoSchool(context, data)],
      ],
    );
  }
}

class SubscriptionPayScreen extends StatelessWidget {
  const SubscriptionPayScreen({super.key, required this.data});
  final Map data;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr('Pay GoSchool'))),
        body: PageList(children: [_PayGoSchool(data: data, onSent: () => Navigator.pop(context))]),
      );
}

/// All a suspended driver can do: pay, message GoSchool, or log out.
class SuspendedScreen extends StatelessWidget {
  const SuspendedScreen({super.key});

  Future<void> _check(BuildContext context) async {
    final me = await run(context, () => api.get('/auth/me'));
    if (me == null || !context.mounted) return;
    if (me['user']['status'] == 'Suspended') {
      showMessage(context, tr('Still waiting for approval.'));
    } else {
      await enterApp(context, me['user']);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          actions: [
            IconButton(icon: const Icon(Icons.translate_rounded), tooltip: tr('Language'), onPressed: () => pickLanguage(context)),
            const NotificationsButton(),
            const SizedBox(width: 8),
          ],
        ),
        body: Loader<Map>(
          load: () async => await api.get('/driver/subscription') as Map,
          builder: (context, data) => PageList(
            children: [
              Text(tr('Your membership is suspended'), style: context.text.headlineMedium),
              const SizedBox(height: 6),
              Text(
                tr('Pay your GoSchool subscription to use the app again. GoSchool lets you back in when it approves your payment.'),
                style: context.text.bodyLarge!.copyWith(color: muted),
              ),
              const SizedBox(height: 16),
              _PayGoSchool(data: data, onSent: () {}),
              if (data['waiting'] != null) ...[
                const SizedBox(height: 8),
                BusyButton(onPressed: () => _check(context), label: tr('Check again')),
              ],
              const SizedBox(height: 4),
              TextButton(onPressed: () => logout(context), child: Text(tr('Log out'))),
            ],
          ),
        ),
      );
}
