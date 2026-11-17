import 'package:flutter/material.dart';

import 'dart:async';

import 'auth_screens.dart';
import 'map_screens.dart';
import 'widgets.dart';

class DriverHome extends StatelessWidget {
  const DriverHome({super.key});

  @override
  Widget build(BuildContext context) => const HomeShell(pages: [
        ('Home', Icons.home_rounded, 'Home', _SummaryTab()),
        ('Routes', Icons.alt_route_rounded, 'Routes', _RoutesTab()),
        ('Requests', Icons.inbox_rounded, 'Requests', _RequestsTab()),
        ('Payments', Icons.payments_rounded, 'Payments', _PaymentsTab()),
        ('Profile', Icons.person_rounded, 'Profile', _ProfileTab()),
      ]);
}

class _SummaryTab extends StatelessWidget {
  const _SummaryTab();

  @override
  Widget build(BuildContext context) => Loader<dynamic>(
        load: () => api.get('/driver/me'),
        builder: (context, me, reload) {
          final vehicle = me['vehicle'];
          final sub = me['subscription'];
          final onTrip = me['tripRouteId'] != null;
          Future<void> openTrip() async {
            if (!onTrip) {
              final routes = await run(context, () => api.get('/driver/routes')) as List?;
              if (routes == null || !context.mounted) return;
              if (routes.isEmpty) return showMessage(context, 'Add a route first.');
              final route = await showDialog<Map>(
                context: context,
                builder: (context) => SimpleDialog(
                  title: Text(tr('Which route are you driving?')),
                  children: [for (final r in routes) SimpleDialogOption(onPressed: () => Navigator.pop(context, r as Map), child: Text(r['name']))],
                ),
              );
              if (route == null || !context.mounted) return;
              if (await run(context, () => api.post('/driver/trip/start', {'routeId': route['id']})) == null || !context.mounted) return;
            }
            await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TripScreen()));
            reload();
          }

          return ListView(
            padding: const EdgeInsets.symmetric(vertical: 8),
            children: [
              Container(
                margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(color: navy, borderRadius: BorderRadius.circular(20)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(me['user']['fullName'], style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: Colors.white)),
                    Text(me['user']['email'], style: const TextStyle(color: line)),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        const Icon(Icons.directions_bus_rounded, color: sky, size: 20),
                        const SizedBox(width: 8),
                        Text(
                          vehicle == null ? 'No vehicle' : '${vehicle['registrationNumber']} · ${vehicle['capacity']} seats',
                          style: const TextStyle(fontWeight: FontWeight.w600, color: Colors.white),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Expanded(child: statCard(Icons.event_seat_rounded, 'Seats taken', '${me['acceptedSeats']} / ${vehicle?['capacity'] ?? '?'}')),
                    const SizedBox(width: 12),
                    Expanded(child: statCard(Icons.inbox_rounded, 'Pending requests', '${me['pendingRequests']}')),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Card(
                child: ListTile(
                  leading: iconBadge(Icons.navigation_rounded, solid: onTrip),
                  title: Text(tr(onTrip ? 'Trip in progress' : 'Start today\'s trip')),
                  subtitle: Text(tr(onTrip ? 'Parents can see the van. Tap to mark pickups.' : 'Share the van\'s location with parents and mark pickups.')),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: openTrip,
                ),
              ),
              Card(
                child: ListTile(
                  leading: iconBadge(Icons.star_rounded),
                  title: Text(tr('Parent rating')),
                  trailing: stars(me['rating']['average'], me['rating']['count']),
                ),
              ),
              Card(
                child: ListTile(
                  leading: iconBadge(Icons.card_membership_rounded),
                  title: Text(tr('GoSchool subscription')),
                  subtitle: Text(sub == null ? 'Not billed yet this month' : '${ym(sub['billingYear'], sub['billingMonth'])} · ${money(sub['amount'])}'),
                  trailing: sub == null ? null : pill(sub['status']),
                ),
              ),
            ],
          );
        },
      );
}

class _RoutesTab extends StatelessWidget {
  const _RoutesTab();

  @override
  Widget build(BuildContext context) => Loader<dynamic>(
        load: () => api.get('/driver/routes'),
        builder: (context, data, reload) {
          final routes = data as List;
          Future<void> open(Widget form) async {
            if (await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => form)) == true) reload();
          }

          return Scaffold(
            floatingActionButton: FloatingActionButton(onPressed: () => open(const RouteForm()), child: const Icon(Icons.add)),
            body: routes.isEmpty
                ? emptyState(Icons.alt_route_rounded, 'No routes yet. Add one with +.')
                : ListView(
                    padding: const EdgeInsets.only(top: 8, bottom: 88),
                    children: [
                      for (final r in routes)
                        Card(
                          child: ExpansionTile(
                            leading: iconBadge(Icons.alt_route_rounded),
                            title: Text(r['name']),
                            subtitle: Text('${money(r['pricePerMonth'])}/month · ${money(r['pricePerDay'])}/day'),
                            children: [
                              for (final s in r['stops'])
                                stopTile(
                                  s,
                                  onTap: () => open(StopForm(routeId: r['id'], stop: s)),
                                  trailing: IconButton(
                                    icon: const Icon(Icons.delete_outline),
                                    tooltip: 'Delete stop',
                                    onPressed: () async {
                                      if (!await confirm(context, 'Delete this stop?') || !context.mounted) return;
                                      if (await run(context, () => api.delete('/driver/stops/${s['id']}')) != null) reload();
                                    },
                                  ),
                                ),
                              const Divider(height: 1),
                              OverflowBar(
                                children: [
                                  TextButton(onPressed: () => open(StopForm(routeId: r['id'])), child: Text(tr('Add stop'))),
                                  TextButton(onPressed: () => open(RouteForm(route: r)), child: Text(tr('Edit route'))),
                                  TextButton(
                                    style: TextButton.styleFrom(foregroundColor: ink),
                                    onPressed: () async {
                                      if (!await confirm(context, 'Delete route ${r['name']}?') || !context.mounted) return;
                                      if (await run(context, () => api.delete('/driver/routes/${r['id']}')) != null) reload();
                                    },
                                    child: Text(tr('Delete route')),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
          );
        },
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
  late final _day = TextEditingController(text: widget.route?['pricePerDay']?.toString() ?? '');
  late final _month = TextEditingController(text: widget.route?['pricePerMonth']?.toString() ?? '');

  Future<void> _save() async {
    Map<String, dynamic> body() => {
          'name': _name.text,
          'pricePerDay': parseNum('Price per day', _day.text),
          'pricePerMonth': parseNum('Price per month', _month.text),
        };
    final saved = await run(
      context,
      () => widget.route == null ? api.post('/driver/routes', body()) : api.put('/driver/routes/${widget.route!['id']}', body()),
    );
    if (saved != null && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr(widget.route == null ? 'New route' : 'Edit route'))),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            field(_name, 'Route name'),
            field(_day, 'Price per day (LKR)', keyboard: TextInputType.number),
            field(_month, 'Price per month (LKR)', keyboard: TextInputType.number),
            const SizedBox(height: 8),
            BusyButton(onPressed: _save, label: 'Save'),
          ],
        ),
      );
}

class StopForm extends StatefulWidget {
  const StopForm({super.key, required this.routeId, this.stop});
  final int routeId;
  final Map? stop;

  @override
  State<StopForm> createState() => _StopFormState();
}

class _StopFormState extends State<StopForm> {
  late final _sequence = TextEditingController(text: widget.stop?['sequence']?.toString() ?? '');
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
    Map<String, dynamic> body() => {
          'sequence': parseNum('Stop number', _sequence.text).toInt(),
          'school': _school.text,
          'pickupAddress': _address.text,
          'latitude': requireLocation('Stop location', _at).latitude,
          'longitude': _at!.longitude,
          'arrivalTime': _timeText,
        };
    final saved = await run(
      context,
      () => widget.stop == null
          ? api.post('/driver/routes/${widget.routeId}/stops', body())
          : api.put('/driver/stops/${widget.stop!['id']}', body()),
    );
    if (saved != null && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr(widget.stop == null ? 'New stop' : 'Edit stop'))),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            field(_sequence, 'Stop number (order on the route)', keyboard: TextInputType.number),
            field(_school, 'School'),
            field(_address, 'Pickup address'),
            locationField(context, 'Stop location', _at, (p) => setState(() => _at = p)),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: ListTile(
                tileColor: cloud,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                leading: const Icon(Icons.schedule),
                title: Text(tr('Arrival time')),
                trailing: Text(_timeText, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: navy)),
                onTap: () async {
                  final picked = await showTimePicker(context: context, initialTime: _time);
                  if (picked != null) setState(() => _time = picked);
                },
              ),
            ),
            const SizedBox(height: 8),
            BusyButton(onPressed: _save, label: 'Save'),
          ],
        ),
      );
}

class _RequestsTab extends StatefulWidget {
  const _RequestsTab();

  @override
  State<_RequestsTab> createState() => _RequestsTabState();
}

class _RequestsTabState extends State<_RequestsTab> {
  String _status = 'Pending';

  Future<void> _decide(BuildContext context, Object id, String action, VoidCallback reload) async {
    if (await run(context, () => api.post('/driver/applications/$id/$action')) != null) reload();
  }

  @override
  Widget build(BuildContext context) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<String>(
                showSelectedIcon: false,
                segments: [for (final s in ['Pending', 'Accepted', 'Declined']) ButtonSegment(value: s, label: Text(s))],
                selected: {_status},
                onSelectionChanged: (s) => setState(() => _status = s.first),
              ),
            ),
          ),
          Expanded(
            child: Loader<dynamic>(
              key: ValueKey(_status),
              load: () => api.get('/driver/applications?status=$_status'),
              builder: (context, data, reload) {
                final apps = data as List;
                if (apps.isEmpty) return emptyState(Icons.inbox_rounded, 'No $_status requests');
                return ListView(
                  padding: const EdgeInsets.only(bottom: 16),
                  children: [
                    for (final a in apps)
                      Card(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ListTile(
                              leading: avatar(a['student']['name']),
                              title: Text('${a['student']['name']} — ${a['student']['school']}'),
                              subtitle: Text('Parent: ${a['parent']['fullName']} · ${a['parent']['phoneNumber']}\n'
                                  'Stop: ${a['stop']['school']} at ${hhmm(a['stop']['arrivalTime'])}\n'
                                  'Pickup: ${a['stop']['pickupAddress']}'),
                              isThreeLine: true,
                            ),
                            if (a['status'] == 'Pending')
                              Padding(
                                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                                child: Row(
                                  children: [
                                    Expanded(child: OutlinedButton(onPressed: () => _decide(context, a['id'], 'decline', reload), child: Text(tr('Decline')))),
                                    const SizedBox(width: 12),
                                    Expanded(child: FilledButton(onPressed: () => _decide(context, a['id'], 'accept', reload), child: Text(tr('Accept')))),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      );
}

class _PaymentsTab extends StatefulWidget {
  const _PaymentsTab();

  @override
  State<_PaymentsTab> createState() => _PaymentsTabState();
}

class _PaymentsTabState extends State<_PaymentsTab> {
  DateTime _period = DateTime(DateTime.now().year, DateTime.now().month);

  void _shift(int months) => setState(() => _period = DateTime(_period.year, _period.month + months));

  Future<void> _remind() async {
    final result = await run(context, () => api.post('/driver/reminders', {'billingYear': _period.year, 'billingMonth': _period.month}));
    if (result != null && mounted) showMessage(context, 'Reminders sent: ${result['sent']}');
  }

  Widget _tile(BuildContext context, dynamic item, VoidCallback reload) {
    final p = item['payment'];
    final Widget trailing;
    if (p == null) {
      trailing = TextButton(
        onPressed: () async {
          final body = {'applicationId': item['applicationId'], 'billingYear': _period.year, 'billingMonth': _period.month};
          if (await run(context, () => api.post('/driver/payments', body)) != null) reload();
        },
        child: Text(tr('Log cash')),
      );
    } else if (p['status'] == 'Pending') {
      trailing = FilledButton(
        onPressed: () async {
          if (await run(context, () => api.post('/driver/payments/${p['id']}/confirm')) != null) reload();
        },
        child: Text(tr('Confirm')),
      );
    } else {
      trailing = pill('Completed');
    }
    return Card(
      child: Column(
        children: [
          ListTile(
            leading: avatar(item['student']),
            title: Text('${item['student']} · ${item['parent']['fullName']}'),
            subtitle: Text('${item['route']} · ${money(item['amountDue'])}\n${p == null ? 'Unpaid' : '${p['status']} via ${p['method']}'}'),
            isThreeLine: true,
            trailing: trailing,
          ),
          if (p?['slipImageUrl'] != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.network(p['slipImageUrl'], height: 140, errorBuilder: (_, _, _) => Text(tr('Slip image unavailable'))),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                periodPicker(_period, _shift),
                const Spacer(),
                TextButton.icon(onPressed: _remind, icon: const Icon(Icons.notifications_active_outlined), label: Text(tr('Remind unpaid'))),
              ],
            ),
          ),
          Expanded(
            child: Loader<dynamic>(
              key: ValueKey(_period),
              load: () => api.get('/driver/payments?year=${_period.year}&month=${_period.month}'),
              builder: (context, data, reload) {
                final items = data['items'] as List;
                if (items.isEmpty) return emptyState(Icons.payments_rounded, 'No accepted students yet');
                return ListView(padding: const EdgeInsets.only(bottom: 16), children: [for (final item in items) _tile(context, item, reload)]);
              },
            ),
          ),
        ],
      );
}

class _ProfileTab extends StatelessWidget {
  const _ProfileTab();

  @override
  Widget build(BuildContext context) => Loader<List<dynamic>>(
        load: () => Future.wait([api.get('/driver/me'), api.get('/driver/subscriptions')]),
        builder: (context, data, reload) => _ProfileBody(me: data[0], subscriptions: data[1] as List, reload: reload),
      );
}

class _ProfileBody extends StatefulWidget {
  const _ProfileBody({required this.me, required this.subscriptions, required this.reload});
  final Map me;
  final List subscriptions;
  final VoidCallback reload;

  @override
  State<_ProfileBody> createState() => _ProfileBodyState();
}

class _ProfileBodyState extends State<_ProfileBody> {
  late final _bankName = TextEditingController(text: widget.me['bank']['bankName'] ?? '');
  late final _bankBranch = TextEditingController(text: widget.me['bank']['bankBranch'] ?? '');
  late final _bankAccount = TextEditingController(text: widget.me['bank']['bankAccountNumber'] ?? '');

  Future<void> _saveBank() async {
    final body = {'bankName': _bankName.text, 'bankBranch': _bankBranch.text, 'bankAccountNumber': _bankAccount.text};
    if (await run(context, () => api.put('/driver/bank', body)) != null && mounted) showMessage(context, 'Bank details saved');
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.me['user'];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        profileHeader(user),
        if (widget.me['vehicle'] != null) ...[
          sectionTitle('Van'),
          ListTile(
            tileColor: cloud,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            leading: const Icon(Icons.directions_bus_rounded),
            title: Text('${widget.me['vehicle']['registrationNumber']}'),
            subtitle: Text('${widget.me['vehicle']['capacity']} ${tr('seats')}'),
            trailing: const Icon(Icons.edit_outlined),
            onTap: () async {
              final saved = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => EditVehicleScreen(vehicle: widget.me['vehicle'])));
              if (saved == true) widget.reload();
            },
          ),
        ],
        sectionTitle('Bank details'),
        Text(tr('Shown to parents for transfers.'), style: TextStyle(color: muted)),
        const SizedBox(height: 6),
        field(_bankName, 'Bank name'),
        field(_bankBranch, 'Branch'),
        field(_bankAccount, 'Account number'),
        const SizedBox(height: 6),
        BusyButton(onPressed: _saveBank, label: 'Save bank details'),
        sectionTitle('GoSchool subscription'),
        if (widget.subscriptions.isEmpty) Text(tr('Nothing billed yet.'), style: TextStyle(color: muted)),
        for (final s in widget.subscriptions)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(ym(s['billingYear'], s['billingMonth'])),
            subtitle: Text(money(s['amount'])),
            trailing: pill(s['status']),
          ),
        const SizedBox(height: 24),
        ...accountActions(context, user, widget.reload),
      ],
    );
  }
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
    final saved = await run(context, () => api.put('/driver/vehicle', {
          'registrationNumber': _registration.text,
          'capacity': parseNum('Passenger capacity', _capacity.text).toInt(),
        }));
    if (saved != null && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr('Edit van'))),
        body: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            field(_registration, 'Vehicle registration number'),
            field(_capacity, 'Passenger capacity', keyboard: TextInputType.number),
            const SizedBox(height: 12),
            BusyButton(onPressed: _save, label: 'Save'),
          ],
        ),
      );
}

/// The trip in progress: lists today's riders to mark, and shares the phone's position every 15 seconds.
// shortcut: location is only sent while this screen is open and the phone is awake; add a background location service when drivers need to lock the phone
class TripScreen extends StatefulWidget {
  const TripScreen({super.key});

  @override
  State<TripScreen> createState() => _TripScreenState();
}

class _TripScreenState extends State<TripScreen> {
  Timer? _timer;
  String? _locationProblem;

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
      await api.post('/driver/trip/location', {'latitude': here.latitude, 'longitude': here.longitude});
    } catch (e) {
      problem = e.toString();
    }
    if (mounted && problem != _locationProblem) setState(() => _locationProblem = problem);
  }

  Future<void> _end() async {
    if (!await confirm(context, tr('End this trip? Parents will stop seeing the van.')) || !mounted) return;
    if (await run(context, () => api.post('/driver/trip/stop')) != null && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: Text(tr('Trip in progress')),
          actions: [TextButton(onPressed: _end, child: Text(tr('End trip'))), const SizedBox(width: 8)],
        ),
        body: Column(
          children: [
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: _locationProblem == null ? skySoft : ink, borderRadius: BorderRadius.circular(14)),
              child: Text(
                _locationProblem ?? tr('Sharing the van\'s location with parents. Keep this screen open.'),
                style: TextStyle(fontSize: 13, color: _locationProblem == null ? navy : Colors.white),
              ),
            ),
            Expanded(
              child: Loader<dynamic>(
                load: () => api.get('/driver/trip'),
                builder: (context, trip, reload) {
                  final riders = trip['students'] as List;
                  if (trip['routeId'] == null) return emptyState(Icons.navigation_rounded, 'This trip has ended.');
                  if (riders.isEmpty) return emptyState(Icons.event_seat_rounded, 'No accepted students on this route yet.');
                  Future<void> mark(Map rider, String type) async {
                    if (await run(context, () => api.post('/driver/trip/mark', {'applicationId': rider['applicationId'], 'type': type})) != null) reload();
                  }

                  return ListView(
                    padding: const EdgeInsets.only(bottom: 16),
                    children: [
                      for (final r in riders)
                        Card(
                          child: Column(
                            children: [
                              ListTile(
                                leading: avatar(r['student']),
                                title: Text(r['student']),
                                subtitle: Text('${r['stop']['school']} · ${r['stop']['pickupAddress']}\n${r['parentPhone']}'),
                                isThreeLine: true,
                                trailing: r['lastEvent'] == null ? null : pill(r['lastEvent'] == 'PickedUp' ? 'Picked up' : 'Dropped off'),
                              ),
                              Padding(
                                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                                child: Row(
                                  children: [
                                    Expanded(child: OutlinedButton(onPressed: () => mark(r, 'PickedUp'), child: Text(tr('Picked up')))),
                                    const SizedBox(width: 12),
                                    Expanded(child: OutlinedButton(onPressed: () => mark(r, 'DroppedOff'), child: Text(tr('Dropped off')))),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      );
}
