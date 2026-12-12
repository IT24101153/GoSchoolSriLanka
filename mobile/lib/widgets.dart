import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api.dart';
import 'i18n.dart';
import 'theme.dart';

export 'i18n.dart';
export 'theme.dart';

Api get api => Api.instance;

/// The signed-in person's name, for the greeting.
final userName = ValueNotifier<String>('');

// --- Formatting ---

String ym(Object year, Object month) => '$year-${month.toString().padLeft(2, '0')}';
String hhmm(String time) => time.length >= 5 ? time.substring(0, 5) : time;

/// A server timestamp as the phone's local time, e.g. 07:21.
String clock(String iso) {
  final t = DateTime.parse(iso).toLocal();
  return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
}

/// 15000.0 -> "LKR 15,000"; cents only when there are some.
String money(Object? amount) {
  final value = num.tryParse('$amount') ?? 0;
  final digits = value.toStringAsFixed(value == value.roundToDouble() ? 0 : 2);
  return '${tr('LKR')} ${digits.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',')}';
}

String monthName(BuildContext context, int year, int month) => MaterialLocalizations.of(context).formatMonthYear(DateTime(year, month));

/// A date from the server, "2027-01-05", in the phone's language.
String date(BuildContext context, String ymd) => MaterialLocalizations.of(context).formatShortDate(DateTime.parse(ymd));

/// When a month's van fee is due, in words.
String feeWhen(BuildContext context, Map fee) => switch (fee['status']) {
      'Counting' => tr('The days are counted until the month ends.'),
      'Overdue' => tr('{n} days late. It was due on {date}.', {'n': fee['daysOverdue'], 'date': date(context, fee['dueOn'])}),
      _ => tr('Due on {date}', {'date': date(context, fee['dueOn'])}),
    };

/// "12 days × LKR 800", for a route paid by the day.
String daysTimesPrice(Map fee, Object? pricePerDay) => tr('{n} days × {price}', {'n': fee['days'], 'price': money(pricePerDay)});

num parseNum(String label, String text) {
  final value = num.tryParse(text.trim());
  if (value == null) throw ApiException(0, '${tr('Enter a number')}: $label');
  return value;
}

/// A sentence the user can act on, in their language.
String errorText(Object error) {
  if (error is ApiException) return trServer(error.message);
  if (error is IOException || error is TimeoutException) return tr('Cannot reach GoSchool. Check your internet connection and try again.');
  return tr('Something went wrong. Please try again.');
}

// --- Actions ---

Future<T?> open<T>(BuildContext context, Widget screen) => Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => screen));

void showMessage(BuildContext context, String message, {bool bad = false}) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(
    content: Row(
      children: [
        Icon(bad ? Icons.error_rounded : Icons.check_circle_rounded, color: bad ? const Color(0xFFFFB4AB) : const Color(0xFF7BE0B0)),
        const SizedBox(width: 12),
        Expanded(child: Text(message)),
      ],
    ),
  ));

/// Runs [action]; on failure shows the error as a snackbar and returns null.
Future<T?> run<T>(BuildContext context, Future<T> Function() action) async {
  try {
    return await action();
  } catch (e) {
    if (context.mounted) showMessage(context, errorText(e), bad: true);
    return null;
  }
}

Future<bool> confirm(BuildContext context, {required String title, String? body, required String action, bool danger = false}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        constraints: const BoxConstraints(minWidth: 280, maxWidth: 400),
        title: Text(title),
        content: body == null ? null : Text(body),
        // One above the other, so long Sinhala and Tamil words always fit.
        actions: [
          SizedBox(
            width: 400,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FilledButton(
                  style: danger ? FilledButton.styleFrom(backgroundColor: Tone.bad.color) : null,
                  onPressed: () => Navigator.pop(context, true),
                  child: Text(action),
                ),
                const SizedBox(height: 4),
                TextButton(onPressed: () => Navigator.pop(context, false), child: Text(tr('Cancel'))),
              ],
            ),
          ),
        ],
      ),
    ) ??
    false;

/// Opens the phone's dialler; a device that cannot call gets the number to read instead.
Future<void> callPhone(BuildContext context, String phone) async {
  try {
    if (await launchUrl(Uri(scheme: 'tel', path: phone))) return;
  } on PlatformException catch (_) {}
  if (context.mounted) showMessage(context, phone);
}

/// Opens a web page or another app; when nothing can, shows the link so it can be copied.
Future<void> openLink(BuildContext context, Uri uri) async {
  try {
    if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
  } on PlatformException catch (_) {}
  if (context.mounted) showMessage(context, '$uri');
}

/// A payment's invoice, a page the server makes, in the browser.
Future<void> openInvoice(BuildContext context, String path) => openLink(context, Uri.parse(Api.origin + path));

/// A WhatsApp chat with [number] (digits with the country code), with [message] already typed.
/// Spaces go as %20, not +, so the message arrives the way it was written.
Uri whatsAppUri(String number, [String? message]) =>
    Uri.parse('https://wa.me/$number${message == null ? '' : '?text=${Uri.encodeComponent(message)}'}');

Future<void> openWhatsApp(BuildContext context, String number, [String? message]) => openLink(context, whatsAppUri(number, message));

class WhatsAppButton extends StatelessWidget {
  const WhatsAppButton({super.key, required this.name, required this.number, this.message});
  final String name;
  final String number;
  final String? message;

  @override
  Widget build(BuildContext context) => number.isEmpty
      ? const SizedBox.shrink()
      : IconButton(
          style: IconButton.styleFrom(
            backgroundColor: Tone.good.fill,
            foregroundColor: Tone.good.color,
            minimumSize: const Size.square(48),
          ),
          icon: const Icon(Icons.chat_rounded),
          tooltip: tr('WhatsApp {name}', {'name': name}),
          onPressed: () => openWhatsApp(context, number, message),
        );
}

/// WhatsApp and call buttons for one person.
class ContactButtons extends StatelessWidget {
  const ContactButtons({super.key, required this.name, required this.phone, this.whatsApp});
  final String name;
  final String phone;
  final String? whatsApp;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if ((whatsApp ?? '').isNotEmpty) ...[WhatsAppButton(name: name, number: whatsApp!), const SizedBox(width: 8)],
          CallButton(name: name, phone: phone),
        ],
      );
}

class CallButton extends StatelessWidget {
  const CallButton({super.key, required this.name, required this.phone});
  final String name;
  final String phone;

  @override
  Widget build(BuildContext context) => IconButton(
        style: IconButton.styleFrom(
          backgroundColor: Tone.good.fill,
          foregroundColor: Tone.good.color,
          minimumSize: const Size.square(48),
        ),
        icon: const Icon(Icons.call_rounded),
        tooltip: tr('Call {name}', {'name': name}),
        onPressed: () => callPhone(context, phone),
      );
}

/// Button for an async action: shows a spinner and ignores taps until [onPressed] finishes.
class BusyButton extends StatefulWidget {
  const BusyButton({super.key, required this.onPressed, required this.label, this.icon, this.color, this.outlined = false});
  final Future<void> Function()? onPressed;
  final String label;
  final IconData? icon;
  final Color? color;
  final bool outlined;

  @override
  State<BusyButton> createState() => _BusyButtonState();
}

class _BusyButtonState extends State<BusyButton> {
  bool _busy = false;

  Future<void> _run() async {
    setState(() => _busy = true);
    try {
      await widget.onPressed!();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final onPressed = _busy || widget.onPressed == null ? null : _run;
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (_busy)
          const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.5))
        else if (widget.icon != null)
          Icon(widget.icon, size: 20),
        if (_busy || widget.icon != null) const SizedBox(width: 10),
        Flexible(child: Text(widget.label, textAlign: TextAlign.center)),
      ],
    );
    return widget.outlined
        ? OutlinedButton(style: OutlinedButton.styleFrom(foregroundColor: widget.color), onPressed: onPressed, child: content)
        : FilledButton(style: FilledButton.styleFrom(backgroundColor: widget.color), onPressed: onPressed, child: content);
  }
}

/// Two buttons side by side, or stacked when large text or a long language needs the room.
class ButtonPair extends StatelessWidget {
  const ButtonPair(this.first, this.second, {super.key});
  final Widget first;
  final Widget second;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) => box.maxWidth / MediaQuery.textScalerOf(context).scale(1) < 260
            ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [second, const SizedBox(height: 8), first])
            : IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [Expanded(child: first), const SizedBox(width: 10), Expanded(child: second)],
                ),
              ),
      );
}

// --- Layout pieces ---

double _sidePadding(BoxConstraints box) => max(16, (box.maxWidth - 640) / 2);

/// Scrolling page body: one column that never grows wider than is comfortable to read on a tablet.
class PageList extends StatelessWidget {
  const PageList({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) => ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(_sidePadding(box), 8, _sidePadding(box), 24 + MediaQuery.paddingOf(context).bottom),
          children: children,
        ),
      );
}

/// Full-width bar under a page for its one main action.
class BottomAction extends StatelessWidget {
  const BottomAction({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: line))),
        child: SafeArea(
          top: false,
          child: LayoutBuilder(
            builder: (context, box) => Padding(padding: EdgeInsets.symmetric(horizontal: _sidePadding(box), vertical: 12), child: child),
          ),
        ),
      );
}

/// White rounded card; [onTap] makes the whole card a button.
class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.onTap, this.padding = const EdgeInsets.all(16)});
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Material(
          color: Colors.white,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: const BorderSide(color: line)),
          child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
        ),
      );
}

/// List rows grouped in one card, with hairlines between them.
class TileGroup extends StatelessWidget {
  const TileGroup({super.key, required this.tiles});
  final List<Widget> tiles;

  @override
  Widget build(BuildContext context) => Panel(
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            for (final (i, tile) in tiles.indexed) ...[if (i > 0) const Divider(indent: 16, endIndent: 16), tile],
          ],
        ),
      );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.action});
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 12, 0, 8),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [Semantics(header: true, child: Text(text, style: context.text.titleMedium)), ?action],
        ),
      );
}

/// Tinted message: what is happening, in words, with an icon and a colour that agree.
class Notice extends StatelessWidget {
  const Notice({super.key, required this.tone, required this.icon, required this.title, this.body, this.action});
  final Tone tone;
  final IconData icon;
  final String title;
  final String? body;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: tone.fill, borderRadius: BorderRadius.circular(14)),
        child: Row(
          children: [
            Icon(icon, color: tone.color),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: context.text.titleMedium!.copyWith(color: tone.color)),
                  if (body != null) Text(body!),
                ],
              ),
            ),
            if (action != null) ...[const SizedBox(width: 8), action!],
          ],
        ),
      );
}

/// Status label: an icon, a word and a colour that always mean the same thing.
class Pill extends StatelessWidget {
  const Pill(this.tone, this.icon, this.label, {super.key});

  /// The label for an account, seat, payment or subscription status from the server.
  factory Pill.status(String status) => switch (status) {
        'Accepted' || 'Active' => Pill(Tone.good, Icons.check_circle_rounded, tr(status)),
        'Completed' || 'Paid' => Pill(Tone.good, Icons.check_circle_rounded, tr('Paid')),
        'NotActive' => Pill(Tone.bad, Icons.error_rounded, tr('Not paid')),
        'Counting' => Pill(Tone.calm, Icons.hourglass_top_rounded, tr('Counting')),
        'Declined' || 'Rejected' || 'Suspended' => Pill(Tone.bad, Icons.cancel_rounded, tr(status)),
        'Overdue' => Pill(Tone.bad, Icons.error_rounded, tr(status)),
        _ => Pill(Tone.wait, Icons.schedule_rounded, tr(status)),
      };

  final Tone tone;
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(color: tone.fill, borderRadius: BorderRadius.circular(999)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: tone.color),
            const SizedBox(width: 5),
            Flexible(child: Text(label, style: context.text.labelMedium!.copyWith(color: tone.color))),
          ],
        ),
      );
}

/// Small icon and a fact, e.g. a distance or the seats left.
class Fact extends StatelessWidget {
  const Fact(this.icon, this.text, {super.key});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 17, color: muted),
          const SizedBox(width: 6),
          Flexible(child: Text(text, style: context.text.bodyMedium!.copyWith(color: muted))),
        ],
      );
}

/// The van's registration, drawn like the number plate a parent looks for on the road.
class Plate extends StatelessWidget {
  const Plate(this.number, {super.key});
  final String number;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(color: van, borderRadius: BorderRadius.circular(6), border: Border.all(color: ink, width: 1.5)),
        child: Text(number, style: context.text.titleSmall!.copyWith(fontWeight: FontWeight.w700, letterSpacing: 0.6, height: 1.3)),
      );
}

class Person extends StatelessWidget {
  const Person(this.name, {super.key, this.radius = 22});
  final String name;
  final double radius;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: CircleAvatar(
          radius: radius,
          backgroundColor: tint,
          child: Text(
            name.isEmpty ? '?' : name.characters.first.toUpperCase(),
            textScaler: TextScaler.noScaling,
            style: TextStyle(fontSize: radius * 0.85, fontWeight: FontWeight.w700, color: brand, height: 1),
          ),
        ),
      );
}

/// Round icon, e.g. at the start of a row or in an empty state.
class RoundIcon extends StatelessWidget {
  const RoundIcon(this.icon, {super.key, this.radius = 22, this.tone = Tone.info});
  final IconData icon;
  final double radius;
  final Tone tone;

  @override
  Widget build(BuildContext context) => CircleAvatar(
        radius: radius,
        backgroundColor: tone.fill,
        child: Icon(icon, size: radius, color: tone.color),
      );
}

class Stars extends StatelessWidget {
  const Stars(this.rating, {super.key});

  /// {average, count} from the server.
  final Map rating;

  @override
  Widget build(BuildContext context) => rating['average'] == null
      ? Fact(Icons.star_outline_rounded, tr('No ratings yet'))
      : Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.star_rounded, size: 19, color: Color(0xFFE5A100)),
            const SizedBox(width: 4),
            Text('${rating['average']}', style: context.text.titleSmall),
            Flexible(child: Text(' (${rating['count']})', style: context.text.bodyMedium!.copyWith(color: muted))),
          ],
        );
}

/// Name with a line underneath and something at each end: the standard row for a person.
class PersonRow extends StatelessWidget {
  const PersonRow({super.key, required this.name, this.detail, this.trailing});
  final String name;
  final Widget? detail;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Person(name),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: context.text.titleMedium),
                if (detail != null)
                  DefaultTextStyle.merge(style: context.text.bodyMedium!.copyWith(color: muted), child: detail!),
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 8), trailing!],
        ],
      );
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, this.body, this.action});
  final IconData icon;
  final String title;
  final String? body;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 48),
        child: Column(
          children: [
            RoundIcon(icon, radius: 38),
            const SizedBox(height: 20),
            Text(title, textAlign: TextAlign.center, style: context.text.titleLarge),
            if (body != null) ...[
              const SizedBox(height: 6),
              Text(body!, textAlign: TextAlign.center, style: context.text.bodyLarge!.copyWith(color: muted)),
            ],
            if (action != null) ...[const SizedBox(height: 20), action!],
          ],
        ),
      );
}

/// Grey blocks in the shape of cards while a page loads.
class SkeletonList extends StatefulWidget {
  const SkeletonList({super.key});

  @override
  State<SkeletonList> createState() => _SkeletonListState();
}

class _SkeletonListState extends State<SkeletonList> with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    MediaQuery.disableAnimationsOf(context) ? _pulse.stop() : _pulse.repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
        label: tr('Loading…'),
        child: FadeTransition(
          opacity: Tween(begin: 1.0, end: 0.45).animate(_pulse),
          child: PageList(
            children: [
              for (final height in const [132.0, 96.0, 96.0, 96.0])
                Container(
                  height: height,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(color: const Color(0xFFE3E9F3), borderRadius: BorderRadius.circular(20)),
                ),
            ],
          ),
        ),
      );
}

/// The ride in three steps, with the van on the current one. [step] is 1 on the way, 2 picked up or 3 dropped off.
class JourneyStrip extends StatelessWidget {
  const JourneyStrip({super.key, required this.step, this.onBlue = false});
  final int step;
  final bool onBlue;

  @override
  Widget build(BuildContext context) {
    final labels = [tr('On the way'), tr('Picked up'), tr('Dropped off')];
    final done = onBlue ? Colors.white : const Color(0xFF1E8E5E);
    final todo = onBlue ? const Color(0xFF6E90DA) : line;
    Widget rail(bool visible, bool passed) => Expanded(
          child: visible ? ColoredBox(color: passed ? done : todo, child: const SizedBox(height: 4)) : const SizedBox.shrink(),
        );
    Widget dot(int i) {
      if (i + 1 < step || (step == 3 && i == 2)) {
        return CircleAvatar(radius: 13, backgroundColor: done, child: Icon(Icons.check_rounded, size: 18, color: onBlue ? brand : Colors.white));
      }
      if (i + 1 == step) return const CircleAvatar(radius: 18, backgroundColor: van, child: Icon(Icons.airport_shuttle_rounded, size: 22, color: ink));
      return Container(
        width: 16,
        height: 16,
        decoration: BoxDecoration(
          color: onBlue ? brand : Colors.white,
          shape: BoxShape.circle,
          border: Border.all(color: onBlue ? todo : const Color(0xFFB9C5D8), width: 2),
        ),
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < 3; i++)
          Expanded(
            child: Column(
              children: [
                SizedBox(height: 36, child: Row(children: [rail(i > 0, i < step), dot(i), rail(i < 2, i + 1 < step)])),
                const SizedBox(height: 6),
                Text(
                  labels[i],
                  textAlign: TextAlign.center,
                  style: context.text.labelMedium!.copyWith(
                    color: i < step ? (onBlue ? Colors.white : ink) : (onBlue ? const Color(0xFFD3DFFA) : muted),
                    fontWeight: i + 1 == step ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// A route's stops in order, joined by a line like a timetable.
class StopList extends StatelessWidget {
  const StopList({super.key, required this.stops, this.trailing});
  final List stops;
  final Widget Function(Map stop)? trailing;

  @override
  Widget build(BuildContext context) {
    final timeWidth = MediaQuery.textScalerOf(context).scale(48);
    return Column(
      children: [
        for (final (i, s) in stops.indexed)
          Stack(
            children: [
              Positioned(
                left: timeWidth + 15,
                top: i == 0 ? 20 : 0,
                bottom: i == stops.length - 1 ? null : 0,
                height: i == stops.length - 1 ? 20 : null,
                child: stops.length == 1 ? const SizedBox.shrink() : const ColoredBox(color: Color(0xFFC5D0E2), child: SizedBox(width: 2)),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: timeWidth, child: Text(hhmm(s['arrivalTime']), style: context.text.titleSmall!.copyWith(height: 1.4))),
                    Container(
                      margin: const EdgeInsets.fromLTRB(9, 3, 14, 0),
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: brand, width: 4)),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(s['school'], style: context.text.titleSmall!.copyWith(height: 1.4)),
                          Text(s['pickupAddress'], style: context.text.bodyMedium!.copyWith(color: muted)),
                        ],
                      ),
                    ),
                    if (trailing != null) trailing!(s),
                  ],
                ),
              ),
            ],
          ),
      ],
    );
  }
}

/// Month stepper; [shift] receives -1 or +1.
class MonthStepper extends StatelessWidget {
  const MonthStepper({super.key, required this.month, required this.shift});
  final DateTime month;
  final void Function(int months) shift;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          IconButton(icon: const Icon(Icons.chevron_left_rounded), tooltip: tr('Previous month'), onPressed: () => shift(-1)),
          Expanded(
            child: Text(
              monthName(context, month.year, month.month),
              textAlign: TextAlign.center,
              style: context.text.titleMedium,
            ),
          ),
          IconButton(icon: const Icon(Icons.chevron_right_rounded), tooltip: tr('Next month'), onPressed: () => shift(1)),
        ],
      );
}

/// A large tappable choice, ticked when selected.
class Choice extends StatelessWidget {
  const Choice({super.key, required this.selected, required this.onTap, required this.title, this.detail, this.leading});
  final bool selected;
  final VoidCallback onTap;
  final String title;
  final String? detail;
  final Widget? leading;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Semantics(
          inMutuallyExclusiveGroup: true,
          checked: selected,
          child: Material(
            color: selected ? const Color(0xFFF5F9FF) : Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: selected ? brand : const Color(0xFFC5D0E2), width: selected ? 2 : 1),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    if (leading != null) ...[leading!, const SizedBox(width: 12)],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title, style: context.text.titleMedium),
                          if (detail != null) Text(detail!, style: context.text.bodyMedium!.copyWith(color: muted)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(
                      selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                      color: selected ? brand : fieldLine,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}

/// Photo from the server, decoded at the size it is shown to save memory.
class NetPhoto extends StatelessWidget {
  const NetPhoto(this.url, {super.key, required this.height, this.fit = BoxFit.cover});
  final String url;
  final double height;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final pixels = (height * MediaQuery.devicePixelRatioOf(context) / 100).ceil() * 100;
    return Image.network(
      // Asks Cloudinary for a copy no bigger than it will be shown, which saves mobile data.
      url.replaceFirst('/image/upload/', '/image/upload/c_limit,f_auto,q_auto,h_$pixels/'),
      height: height,
      width: double.infinity,
      fit: fit,
      cacheHeight: pixels,
      errorBuilder: (context, _, _) => Container(
        height: height,
        color: tint,
        alignment: Alignment.center,
        child: const Icon(Icons.image_not_supported_outlined, color: muted),
      ),
    );
  }
}

// --- Forms ---

String? isNumber(String text) => num.tryParse(text) == null ? tr('Enter a number') : null;
String? isPassword(String text) => text.length < 6 ? tr('Use at least 6 characters') : null;
String? isEmail(String text) => text.contains('@') ? null : tr('Enter a valid email address');

/// Label above a form control, so long Sinhala and Tamil labels never get cut off.
class Labelled extends StatelessWidget {
  const Labelled(this.label, {super.key, required this.child, this.optional = false});
  final String label;
  final Widget child;
  final bool optional;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 2, bottom: 6),
              child: optional
                  ? Text.rich(TextSpan(text: label, style: context.text.titleSmall, children: [
                      TextSpan(text: ' (${tr('optional')})', style: context.text.bodySmall),
                    ]))
                  : Text(label, style: context.text.titleSmall),
            ),
            child,
          ],
        ),
      );
}

Widget field(
  TextEditingController controller,
  String label, {
  TextInputType? keyboard,
  bool obscure = false,
  bool optional = false,
  int lines = 1,
  List<String>? autofill,
  TextCapitalization capitals = TextCapitalization.none,
  String? Function(String text)? check,
  VoidCallback? onDone,
  String? hint,
}) {
  final input = _Input(
    hint: hint,
    controller: controller,
    keyboard: keyboard,
    obscure: obscure,
    optional: optional,
    lines: lines,
    autofill: autofill,
    capitals: capitals,
    check: check,
    onDone: onDone,
  );
  final labelled = Labelled(label, optional: optional, child: input);
  // Screen readers hear the label as part of the box; a password keeps its own show/hide button.
  return obscure ? labelled : MergeSemantics(child: labelled);
}

class _Input extends StatefulWidget {
  const _Input({
    this.hint,
    required this.controller,
    required this.keyboard,
    required this.obscure,
    required this.optional,
    required this.lines,
    required this.autofill,
    required this.capitals,
    required this.check,
    required this.onDone,
  });
  final TextEditingController controller;
  final TextInputType? keyboard;
  final bool obscure;
  final bool optional;
  final int lines;
  final List<String>? autofill;
  final TextCapitalization capitals;
  final String? Function(String text)? check;
  final VoidCallback? onDone;
  final String? hint;

  @override
  State<_Input> createState() => _InputState();
}

class _InputState extends State<_Input> {
  late bool _hidden = widget.obscure;

  String? _validate(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return widget.optional ? null : tr('This is required');
    return widget.check?.call(text);
  }

  @override
  Widget build(BuildContext context) => TextFormField(
        controller: widget.controller,
        keyboardType: widget.keyboard,
        obscureText: _hidden,
        autofillHints: widget.autofill,
        textCapitalization: widget.capitals,
        autocorrect: widget.keyboard == null && !widget.obscure,
        maxLines: widget.lines,
        textInputAction: widget.lines > 1 ? TextInputAction.newline : (widget.onDone == null ? TextInputAction.next : TextInputAction.done),
        onFieldSubmitted: widget.onDone == null ? null : (_) => widget.onDone!(),
        validator: _validate,
        // Errors appear on submit, then clear as soon as the field is fixed.
        autovalidateMode: AutovalidateMode.onUserInteractionIfError,
        style: context.text.bodyLarge,
        decoration: InputDecoration(
          helperText: widget.hint,
          helperMaxLines: 3,
          suffixIcon: widget.obscure
              ? IconButton(
                  icon: Icon(_hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined, color: muted),
                  tooltip: _hidden ? tr('Show password') : tr('Hide password'),
                  onPressed: () => setState(() => _hidden = !_hidden),
                )
              : null,
        ),
      );
}

/// A screen with a form: checks every field, then runs [onSubmit] from the button at the end.
class FormPage extends StatefulWidget {
  const FormPage({super.key, required this.title, required this.children, required this.submit, required this.onSubmit, this.footer = const []});
  final String title;
  final List<Widget> children;
  final String submit;
  final Future<void> Function() onSubmit;
  final List<Widget> footer;

  @override
  State<FormPage> createState() => _FormPageState();
}

class _FormPageState extends State<FormPage> {
  final _form = GlobalKey<FormState>();

  Future<void> _submit() async {
    final invalid = _form.currentState!.validateGranularly();
    if (invalid.isEmpty) return widget.onSubmit();
    await Scrollable.ensureVisible(invalid.first.context, alignment: 0.3, duration: const Duration(milliseconds: 250));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.title)),
        body: SafeArea(
          child: LayoutBuilder(
            // Not a lazy list: a field scrolled out of a lazy list would skip validation.
            builder: (context, box) => SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(_sidePadding(box), 12, _sidePadding(box), 24),
              child: AutofillGroup(
                child: Form(
                  key: _form,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ...widget.children,
                      const SizedBox(height: 8),
                      BusyButton(onPressed: _submit, label: widget.submit),
                      ...widget.footer,
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}

// --- Loading ---

/// Loads data and renders it: grey blocks at first, then the old data stays on screen while it refreshes.
/// Reloads by itself when something changes on the server through this app, and every [every] if given.
class Loader<T> extends StatefulWidget {
  const Loader({super.key, required this.load, required this.builder, this.every});
  final Future<T> Function() load;
  final Widget Function(BuildContext context, T data) builder;
  final Duration? every;

  @override
  State<Loader<T>> createState() => _LoaderState<T>();
}

class _LoaderState<T> extends State<Loader<T>> {
  T? _data;
  Object? _error;
  bool _visible = true;
  bool _stale = false;
  int _latest = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    api.changes.addListener(_changed);
    if (widget.every != null) {
      _timer = Timer.periodic(widget.every!, (_) {
        final state = WidgetsBinding.instance.lifecycleState;
        if (_visible && (state == null || state == AppLifecycleState.resumed)) _load();
      });
    }
    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Off while this tab is hidden or another screen covers it; catch up on coming back.
    _visible = TickerMode.valuesOf(context).enabled;
    if (_visible && _stale) _load();
  }

  @override
  void dispose() {
    api.changes.removeListener(_changed);
    _timer?.cancel();
    super.dispose();
  }

  void _changed() => _visible ? _load() : _stale = true;

  Future<void> _load({bool asked = false}) async {
    final run = ++_latest;
    _stale = false;
    try {
      final data = await widget.load();
      if (!mounted || run != _latest) return;
      setState(() {
        _data = data;
        _error = null;
      });
    } catch (e) {
      if (!mounted || run != _latest) return;
      if (_data == null) setState(() => _error = e);
      if (_data != null && asked) showMessage(context, errorText(e), bad: true);
    }
  }

  void _retry() {
    setState(() => _error = null);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    if (data != null) {
      return RefreshIndicator(onRefresh: () => _load(asked: true), child: widget.builder(context, data));
    }
    if (_error != null) return ErrorPage(error: _error!, retry: _retry);
    return const SkeletonList();
  }
}

class ErrorPage extends StatelessWidget {
  const ErrorPage({super.key, required this.error, required this.retry});
  final Object error;
  final VoidCallback retry;

  @override
  Widget build(BuildContext context) => PageList(
        children: [
          EmptyState(
            icon: Icons.cloud_off_rounded,
            title: errorText(error),
            action: FilledButton(onPressed: retry, child: Text(tr('Try again'))),
          ),
        ],
      );
}

// --- Signed-in frame ---

class HomeTab {
  const HomeTab(this.label, this.icon, this.selectedIcon, this.body);
  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final Widget body;
}

/// Title bar, tabs and bottom navigation shared by drivers and parents; a side rail on tablets.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.tabs});
  final List<HomeTab> tabs;

  static _HomeShellState? _shown;

  /// Goes back to the home screen and switches to [tab].
  static void go(BuildContext context, int tab) {
    Navigator.of(context).popUntil((route) => route.isFirst);
    _shown?._go(tab);
  }

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;
  final _opened = {0}; // tabs load the first time they are opened, then stay as they were left
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    HomeShell._shown = this;
    refreshUnread();
    api.changes.addListener(refreshUnread);
    _timer = Timer.periodic(const Duration(minutes: 1), (_) => refreshUnread());
  }

  @override
  void dispose() {
    if (HomeShell._shown == this) HomeShell._shown = null;
    _timer.cancel();
    api.changes.removeListener(refreshUnread);
    super.dispose();
  }

  void _go(int tab) => setState(() {
        _tab = tab;
        _opened.add(tab);
      });

  Widget _greeting(BuildContext context) {
    final hour = DateTime.now().hour;
    return ValueListenableBuilder(
      valueListenable: userName,
      builder: (context, name, _) {
        final first = {'name': name.split(' ').first};
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              hour < 12 ? tr('Good morning, {name}', first) : (hour < 17 ? tr('Good afternoon, {name}', first) : tr('Good evening, {name}', first)),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(MaterialLocalizations.of(context).formatFullDate(DateTime.now()), maxLines: 1, style: context.text.bodySmall),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 720;
    final body = Stack(
      fit: StackFit.expand,
      children: [
        for (final (i, tab) in widget.tabs.indexed)
          if (_opened.contains(i)) Offstage(offstage: i != _tab, child: TickerMode(enabled: i == _tab, child: tab.body)),
      ],
    );
    return PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _go(0);
      },
      child: Scaffold(
        appBar: AppBar(
          toolbarHeight: 68,
          title: _tab == 0 ? _greeting(context) : Text(widget.tabs[_tab].label),
          actions: const [NotificationsButton(), SizedBox(width: 8)],
        ),
        body: wide
            ? Row(
                children: [
                  NavigationRail(
                    selectedIndex: _tab,
                    onDestinationSelected: _go,
                    labelType: NavigationRailLabelType.all,
                    destinations: [
                      for (final t in widget.tabs)
                        NavigationRailDestination(icon: Icon(t.icon), selectedIcon: Icon(t.selectedIcon), label: Text(t.label)),
                    ],
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(child: body),
                ],
              )
            : body,
        bottomNavigationBar: wide
            ? null
            : DecoratedBox(
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: line))),
                child: NavigationBar(
                  selectedIndex: _tab,
                  onDestinationSelected: _go,
                  destinations: [
                    for (final t in widget.tabs) NavigationDestination(icon: Icon(t.icon), selectedIcon: Icon(t.selectedIcon), label: t.label),
                  ],
                ),
              ),
      ),
    );
  }
}

// --- Notifications ---

/// Unread notifications, for the badge on the bell.
final unread = ValueNotifier<int>(0);

Future<void> refreshUnread() async {
  if (api.token == null) return;
  try {
    unread.value = (await api.get('/notifications') as List).where((n) => n['isRead'] != true).length;
  } catch (_) {} // only a badge: the notifications screen shows real errors
}

class NotificationsButton extends StatelessWidget {
  const NotificationsButton({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: unread,
        builder: (context, count, _) => IconButton(
          icon: Badge(isLabelVisible: count > 0, label: Text('$count'), child: const Icon(Icons.notifications_outlined, size: 26)),
          tooltip: tr('Notifications'),
          onPressed: () => open(context, const NotificationsScreen()),
        ),
      );
}

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  Future<void> _read(BuildContext context, Iterable items) async {
    await run(context, () => Future.wait([for (final n in items) api.post('/notifications/${n['id']}/read', null, true)]));
    api.changes.value++;
  }

  static IconData _icon(String message) {
    final m = message.toLowerCase();
    if (m.contains('paid') || m.contains('payment') || m.contains('lkr') || m.contains('transfer')) return Icons.payments_outlined;
    if (m.contains('picked up') || m.contains('dropped off') || m.contains('started route')) return Icons.airport_shuttle_outlined;
    if (m.contains('seat')) return Icons.event_seat_outlined;
    if (m.contains('rating')) return Icons.star_outline_rounded;
    return Icons.notifications_outlined;
  }

  String _day(BuildContext context, DateTime date) {
    final now = DateTime.now();
    final days = DateTime(now.year, now.month, now.day).difference(DateTime(date.year, date.month, date.day)).inDays;
    return days == 0 ? tr('Today') : (days == 1 ? tr('Yesterday') : MaterialLocalizations.of(context).formatFullDate(date));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr('Notifications'))),
        body: Loader<dynamic>(
          load: () => api.get('/notifications'),
          builder: (context, data) {
            final items = data as List;
            if (items.isEmpty) {
              return PageList(children: [
                EmptyState(icon: Icons.notifications_none_rounded, title: tr('No notifications'), body: tr('News about rides and payments shows up here.')),
              ]);
            }
            final fresh = items.where((n) => n['isRead'] != true);
            final days = <String, List>{};
            for (final n in items) {
              days.putIfAbsent(_day(context, DateTime.parse(n['createdAt']).toLocal()), () => []).add(n);
            }
            return PageList(
              children: [
                if (fresh.isNotEmpty)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () => _read(context, fresh.toList()),
                      icon: const Icon(Icons.done_all_rounded),
                      label: Text(tr('Mark all as read')),
                    ),
                  ),
                for (final day in days.entries) ...[
                  SectionTitle(day.key),
                  TileGroup(
                    tiles: [
                      for (final n in day.value)
                        ListTile(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                          leading: RoundIcon(_icon(n['message']), tone: n['isRead'] == true ? Tone.calm : Tone.info),
                          title: Text(
                            trServer(n['message']),
                            style: n['isRead'] == true ? context.text.bodyLarge : context.text.titleMedium,
                          ),
                          subtitle: Text(clock(n['createdAt'])),
                          trailing: n['isRead'] == true ? null : const CircleAvatar(radius: 5, backgroundColor: brand),
                          onTap: n['isRead'] == true ? null : () => _read(context, [n]),
                        ),
                    ],
                  ),
                ],
              ],
            );
          },
        ),
      );
}
