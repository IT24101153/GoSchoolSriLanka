import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'auth_screens.dart';
import 'map_screens.dart';
import 'subscription_screens.dart';
import 'widgets.dart';

class DriverHome extends StatelessWidget {
  const DriverHome({super.key});

  @override
  Widget build(BuildContext context) => HomeShell(
        tabs: [
          HomeTab(tr('Today'), Icons.today_outlined, Icons.today_rounded, const _TodayTab()),
          HomeTab(tr('Students'), Icons.groups_outlined, Icons.groups_rounded, const _StudentsTab()),
          HomeTab(tr('Payments'), Icons.payments_outlined, Icons.payments_rounded, const _PaymentsTab()),
          HomeTab(tr('Profile'), Icons.person_outline_rounded, Icons.person_rounded, const _ProfileTab()),
        ],
      );
}

String _studentCount(int n) => n == 1 ? tr('1 student') : tr('{n} students', {'n': n});

// --- Today ---

class _TodayTab extends StatelessWidget {
  const _TodayTab();

  @override
  Widget build(BuildContext context) => Loader<List>(
        load: () => Future.wait([
          api.get('/driver/me'),
          api.get('/driver/routes'),
          api.get('/driver/applications?status=Accepted'),
          api.get('/driver/payments'),
          api.get('/driver/trip'),
        ]),
        builder: (context, data) {
          final [me as Map, routes as List, riders as List, payments as Map, trip as Map] = data;
          final current = routes.where((r) => r['id'] == me['tripRouteId']).firstOrNull;
          final requests = me['pendingRequests'] as int;
          final hasStops = routes.any((r) => (r['stops'] as List).isNotEmpty);
          final hasBank = '${me['bank']['bankAccountNumber'] ?? ''}'.isNotEmpty;
          final late = me['subscription']?['daysOverdue'] as int?;
          return PageList(
            children: [
              if (me['subscription']?['status'] == 'NotActive')
                Panel(
                  padding: EdgeInsets.zero,
                  onTap: () => _payGoSchool(context),
                  child: Notice(
                    tone: Tone.bad,
                    icon: Icons.error_rounded,
                    title: tr('Pay your GoSchool subscription'),
                    body: late == null ? tr('Tap to pay') : tr('{n} days late. Tap to pay.', {'n': late}),
                    action: const Icon(Icons.chevron_right_rounded),
                  ),
                ),
              if (current != null) _TripBanner(route: current, riders: trip['students']),
              if (requests > 0)
                Panel(
                  padding: EdgeInsets.zero,
                  onTap: () => HomeShell.go(context, 1),
                  child: Notice(
                    tone: Tone.wait,
                    icon: Icons.mark_email_unread_rounded,
                    title: requests == 1 ? tr('1 new seat request') : tr('{n} new seat requests', {'n': requests}),
                    body: tr('Tap to answer'),
                    action: const Icon(Icons.chevron_right_rounded),
                  ),
                ),
              if (!hasStops || !hasBank) _SetupCard(route: routes.firstOrNull, hasStops: hasStops, bank: me['bank'], hasBank: hasBank),
              SectionTitle(
                tr('My routes'),
                action: routes.isEmpty
                    ? null
                    : TextButton.icon(
                        onPressed: () => open(context, const RouteForm()),
                        icon: const Icon(Icons.add_rounded),
                        label: Text(tr('Add')),
                      ),
              ),
              if (routes.isEmpty)
                EmptyState(
                  icon: Icons.alt_route_rounded,
                  title: tr('No routes yet'),
                  body: tr('Parents find you by your routes and stops.'),
                  action: FilledButton.icon(
                    onPressed: () => open(context, const RouteForm()),
                    icon: const Icon(Icons.add_rounded),
                    label: Text(tr('Add route')),
                  ),
                ),
              for (final r in routes)
                _RouteCard(r, riders: riders.where((a) => a['route']['id'] == r['id']).length, canStart: current == null),
              SectionTitle(tr('This month')),
              _MonthSummary(me: me, payments: payments['items']),
            ],
          );
        },
      );
}

Future<void> _payGoSchool(BuildContext context) async {
  final data = await run(context, () => api.get('/driver/subscription'));
  if (data != null && context.mounted) await open(context, SubscriptionPayScreen(data: data));
}

/// The trip under way, as the first thing on the screen.
class _TripBanner extends StatelessWidget {
  const _TripBanner({required this.route, required this.riders});
  final Map route;
  final List riders;

  @override
  Widget build(BuildContext context) {
    final inVan = riders.where((r) => r['lastEvent'] == 'PickedUp').length;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: brand,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const CircleAvatar(radius: 24, backgroundColor: van, child: Icon(Icons.airport_shuttle_rounded, color: ink)),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(tr('Trip in progress'), style: context.text.titleLarge!.copyWith(color: Colors.white)),
                        Text(route['name'], style: const TextStyle(color: Colors.white)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                tr('{n} of {total} in the van now', {'n': inVan, 'total': riders.length}),
                style: context.text.titleMedium!.copyWith(color: Colors.white),
              ),
              const SizedBox(height: 16),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: brand),
                onPressed: () => open(context, const TripScreen()),
                child: Text(tr('Continue trip')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// What a new driver still has to do before parents can find and pay them.
class _SetupCard extends StatelessWidget {
  const _SetupCard({required this.route, required this.hasStops, required this.bank, required this.hasBank});
  final Map? route;
  final bool hasStops;
  final Map bank;
  final bool hasBank;

  @override
  Widget build(BuildContext context) {
    Widget task(String label, bool done, Widget screen) => ListTile(
          leading: Icon(done ? Icons.check_circle_rounded : Icons.radio_button_off_rounded, color: done ? Tone.good.color : fieldLine),
          title: Text(label, style: context.text.titleMedium!.copyWith(color: done ? muted : ink)),
          trailing: done ? null : const Icon(Icons.chevron_right_rounded, color: muted),
          onTap: done ? null : () => open(context, screen),
        );
    return Panel(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: Text(tr('Get ready for your first students'), style: context.text.titleLarge),
          ),
          task(tr('Add a route'), route != null, const RouteForm()),
          task(tr('Add pickup stops'), hasStops, route == null ? const RouteForm() : RouteScreen(id: route!['id'])),
          task(tr('Add your bank details'), hasBank, BankScreen(bank: bank)),
          const SizedBox(height: 6),
        ],
      ),
    );
  }
}

class _RouteCard extends StatelessWidget {
  const _RouteCard(this.route, {required this.riders, required this.canStart});
  final Map route;
  final int riders;
  final bool canStart;

  Future<void> _start(BuildContext context) async {
    if (await run(context, () => api.post('/driver/trip/start', {'routeId': route['id']})) == null || !context.mounted) return;
    open(context, const TripScreen());
  }

  @override
  Widget build(BuildContext context) {
    final stops = route['stops'] as List;
    return Panel(
      onTap: () => open(context, RouteScreen(id: route['id'])),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const RoundIcon(Icons.alt_route_rounded),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(route['name'], style: context.text.titleMedium),
                    if (stops.isNotEmpty)
                      Text(
                        tr('Starts at {time}', {'time': hhmm(stops.first['arrivalTime'])}),
                        style: context.text.bodyMedium!.copyWith(color: muted),
                      ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: muted),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 18,
            runSpacing: 6,
            children: [
              Fact(Icons.groups_rounded, _studentCount(riders)),
              Fact(Icons.place_rounded, stops.length == 1 ? tr('1 stop') : tr('{n} stops', {'n': stops.length})),
            ],
          ),
          if (canStart && stops.isNotEmpty) ...[
            const SizedBox(height: 14),
            BusyButton(onPressed: () => _start(context), icon: Icons.play_arrow_rounded, label: tr('Start trip')),
          ],
        ],
      ),
    );
  }
}

class _MonthSummary extends StatelessWidget {
  const _MonthSummary({required this.me, required this.payments});
  final Map me;
  final List payments;

  @override
  Widget build(BuildContext context) {
    final capacity = me['vehicle']?['capacity'] as int? ?? 0;
    final taken = me['acceptedSeats'] as int;
    final (collected, due) = _collected(payments);
    Widget meter(String label, String value, num part, num whole) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: context.text.bodyMedium!.copyWith(color: muted)),
            Text(value, style: context.text.titleMedium),
            const SizedBox(height: 8),
            LinearProgressIndicator(value: whole == 0 ? 0 : part / whole, minHeight: 8, borderRadius: BorderRadius.circular(4)),
          ],
        );
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          meter(tr('Seats taken'), tr('{n} of {total}', {'n': taken, 'total': capacity}), taken, capacity),
          const SizedBox(height: 18),
          meter(tr('Fees collected'), tr('{n} of {total}', {'n': money(collected), 'total': money(due)}), collected, due),
          const Divider(height: 33),
          Row(children: [Expanded(child: Text(tr('Rating from parents'))), Stars(me['rating'])]),
        ],
      ),
    );
  }
}

/// Money received and money expected for one month's payment items.
(num, num) _collected(List items) {
  num collected = 0, due = 0;
  for (final i in items) {
    due += i['amountDue'] as num;
    if (i['payment']?['status'] == 'Completed') collected += i['payment']['amount'] as num;
  }
  return (collected, due);
}

// --- Routes and stops ---

class RouteScreen extends StatelessWidget {
  const RouteScreen({super.key, required this.id});
  final int id;

  Future<void> _delete(BuildContext context, String name) async {
    final sure = await confirm(context, title: tr('Delete {name}?', {'name': name}), body: tr('All its stops are deleted too.'), action: tr('Delete'), danger: true);
    if (!sure || !context.mounted) return;
    if (await run(context, () => api.delete('/driver/routes/$id')) != null && context.mounted) Navigator.pop(context);
  }

  Future<void> _deleteStop(BuildContext context, Map stop) async {
    final sure = await confirm(context, title: tr('Delete this stop?'), body: stop['pickupAddress'], action: tr('Delete'), danger: true);
    if (sure && context.mounted) await run(context, () => api.delete('/driver/stops/${stop['id']}'));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr('Route'))),
        body: Loader<Map>(
          load: () async => (await api.get('/driver/routes') as List).firstWhere((r) => r['id'] == id) as Map,
          builder: (context, route) {
            final stops = route['stops'] as List;
            // After the last one, whatever numbers the driver chose.
            final next = stops.isEmpty ? 1 : (stops.last['sequence'] as int) + 1;
            return PageList(
              children: [
                Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(route['name'], style: context.text.titleLarge),
                      const SizedBox(height: 10),
                      Text(tr('{price} a month', {'price': money(route['pricePerMonth'])})),
                      Text(tr('{price} a day', {'price': money(route['pricePerDay'])}), style: context.text.bodyMedium!.copyWith(color: muted)),
                    ],
                  ),
                ),
                SectionTitle(tr('Pickup stops')),
                Panel(
                  padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (stops.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Text(tr('Add the places where you pick children up.'), style: context.text.bodyMedium!.copyWith(color: muted)),
                        ),
                      StopList(
                        stops: stops,
                        trailing: (stop) => PopupMenuButton<VoidCallback>(
                          icon: const Icon(Icons.more_vert_rounded, color: muted),
                          tooltip: tr('Edit or delete'),
                          onSelected: (action) => action(),
                          itemBuilder: (_) => [
                            PopupMenuItem(
                              value: () => open(context, StopForm(routeId: id, stop: stop, sequence: stop['sequence'])),
                              child: Text(tr('Edit stop')),
                            ),
                            PopupMenuItem(value: () => _deleteStop(context, stop), child: Text(tr('Delete stop'))),
                          ],
                        ),
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: () => open(context, StopForm(routeId: id, sequence: next)),
                          icon: const Icon(Icons.add_rounded),
                          label: Text(tr('Add stop')),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                TileGroup(
                  tiles: [
                    ListTile(
                      leading: const Icon(Icons.edit_outlined),
                      title: Text(tr('Edit name and prices')),
                      trailing: const Icon(Icons.chevron_right_rounded, color: muted),
                      onTap: () => open(context, RouteForm(route: route)),
                    ),
                    ListTile(
                      iconColor: Tone.bad.color,
                      leading: const Icon(Icons.delete_outline_rounded),
                      title: Text(tr('Delete route'), style: context.text.titleMedium!.copyWith(color: Tone.bad.color)),
                      onTap: () => _delete(context, route['name']),
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      );
}

class RouteForm extends StatefulWidget {
  const RouteForm({super.key, this.route});
  final Map? route;

  @override
  State<RouteForm> createState() => _RouteFormState();
}

class _RouteFormState extends State<RouteForm> {
  late final _name = TextEditingController(text: widget.route?['name'] ?? '');
  late final _day = TextEditingController(text: _plain(widget.route?['pricePerDay']));
  late final _month = TextEditingController(text: _plain(widget.route?['pricePerMonth']));
  late String _pricing = widget.route?['pricingType'] ?? 'Monthly';

  /// 800.0 -> "800", so the price opens the way the driver typed it.
  static String _plain(num? price) => price == null ? '' : (price == price.roundToDouble() ? '${price.round()}' : '$price');

  Future<void> _save() async {
    final route = widget.route;
    final body = {
      'name': _name.text.trim(),
      'pricePerDay': parseNum(tr('Price a day (LKR)'), _day.text),
      'pricePerMonth': parseNum(tr('Price a month (LKR)'), _month.text),
      'pricingType': _pricing,
    };
    final saved = await run(context, () => route == null ? api.post('/driver/routes', body) : api.put('/driver/routes/${route['id']}', body));
    if (saved == null || !mounted) return;
    // A new route is no use without stops, so carry straight on to them.
    route == null
        ? Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => RouteScreen(id: saved['id'])))
        : Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => FormPage(
        title: widget.route == null ? tr('Add route') : tr('Edit route'),
        submit: tr('Save'),
        onSubmit: _save,
        children: [
          field(_name, tr('Route name'), capitals: TextCapitalization.words),
          field(_month, tr('Price a month (LKR)'), keyboard: TextInputType.number, check: isNumber),
          field(_day, tr('Price a day (LKR)'), keyboard: TextInputType.number, check: isNumber),
          Labelled(
            tr('How do parents pay?'),
            child: Column(
              children: [
                Choice(
                  selected: _pricing == 'Monthly',
                  onTap: () => setState(() => _pricing = 'Monthly'),
                  title: tr('Monthly'),
                  detail: tr('The price a month, every month'),
                ),
                Choice(
                  selected: _pricing == 'Daily',
                  onTap: () => setState(() => _pricing = 'Daily'),
                  title: tr('By the day'),
                  detail: tr('The price a day for each day the child rode'),
                ),
              ],
            ),
          ),
        ],
      );
}

class StopForm extends StatefulWidget {
  const StopForm({super.key, required this.routeId, required this.sequence, this.stop});
  final int routeId;
  final int sequence;
  final Map? stop;

  @override
  State<StopForm> createState() => _StopFormState();
}

class _StopFormState extends State<StopForm> {
  late final _sequence = TextEditingController(text: '${widget.sequence}');
  late final _school = TextEditingController(text: widget.stop?['school'] ?? '');
  late final _address = TextEditingController(text: widget.stop?['pickupAddress'] ?? '');
  late LatLng? _at = latLngOf(widget.stop?['latitude'], widget.stop?['longitude']);
  late TimeOfDay _time = _parse(widget.stop?['arrivalTime']);

  static TimeOfDay _parse(String? time) {
    if (time == null) return const TimeOfDay(hour: 7, minute: 0);
    final parts = time.split(':');
    return TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1]));
  }

  String get _timeText => '${_time.hour.toString().padLeft(2, '0')}:${_time.minute.toString().padLeft(2, '0')}';

  Future<void> _save() async {
    final body = {
      'sequence': parseNum(tr('Stop number'), _sequence.text).toInt(),
      'school': _school.text.trim(),
      'pickupAddress': _address.text.trim(),
      'latitude': _at!.latitude,
      'longitude': _at!.longitude,
      'arrivalTime': _timeText,
    };
    final stop = widget.stop;
    final saved = await run(
      context,
      () => stop == null ? api.post('/driver/routes/${widget.routeId}/stops', body) : api.put('/driver/stops/${stop['id']}', body),
    );
    if (saved != null && mounted) Navigator.pop(context);
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _time,
      builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true), child: child!),
    );
    if (picked != null) setState(() => _time = picked);
  }

  @override
  Widget build(BuildContext context) => FormPage(
        title: widget.stop == null ? tr('Add stop') : tr('Edit stop'),
        submit: tr('Save'),
        onSubmit: _save,
        children: [
          field(_school, tr('School'), capitals: TextCapitalization.words),
          field(_address, tr('Pickup address'), capitals: TextCapitalization.words),
          LocationField(label: tr('Stop on the map'), value: _at, onChanged: (p) => setState(() => _at = p)),
          Labelled(
            tr('Time you arrive'),
            child: Material(
              color: Colors.white,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: fieldLine)),
              child: ListTile(
                leading: const Icon(Icons.schedule_rounded),
                title: Text(_timeText, style: context.text.titleMedium),
                trailing: const Icon(Icons.chevron_right_rounded, color: muted),
                onTap: _pickTime,
              ),
            ),
          ),
          field(_sequence, tr('Stop number'), keyboard: TextInputType.number, check: isNumber),
        ],
      );
}

// --- Students ---

class _StudentsTab extends StatefulWidget {
  const _StudentsTab();

  @override
  State<_StudentsTab> createState() => _StudentsTabState();
}

class _StudentsTabState extends State<_StudentsTab> {
  String? _chosen;

  @override
  Widget build(BuildContext context) => Loader<List>(
        load: () async => await api.get('/driver/applications') as List,
        builder: (context, apps) {
          int count(String status) => apps.where((a) => a['status'] == status).length;
          final status = _chosen ?? (count('Pending') > 0 ? 'Pending' : 'Accepted');
          final shown = apps.where((a) => a['status'] == status).toList();
          return PageList(
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (value, label) in [('Pending', tr('New requests')), ('Accepted', tr('My students')), ('Declined', tr('Declined'))])
                    ChoiceChip(
                      label: Text('$label (${count(value)})'),
                      selected: value == status,
                      onSelected: (_) => setState(() => _chosen = value),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              if (shown.isEmpty)
                EmptyState(
                  icon: Icons.groups_rounded,
                  title: switch (status) {
                    'Pending' => tr('No new requests'),
                    'Accepted' => tr('No students yet'),
                    _ => tr('No declined requests'),
                  },
                  body: status == 'Declined' ? null : tr('When a parent asks for a seat, you will see it here.'),
                ),
              for (final a in shown) _SeatCard(a),
            ],
          );
        },
      );
}

class _SeatCard extends StatelessWidget {
  const _SeatCard(this.seat);
  final Map seat;

  Future<void> _decline(BuildContext context) async {
    final sure = await confirm(
      context,
      title: tr('Decline this request?'),
      body: tr('We will tell {parent} that you cannot take {child}.', {'parent': seat['parent']['fullName'], 'child': seat['student']['name']}),
      action: tr('Decline'),
      danger: true,
    );
    if (sure && context.mounted) await run(context, () => api.post('/driver/applications/${seat['id']}/decline'));
  }

  Future<void> _accept(BuildContext context) async {
    if (await run(context, () => api.post('/driver/applications/${seat['id']}/accept')) != null && context.mounted) {
      showMessage(context, tr('{child} now rides with you', {'child': seat['student']['name']}));
    }
  }

  @override
  Widget build(BuildContext context) => Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PersonRow(
              name: seat['student']['name'],
              detail: Text(seat['student']['school']),
              trailing: ContactButtons(name: seat['parent']['fullName'], phone: seat['parent']['phoneNumber'], whatsApp: seat['parent']['whatsApp']),
            ),
            const SizedBox(height: 14),
            Fact(Icons.schedule_rounded, tr('Pickup at {time}', {'time': hhmm(seat['stop']['arrivalTime'])})),
            const SizedBox(height: 6),
            Fact(Icons.place_rounded, seat['stop']['pickupAddress']),
            const SizedBox(height: 6),
            Fact(Icons.alt_route_rounded, seat['route']['name']),
            const SizedBox(height: 6),
            Fact(Icons.person_rounded, tr('Parent: {name}', {'name': seat['parent']['fullName']})),
            if (seat['status'] == 'Pending') ...[
              const SizedBox(height: 16),
              ButtonPair(
                OutlinedButton(onPressed: () => _decline(context), child: Text(tr('Decline'), textAlign: TextAlign.center)),
                BusyButton(onPressed: () => _accept(context), icon: Icons.check_rounded, label: tr('Accept')),
              ),
            ],
          ],
        ),
      );
}

// --- Payments ---

class _PaymentsTab extends StatefulWidget {
  const _PaymentsTab();

  @override
  State<_PaymentsTab> createState() => _PaymentsTabState();
}

class _PaymentsTabState extends State<_PaymentsTab> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  Map<String, int> get _period => {'billingYear': _month.year, 'billingMonth': _month.month};

  Future<void> _remind() async {
    final result = await run(context, () => api.post('/driver/reminders'));
    if (result != null && mounted) showMessage(context, tr('Reminders sent: {n}', {'n': result['sent']}));
  }

  Future<void> _changeDay(Map item) async {
    final day = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('Which day of the month does {child} pay?', {'child': item['student']})),
        content: SingleChildScrollView(
          child: Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              for (var d = 1; d <= 28; d++)
                SizedBox.square(
                  dimension: 48,
                  child: d == item['paymentDay']
                      ? FilledButton(style: FilledButton.styleFrom(padding: EdgeInsets.zero), onPressed: () => Navigator.pop(context, d), child: Text('$d'))
                      : TextButton(style: TextButton.styleFrom(padding: EdgeInsets.zero), onPressed: () => Navigator.pop(context, d), child: Text('$d')),
                ),
            ],
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Cancel')))],
      ),
    );
    if (day == null || day == item['paymentDay'] || !mounted) return;
    await run(context, () => api.put('/driver/applications/${item['applicationId']}/payment-day', {'paymentDay': day}));
  }

  Future<void> _cash(Map item) async {
    final sure = await confirm(
      context,
      title: tr('Did you get {amount}?', {'amount': money(item['amountDue'])}),
      body: tr('This marks {child} as paid in cash for {month}.', {'child': item['student'], 'month': monthName(context, _month.year, _month.month)}),
      action: tr('Yes, I got it'),
    );
    if (sure && mounted) await run(context, () => api.post('/driver/payments', {'applicationId': item['applicationId'], ..._period}));
  }

  Widget _card(BuildContext context, Map item) {
    final payment = item['payment'] as Map?;
    final fee = item['fee'] as Map;
    final slip = payment?['slipImageUrl'] as String?;
    final parent = item['parent'] as Map;
    final detail = payment == null ? feeWhen(context, fee) : (payment['method'] == 'Bank' ? tr('Bank transfer') : tr('Cash'));
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PersonRow(
            name: item['student'],
            detail: Text(tr('Parent: {name}', {'name': parent['fullName']})),
            trailing: ContactButtons(name: parent['fullName'], phone: parent['phoneNumber'], whatsApp: parent['whatsApp']),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(money(payment?['amount'] ?? item['amountDue']), style: context.text.titleLarge),
                    if (fee['days'] != null) Text(daysTimesPrice(fee, item['pricePerDay']), style: context.text.bodyMedium!.copyWith(color: muted)),
                    Text(detail, style: context.text.bodyMedium!.copyWith(color: muted)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Flexible(child: Align(alignment: Alignment.centerRight, heightFactor: 1, child: Pill.status(fee['status']))),
            ],
          ),
          Row(
            children: [
              Expanded(child: Text(tr('Pays on day {n} of the month', {'n': item['paymentDay']}), style: context.text.bodyMedium!.copyWith(color: muted))),
              TextButton(onPressed: () => _changeDay(item), child: Text(tr('Change'))),
            ],
          ),
          if (payment?['invoiceUrl'] != null)
            OutlinedButton.icon(
              onPressed: () => openInvoice(context, payment!['invoiceUrl']),
              icon: const Icon(Icons.receipt_long_rounded),
              label: Text(tr('Invoice')),
            ),
          if (payment?['status'] == 'Pending') ...[
            if (slip != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Semantics(
                  button: true,
                  label: tr('See the bank slip'),
                  child: InkWell(
                    onTap: () => open(context, PhotoScreen(title: tr('Bank slip'), url: slip)),
                    child: ClipRRect(borderRadius: BorderRadius.circular(14), child: NetPhoto(slip, height: 150)),
                  ),
                ),
              ),
            const SizedBox(height: 14),
            BusyButton(
              color: Tone.good.color,
              icon: Icons.check_rounded,
              label: tr('Confirm payment'),
              onPressed: () => run(context, () => api.post('/driver/payments/${payment!['id']}/confirm')),
            ),
          ] else if (payment == null && fee['status'] != 'Counting') ...[
            const SizedBox(height: 14),
            BusyButton(outlined: true, icon: Icons.payments_outlined, label: tr('I got the cash'), onPressed: () => _cash(item)),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: MonthStepper(month: _month, shift: (m) => setState(() => _month = DateTime(_month.year, _month.month + m))),
          ),
          Expanded(
            child: Loader<Map>(
              key: ValueKey(_month),
              load: () async => await api.get('/driver/payments?year=${_month.year}&month=${_month.month}') as Map,
              builder: (context, data) {
                final items = data['items'] as List;
                if (items.isEmpty) {
                  return PageList(children: [
                    EmptyState(icon: Icons.payments_outlined, title: tr('No students yet'), body: tr('Their monthly fees show up here.')),
                  ]);
                }
                final (collected, due) = _collected(items);
                final groups = [
                  (tr('Waiting for you to confirm'), items.where((i) => i['payment']?['status'] == 'Pending')),
                  (tr('Not paid yet'), items.where((i) => i['payment'] == null)),
                  (tr('Paid'), items.where((i) => i['payment']?['status'] == 'Completed')),
                ];
                return PageList(
                  children: [
                    Panel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(tr('Fees collected'), style: context.text.bodyMedium!.copyWith(color: muted)),
                          Text(money(collected), style: context.text.headlineMedium),
                          const SizedBox(height: 10),
                          LinearProgressIndicator(value: due == 0 ? 0 : collected / due, minHeight: 10, borderRadius: BorderRadius.circular(5)),
                          const SizedBox(height: 8),
                          Text(tr('of {total} this month', {'total': money(due)}), style: context.text.bodyMedium!.copyWith(color: muted)),
                          const SizedBox(height: 14),
                          BusyButton(
                            outlined: true,
                            onPressed: _remind,
                            icon: Icons.notifications_active_outlined,
                            label: tr('Remind parents who are late'),
                          ),
                        ],
                      ),
                    ),
                    for (final (title, rows) in groups)
                      if (rows.isNotEmpty) ...[SectionTitle(title), for (final item in rows) _card(context, item)],
                  ],
                );
              },
            ),
          ),
        ],
      );
}

/// One photo, full screen, that can be pinched to zoom.
class PhotoScreen extends StatelessWidget {
  const PhotoScreen({super.key, required this.title, required this.url});
  final String title;
  final String url;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(title)),
        body: InteractiveViewer(
          maxScale: 5,
          child: Center(
            child: Image.network(
              url,
              loadingBuilder: (context, child, progress) => progress == null ? child : const CircularProgressIndicator(),
              errorBuilder: (context, _, _) => EmptyState(icon: Icons.image_not_supported_outlined, title: tr('This photo cannot be shown')),
            ),
          ),
        ),
      );
}

// --- Profile ---

class _ProfileTab extends StatelessWidget {
  const _ProfileTab();

  @override
  Widget build(BuildContext context) => Loader<List>(
        load: () => Future.wait([api.get('/driver/me'), api.get('/driver/subscription')]),
        builder: (context, data) {
          final [me as Map, subscription as Map] = data;
          final vehicle = me['vehicle'] as Map?;
          final bank = me['bank'] as Map;
          final account = '${bank['bankAccountNumber'] ?? ''}';
          return PageList(
            children: [
              ProfileHeader(me['user'], extra: Stars(me['rating'])),
              if (vehicle != null) ...[
                SectionTitle(tr('My van')),
                TileGroup(
                  tiles: [
                    ListTile(
                      leading: const Icon(Icons.airport_shuttle_outlined),
                      title: Align(alignment: Alignment.centerLeft, child: Plate(vehicle['registrationNumber'])),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(tr('{n} seats', {'n': vehicle['capacity']})),
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded, color: muted),
                      onTap: () => open(context, EditVehicleScreen(vehicle: vehicle)),
                    ),
                  ],
                ),
              ],
              SectionTitle(tr('Bank details')),
              TileGroup(
                tiles: [
                  ListTile(
                    leading: const Icon(Icons.account_balance_outlined),
                    title: Text(account.isEmpty ? tr('Add your bank details') : account),
                    subtitle: Text(
                      account.isEmpty
                          ? tr('Parents use these to pay you.')
                          : [bank['bankName'], bank['bankBranch']].nonNulls.join(', '),
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded, color: muted),
                    onTap: () => open(context, BankScreen(bank: bank)),
                  ),
                ],
              ),
              SubscriptionSection(data: subscription),
              ...accountSection(context, me['user']),
            ],
          );
        },
      );
}

class BankScreen extends StatefulWidget {
  const BankScreen({super.key, required this.bank});
  final Map bank;

  @override
  State<BankScreen> createState() => _BankScreenState();
}

class _BankScreenState extends State<BankScreen> {
  late final _name = TextEditingController(text: widget.bank['bankName'] ?? '');
  late final _branch = TextEditingController(text: widget.bank['bankBranch'] ?? '');
  late final _account = TextEditingController(text: widget.bank['bankAccountNumber'] ?? '');

  Future<void> _save() async {
    final body = {'bankName': _name.text.trim(), 'bankBranch': _branch.text.trim(), 'bankAccountNumber': _account.text.trim()};
    if (await run(context, () => api.put('/driver/bank', body)) == null || !mounted) return;
    showMessage(context, tr('Bank details saved'));
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => FormPage(
        title: tr('Bank details'),
        submit: tr('Save'),
        onSubmit: _save,
        children: [
          Text(tr('Parents use these to pay you.'), style: context.text.bodyLarge!.copyWith(color: muted)),
          const SizedBox(height: 20),
          field(_name, tr('Bank name'), capitals: TextCapitalization.words),
          field(_branch, tr('Branch'), capitals: TextCapitalization.words),
          field(_account, tr('Account number'), keyboard: TextInputType.number),
        ],
      );
}

class EditVehicleScreen extends StatefulWidget {
  const EditVehicleScreen({super.key, required this.vehicle});
  final Map vehicle;

  @override
  State<EditVehicleScreen> createState() => _EditVehicleScreenState();
}

class _EditVehicleScreenState extends State<EditVehicleScreen> {
  late final _registration = TextEditingController(text: widget.vehicle['registrationNumber']);
  late final _capacity = TextEditingController(text: '${widget.vehicle['capacity']}');

  Future<void> _save() async {
    final body = {'registrationNumber': _registration.text.trim(), 'capacity': parseNum(tr('Number of seats'), _capacity.text).toInt()};
    if (await run(context, () => api.put('/driver/vehicle', body)) != null && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => FormPage(
        title: tr('My van'),
        submit: tr('Save'),
        onSubmit: _save,
        children: [
          field(_registration, tr('Vehicle registration number'), capitals: TextCapitalization.characters),
          field(_capacity, tr('Number of seats'), keyboard: TextInputType.number, check: isNumber),
        ],
      );
}

// --- The trip ---

/// The trip in progress: one big button per child, and the phone's position shared every 15 seconds.
// shortcut: location is only sent while this screen is open and the phone is awake; add a background location service when drivers need to lock the phone
class TripScreen extends StatefulWidget {
  const TripScreen({super.key});

  @override
  State<TripScreen> createState() => _TripScreenState();
}

class _TripScreenState extends State<TripScreen> {
  Timer? _timer;
  String? _locationProblem;
  int _inVan = 0;

  @override
  void initState() {
    super.initState();
    _share();
    _timer = Timer.periodic(const Duration(seconds: 15), (_) => _share());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _share() async {
    String? problem;
    try {
      final here = await currentLocation();
      await api.post('/driver/trip/location', {'latitude': here.latitude, 'longitude': here.longitude}, true);
    } catch (e) {
      problem = errorText(e);
    }
    if (mounted && problem != _locationProblem) setState(() => _locationProblem = problem);
  }

  Future<void> _end() async {
    final sure = await confirm(
      context,
      title: tr('End this trip?'),
      body: _inVan > 0
          ? tr('{n} still marked as in the van. Check that everyone has got off.', {'n': _studentCount(_inVan)})
          : tr('Parents will stop seeing the van.'),
      action: tr('End trip'),
      danger: true,
    );
    if (!sure || !mounted) return;
    if (await run(context, () => api.post('/driver/trip/stop')) != null && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr('Trip in progress'))),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: _locationProblem == null
                  ? Notice(
                      tone: Tone.good,
                      icon: Icons.my_location_rounded,
                      title: tr('Parents can see the van'),
                      body: tr('Keep this screen open.'),
                    )
                  : Notice(
                      tone: Tone.bad,
                      icon: Icons.location_off_rounded,
                      title: tr('Parents cannot see the van'),
                      body: _locationProblem,
                    ),
            ),
            const SizedBox(height: 4),
            Expanded(
              child: Loader<Map>(
                load: () async {
                  final trip = await api.get('/driver/trip') as Map;
                  _inVan = (trip['students'] as List).where((r) => r['lastEvent'] == 'PickedUp').length;
                  return trip;
                },
                builder: (context, trip) => _Riders(trip: trip),
              ),
            ),
          ],
        ),
        bottomNavigationBar: BottomAction(
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: Tone.bad.color),
            onPressed: _end,
            icon: const Icon(Icons.stop_circle_outlined),
            label: Text(tr('End trip')),
          ),
        ),
      );
}

class _Riders extends StatelessWidget {
  const _Riders({required this.trip});
  final Map trip;

  @override
  Widget build(BuildContext context) {
    final riders = trip['students'] as List;
    if (trip['routeId'] == null) return PageList(children: [EmptyState(icon: Icons.flag_rounded, title: tr('This trip has ended'))]);
    if (riders.isEmpty) {
      return PageList(children: [EmptyState(icon: Icons.groups_rounded, title: tr('No students on this route yet'))]);
    }
    final started = riders.where((r) => r['lastEvent'] != null).length;
    final inVan = riders.where((r) => r['lastEvent'] == 'PickedUp').length;
    final stops = <int, List>{};
    for (final r in riders) {
      stops.putIfAbsent(r['stop']['sequence'], () => []).add(r);
    }
    return PageList(
      children: [
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(tr('{n} of {total} in the van now', {'n': inVan, 'total': riders.length}), style: context.text.titleLarge),
              const SizedBox(height: 10),
              LinearProgressIndicator(value: started / riders.length, minHeight: 10, borderRadius: BorderRadius.circular(5)),
            ],
          ),
        ),
        for (final group in stops.values) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 10, 4, 10),
            child: Row(
              children: [
                const Icon(Icons.place_rounded, color: brand),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(group.first['stop']['pickupAddress'], style: context.text.titleMedium),
                      Text(group.first['stop']['school'], style: context.text.bodyMedium!.copyWith(color: muted)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          for (final r in group) _RiderCard(r),
        ],
      ],
    );
  }
}

/// One child on the trip. The button is always the next thing to do, sized for a quick glance and a thumb.
class _RiderCard extends StatelessWidget {
  const _RiderCard(this.rider);
  final Map rider;

  Future<void> _mark(BuildContext context, String type) async {
    HapticFeedback.mediumImpact();
    await run(context, () => api.post('/driver/trip/mark', {'applicationId': rider['applicationId'], 'type': type}));
  }

  @override
  Widget build(BuildContext context) {
    final last = rider['lastEvent'];
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Person(rider['student']),
              const SizedBox(width: 12),
              Expanded(child: Text(rider['student'], style: context.text.titleLarge)),
              ContactButtons(
                name: tr('parent of {child}', {'child': rider['student']}),
                phone: rider['parentPhone'],
                whatsApp: rider['parentWhatsApp'],
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (last == 'DroppedOff') ...[
            Notice(tone: Tone.good, icon: Icons.check_circle_rounded, title: tr('Dropped off')),
            const SizedBox(height: 4),
            TextButton(onPressed: () => _mark(context, 'PickedUp'), child: Text(tr('Picked up again'))),
          ] else
            SizedBox(
              height: MediaQuery.textScalerOf(context).scale(64),
              child: BusyButton(
                color: last == 'PickedUp' ? Tone.good.color : brand,
                icon: last == 'PickedUp' ? Icons.logout_rounded : Icons.login_rounded,
                label: last == 'PickedUp' ? tr('Dropped off') : tr('Picked up'),
                onPressed: () => _mark(context, last == 'PickedUp' ? 'DroppedOff' : 'PickedUp'),
              ),
            ),
        ],
      ),
    );
  }
}
