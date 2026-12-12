import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import 'auth_screens.dart';
import 'map_screens.dart';
import 'widgets.dart';

class ParentHome extends StatelessWidget {
  const ParentHome({super.key});

  @override
  Widget build(BuildContext context) => HomeShell(
        tabs: [
          HomeTab(tr('Home'), Icons.home_outlined, Icons.home_rounded, const _HomeTab()),
          HomeTab(tr('Find a van'), Icons.search_rounded, Icons.search_rounded, const _FindTab()),
          HomeTab(tr('Payments'), Icons.payments_outlined, Icons.payments_rounded, const _PaymentsTab()),
          HomeTab(tr('Profile'), Icons.person_outline_rounded, Icons.person_rounded, const _ProfileTab()),
        ],
      );
}

/// School a "Find a van" button asks the search tab to look for.
final _wantedSchool = ValueNotifier<String>('');

void _findVan(BuildContext context, String school) {
  _wantedSchool
    ..value = '' // so asking for the same school again still counts as a change
    ..value = school;
  HomeShell.go(context, 1);
}

Pill _paymentPill(Map? payment) => switch (payment?['status']) {
      null => Pill(Tone.wait, Icons.schedule_rounded, tr('Not paid yet')),
      'Pending' => Pill(Tone.wait, Icons.schedule_rounded, tr('Waiting')),
      final status => Pill.status(status),
    };

/// A child with their seat, today's ride and this month's payment; any of the last three can be missing.
class Child {
  Child(this.student, this.seat, this.ride);
  final Map student;
  final Map? seat;
  final Map? ride;

  bool get hasSeat => seat?['status'] == 'Accepted';

  /// The oldest fee that can be paid now; a daily route's current month is still being counted.
  Map? get feeToPay => (seat?['fees'] as List? ?? const []).where((f) => f['status'] == 'Due' || f['status'] == 'Overdue').firstOrNull;
  String get firstName => (student['name'] as String).split(' ').first;
}

Future<List<Child>> loadChildren() async {
  final [students as List, seats as List] = await Future.wait([api.get('/parent/students'), api.get('/parent/applications')]);
  return Future.wait(students.map((s) async {
    // Newest first, and a live request or seat matters more than an old refusal.
    final mine = seats.where((a) => a['student']['id'] == s['id']);
    final Map? seat = mine.where((a) => a['status'] != 'Declined').firstOrNull ?? mine.firstOrNull;
    final accepted = seat?['status'] == 'Accepted';
    return Child(
      s,
      seat,
      accepted ? await api.get('/parent/applications/${seat!['id']}/tracking') : null,
    );
  }));
}

// --- Home ---

class _HomeTab extends StatelessWidget {
  const _HomeTab();

  @override
  Widget build(BuildContext context) => Loader<List<Child>>(
        every: const Duration(seconds: 30),
        load: loadChildren,
        builder: (context, children) => PageList(
          children: children.isEmpty
              ? [
                  EmptyState(
                    icon: Icons.child_care_rounded,
                    title: tr('Add your child'),
                    body: tr('Then you can find a van that goes to their school.'),
                    action: FilledButton.icon(
                      onPressed: () => open(context, const StudentForm()),
                      icon: const Icon(Icons.add_rounded),
                      label: Text(tr('Add child')),
                    ),
                  ),
                ]
              : [
                  for (final child in children) _ChildCard(child),
                  const SizedBox(height: 4),
                  OutlinedButton.icon(
                    onPressed: () => open(context, const StudentForm()),
                    icon: const Icon(Icons.add_rounded),
                    label: Text(tr('Add another child')),
                  ),
                ],
        ),
      );
}

class _ChildCard extends StatelessWidget {
  const _ChildCard(this.child);
  final Child child;

  @override
  Widget build(BuildContext context) => Panel(
        padding: EdgeInsets.zero,
        onTap: () => open(context, ChildScreen(id: child.student['id'])),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 12, 12),
              child: PersonRow(
                name: child.student['name'],
                detail: Text(child.student['school']),
                trailing: const Icon(Icons.chevron_right_rounded, color: muted),
              ),
            ),
            Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), child: _RideStatus(child)),
            if (child.hasSeat) ...[
              const Divider(),
              Padding(padding: const EdgeInsets.fromLTRB(16, 12, 12, 12), child: _DriverRow(child.seat!)),
              if (child.feeToPay != null) ...[
                const Divider(),
                Padding(padding: const EdgeInsets.fromLTRB(16, 6, 6, 6), child: _FeeRow(child.seat!, child.feeToPay!)),
              ],
            ],
          ],
        ),
      );
}

/// What is happening with a child's ride right now, in words a parent can act on.
class _RideStatus extends StatelessWidget {
  const _RideStatus(this.child);
  final Child child;

  @override
  Widget build(BuildContext context) {
    final seat = child.seat;
    final findVan = FilledButton(onPressed: () => _findVan(context, child.student['school']), child: Text(tr('Find a van')));

    if (seat == null || seat['status'] == 'Declined') {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          seat == null
              ? Notice(tone: Tone.info, icon: Icons.airport_shuttle_rounded, title: tr('No van yet'))
              : Notice(
                  tone: Tone.bad,
                  icon: Icons.cancel_rounded,
                  title: tr('Seat request declined'),
                  body: tr('{driver} cannot take {child}. Try another van.', {'driver': seat['driver']['fullName'], 'child': child.firstName}),
                ),
          const SizedBox(height: 12),
          findVan,
        ],
      );
    }
    if (seat['status'] == 'Pending') {
      return Notice(
        tone: Tone.wait,
        icon: Icons.hourglass_top_rounded,
        title: tr('Waiting for {driver} to reply', {'driver': seat['driver']['fullName']}),
        body: tr('Pickup at {time}', {'time': hhmm(seat['stop']['arrivalTime'])}),
      );
    }

    final active = child.ride?['active'] == true;
    final last = child.ride?['lastEvent'] as Map?;
    final step = rideStep(active, last);
    final at = last == null ? '' : clock(last['at']);
    final pickup = tr('Pickup at {time}', {'time': hhmm(seat['stop']['arrivalTime'])});
    if (active && step < 3) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: brand, borderRadius: BorderRadius.circular(16)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              step == 1 ? tr('The van is on the way') : tr('{child} is in the van', {'child': child.firstName}),
              style: context.text.titleLarge!.copyWith(color: Colors.white),
            ),
            Text(step == 1 ? pickup : tr('Picked up at {time}', {'time': at}), style: const TextStyle(color: Colors.white)),
            const SizedBox(height: 16),
            JourneyStrip(step: step, onBlue: true),
            const SizedBox(height: 16),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: brand),
              onPressed: () => open(context, TrackingScreen(seat: seat)),
              icon: const Icon(Icons.map_rounded),
              label: Text(tr('Track live')),
            ),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        switch (step) {
          2 => Notice(tone: Tone.good, icon: Icons.check_circle_rounded, title: tr('Picked up at {time}', {'time': at})),
          3 => Notice(tone: Tone.good, icon: Icons.check_circle_rounded, title: tr('Dropped off at {time}', {'time': at})),
          _ => Notice(tone: Tone.calm, icon: Icons.schedule_rounded, title: pickup, body: seat['stop']['pickupAddress']),
        },
        if (step > 0) ...[const SizedBox(height: 16), JourneyStrip(step: step)],
      ],
    );
  }
}

class _DriverRow extends StatelessWidget {
  const _DriverRow(this.seat);
  final Map seat;

  @override
  Widget build(BuildContext context) => PersonRow(
        name: seat['driver']['fullName'],
        detail: seat['vehicle'] == null
            ? Text(tr('Driver'))
            : Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Align(alignment: Alignment.centerLeft, child: Plate(seat['vehicle']['registrationNumber'])),
              ),
        trailing: ContactButtons(name: seat['driver']['fullName'], phone: seat['driver']['phoneNumber'], whatsApp: seat['driver']['whatsApp']),
      );
}

class _FeeRow extends StatelessWidget {
  const _FeeRow(this.seat, this.fee);
  final Map seat;
  final Map fee;

  @override
  Widget build(BuildContext context) {
    final late = fee['status'] == 'Overdue';
    return Row(
      children: [
        Icon(late ? Icons.error_rounded : Icons.payments_rounded, color: (late ? Tone.bad : Tone.wait).color),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tr('{month} fee to pay', {'month': monthName(context, fee['year'], fee['month'])}), style: context.text.bodyMedium),
              Text(money(fee['amount']), style: context.text.titleSmall),
            ],
          ),
        ),
        TextButton(onPressed: () => open(context, PayScreen(seat: seat, fee: fee)), child: Text(tr('Pay'))),
      ],
    );
  }
}

/// One month's van fee: how much, when it is due, and Pay once it can be paid.
class FeeCard extends StatelessWidget {
  const FeeCard({super.key, required this.seat, required this.fee, this.showChild = false});
  final Map seat;
  final Map fee;
  final bool showChild;

  @override
  Widget build(BuildContext context) {
    final payable = fee['status'] == 'Due' || fee['status'] == 'Overdue';
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showChild) ...[
            PersonRow(name: seat['student']['name'], detail: Text(seat['driver']['fullName'])),
            const SizedBox(height: 14),
          ],
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(monthName(context, fee['year'], fee['month']), style: context.text.bodyMedium!.copyWith(color: muted)),
                    Text(money(fee['amount']), style: context.text.titleLarge),
                    if (fee['days'] != null)
                      Text(daysTimesPrice(fee, seat['route']['pricePerDay']), style: context.text.bodyMedium!.copyWith(color: muted)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Flexible(child: Align(alignment: Alignment.centerRight, heightFactor: 1, child: Pill.status(fee['status']))),
            ],
          ),
          const SizedBox(height: 8),
          Text(feeWhen(context, fee), style: context.text.bodyMedium!.copyWith(color: muted)),
          if (payable) ...[
            const SizedBox(height: 14),
            FilledButton(onPressed: () => open(context, PayScreen(seat: seat, fee: fee)), child: Text(tr('Pay'))),
          ],
        ],
      ),
    );
  }
}

// --- One child ---

class ChildScreen extends StatelessWidget {
  const ChildScreen({super.key, required this.id});
  final int id;

  Future<void> _remove(BuildContext context, Map student) async {
    final sure = await confirm(
      context,
      title: tr('Remove {name}?', {'name': student['name']}),
      body: tr('Their details will be deleted.'),
      action: tr('Remove'),
      danger: true,
    );
    if (!sure || !context.mounted) return;
    if (await run(context, () => api.delete('/parent/students/$id')) != null && context.mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr('Child'))),
        body: Loader<Child>(
          every: const Duration(seconds: 30),
          load: () async => (await loadChildren()).firstWhere((c) => c.student['id'] == id),
          builder: (context, child) {
            final seat = child.seat;
            return PageList(
              children: [
                Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      PersonRow(name: child.student['name'], detail: Text(child.student['school'])),
                      const SizedBox(height: 14),
                      _RideStatus(child),
                    ],
                  ),
                ),
                if (seat != null && seat['status'] != 'Declined') ...[
                  SectionTitle(tr('Driver')),
                  Panel(child: _DriverRow(seat)),
                ],
                if (child.hasSeat) ...[
                  TileGroup(
                    tiles: [
                      ListTile(
                        leading: const Icon(Icons.place_outlined),
                        title: Text(tr('Pickup at {time}', {'time': hhmm(seat!['stop']['arrivalTime'])})),
                        subtitle: Text(seat['stop']['pickupAddress']),
                        trailing: const Icon(Icons.chevron_right_rounded, color: muted),
                        onTap: () => open(context, TrackingScreen(seat: seat)),
                      ),
                      ListTile(
                        leading: const Icon(Icons.star_outline_rounded),
                        title: Text(seat['myRating'] == null ? tr('Rate this driver') : tr('Your rating: {n} of 5', {'n': seat['myRating']})),
                        trailing: const Icon(Icons.chevron_right_rounded, color: muted),
                        onTap: () => open(context, RateScreen(driver: seat['driver'])),
                      ),
                    ],
                  ),
                  SectionTitle(tr('Van fees')),
                  if ((seat['fees'] as List).isEmpty)
                    Panel(
                      child: Row(
                        children: [
                          Expanded(child: Text(tr('Nothing to pay now'), style: context.text.titleMedium)),
                          Pill.status('Paid'),
                        ],
                      ),
                    ),
                  for (final fee in seat['fees']) FeeCard(seat: seat, fee: fee),
                ],
                SectionTitle(tr('Details')),
                TileGroup(
                  tiles: [
                    ListTile(
                      leading: const Icon(Icons.edit_outlined),
                      title: Text(tr('Edit details')),
                      subtitle: Text(tr('School and contact numbers')),
                      trailing: const Icon(Icons.chevron_right_rounded, color: muted),
                      onTap: () => open(context, StudentForm(student: child.student)),
                    ),
                    // The server keeps a child who has ever asked for a seat.
                    if (seat == null)
                      ListTile(
                        iconColor: Tone.bad.color,
                        leading: const Icon(Icons.delete_outline_rounded),
                        title: Text(tr('Remove child'), style: context.text.titleMedium!.copyWith(color: Tone.bad.color)),
                        onTap: () => _remove(context, child.student),
                      ),
                  ],
                ),
              ],
            );
          },
        ),
      );
}

class StudentForm extends StatefulWidget {
  const StudentForm({super.key, this.student});
  final Map? student;

  @override
  State<StudentForm> createState() => _StudentFormState();
}

class _StudentFormState extends State<StudentForm> {
  late final _name = TextEditingController(text: widget.student?['name'] ?? '');
  late final _school = TextEditingController(text: widget.student?['school'] ?? '');
  late final _address = TextEditingController(text: widget.student?['schoolAddress'] ?? '');
  late LatLng? _schoolAt = latLngOf(widget.student?['schoolLatitude'], widget.student?['schoolLongitude']);
  late final _primary = TextEditingController(text: widget.student?['primaryContactNumber'] ?? '');
  late final _emergency = TextEditingController(text: widget.student?['emergencyContactNumber'] ?? '');

  Future<void> _save() async {
    final body = {
      'name': _name.text.trim(),
      'school': _school.text.trim(),
      'schoolAddress': _address.text.trim(),
      'schoolLatitude': _schoolAt!.latitude,
      'schoolLongitude': _schoolAt!.longitude,
      'primaryContactNumber': _primary.text.trim(),
      'emergencyContactNumber': _emergency.text.trim(),
    };
    final student = widget.student;
    final saved = await run(
      context,
      () => student == null ? api.post('/parent/students', body) : api.put('/parent/students/${student['id']}', body),
    );
    if (saved != null && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => FormPage(
        title: widget.student == null ? tr('Add child') : tr('Edit details'),
        submit: tr('Save'),
        onSubmit: _save,
        children: [
          field(_name, tr("Child's name"), capitals: TextCapitalization.words),
          field(_school, tr('School'), capitals: TextCapitalization.words),
          field(_address, tr('School address'), capitals: TextCapitalization.words),
          LocationField(label: tr('School on the map'), value: _schoolAt, onChanged: (p) => setState(() => _schoolAt = p)),
          field(_primary, tr('Main contact number'), keyboard: TextInputType.phone),
          field(_emergency, tr('Emergency contact number'), keyboard: TextInputType.phone),
        ],
      );
}

// --- Finding a van ---

class _FindTab extends StatefulWidget {
  const _FindTab();

  @override
  State<_FindTab> createState() => _FindTabState();
}

class _FindTabState extends State<_FindTab> {
  late final _search = TextEditingController(text: _wantedSchool.value);
  late String _school = _wantedSchool.value;
  int _km = 10;
  Set<String> _mySchools = {};

  @override
  void initState() {
    super.initState();
    _wantedSchool.addListener(_useWantedSchool);
  }

  @override
  void dispose() {
    _wantedSchool.removeListener(_useWantedSchool);
    super.dispose();
  }

  void _useWantedSchool() => _look(_wantedSchool.value);

  void _look(String school) => setState(() => _search.text = _school = school.trim());

  Future<List> _load() async {
    final [vans as List, students as List] = await Future.wait([
      api.get('/parent/drivers?radiusKm=$_km&school=${Uri.encodeQueryComponent(_school)}'),
      api.get('/parent/students'),
    ]);
    if (mounted) setState(() => _mySchools = {for (final s in students) s['school']});
    return vans;
  }

  Widget _filters(BuildContext context) => LayoutBuilder(
        builder: (context, box) {
          final side = box.maxWidth > 672 ? (box.maxWidth - 640) / 2 : 16.0;
          return Column(
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(side, 4, side, 4),
                child: TextField(
                  controller: _search,
                  textInputAction: TextInputAction.search,
                  textCapitalization: TextCapitalization.words,
                  onSubmitted: _look,
                  decoration: InputDecoration(
                    hintText: tr('Search by school'),
                    prefixIcon: const Icon(Icons.search_rounded, color: muted),
                    suffixIcon: _school.isEmpty
                        ? null
                        : IconButton(icon: const Icon(Icons.close_rounded), tooltip: tr('Show all schools'), onPressed: () => _look('')),
                  ),
                ),
              ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.fromLTRB(side, 4, side, 8),
                child: Row(
                  children: [
                    PopupMenuButton<int>(
                      tooltip: tr('How far from home'),
                      initialValue: _km,
                      onSelected: (km) => setState(() => _km = km),
                      itemBuilder: (context) => [
                        for (final km in const [5, 10, 20, 50])
                          PopupMenuItem(value: km, child: Text(tr('Within {km} km of home', {'km': km}))),
                      ],
                      // Looks like the other chips; the menu button itself takes the tap.
                      child: IgnorePointer(
                        child: RawChip(
                          avatar: const Icon(Icons.near_me_rounded, size: 18, color: brand),
                          label: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [Text(tr('Within {km} km', {'km': _km})), const Icon(Icons.arrow_drop_down_rounded, size: 20)],
                          ),
                        ),
                      ),
                    ),
                    for (final school in _mySchools)
                      Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: ChoiceChip(label: Text(school), selected: school == _school, onSelected: (on) => _look(on ? school : '')),
                      ),
                  ],
                ),
              ),
            ],
          );
        },
      );

  @override
  Widget build(BuildContext context) => Column(
        children: [
          _filters(context),
          Expanded(
            child: Loader<List>(
              key: ValueKey((_school, _km)),
              load: _load,
              builder: (context, vans) => PageList(
                children: vans.isEmpty
                    ? [
                        EmptyState(
                          icon: Icons.airport_shuttle_rounded,
                          title: tr('No vans found'),
                          body: tr('Try a longer distance or another school.'),
                          action: _km < 50
                              ? OutlinedButton(
                                  onPressed: () => setState(() => _km = 50),
                                  child: Text(tr('Search within {km} km', {'km': 50})),
                                )
                              : null,
                        ),
                      ]
                    : [for (final c in vans) _VanCard(c)],
              ),
            ),
          ),
        ],
      );
}

Widget _seats(int free) => free > 0
    ? Fact(Icons.event_seat_rounded, free == 1 ? tr('1 seat free') : tr('{n} seats free', {'n': free}))
    : Fact(Icons.event_seat_rounded, tr('Full'));

class _VanCard extends StatelessWidget {
  const _VanCard(this.card);
  final Map card;

  @override
  Widget build(BuildContext context) {
    final photos = card['vehicle']['photoUrls'] as List;
    return Panel(
      padding: EdgeInsets.zero,
      onTap: () => open(context, VanScreen(card: card)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (photos.isNotEmpty) NetPhoto(photos.first, height: 150),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PersonRow(name: card['driver']['fullName'], detail: Stars(card['rating'])),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 18,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Plate(card['vehicle']['registrationNumber']),
                    Fact(Icons.alt_route_rounded, card['route']['name']),
                    Fact(Icons.near_me_rounded, tr('{km} km from home', {'km': card['distanceKm']})),
                    _seats(card['seatsAvailable']),
                  ],
                ),
                const Divider(height: 28),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(money(card['route']['pricePerMonth']), style: context.text.titleLarge),
                          Text(tr('a month'), style: context.text.bodySmall),
                        ],
                      ),
                    ),
                    Expanded(child: Text(tr('See this van'), textAlign: TextAlign.end, style: context.text.labelLarge!.copyWith(color: brand))),
                    const Icon(Icons.chevron_right_rounded, color: brand),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Everything a parent wants to know about a van before asking for a seat.
class VanScreen extends StatefulWidget {
  const VanScreen({super.key, required this.card});
  final Map card;

  @override
  State<VanScreen> createState() => _VanScreenState();
}

class _VanScreenState extends State<VanScreen> {
  late final Future<dynamic> _reviews = api.get('/parent/drivers/${widget.card['driver']['id']}/reviews');

  @override
  Widget build(BuildContext context) {
    final card = widget.card;
    final driver = card['driver'];
    final photos = card['vehicle']['photoUrls'] as List;
    final free = card['seatsAvailable'] as int;
    Widget price(String label, Object? amount) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(money(amount), style: context.text.titleLarge),
              Text(label, style: context.text.bodyMedium!.copyWith(color: muted)),
            ],
          ),
        );
    return Scaffold(
      appBar: AppBar(title: Text(card['route']['name'])),
      body: PageList(
        children: [
          if (photos.isNotEmpty)
            SizedBox(
              height: 200,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: photos.length,
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (context, i) => ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: SizedBox(width: photos.length == 1 ? MediaQuery.sizeOf(context).width - 32 : 280, child: NetPhoto(photos[i], height: 200)),
                ),
              ),
            ),
          if (photos.isNotEmpty) const SizedBox(height: 12),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PersonRow(
                  name: driver['fullName'],
                  detail: Stars(card['rating']),
                  trailing: ContactButtons(name: driver['fullName'], phone: driver['phoneNumber'], whatsApp: driver['whatsApp']),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 18,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Plate(card['vehicle']['registrationNumber']),
                    _seats(free),
                    Fact(Icons.near_me_rounded, tr('{km} km from home', {'km': card['distanceKm']})),
                  ],
                ),
                const Divider(height: 28),
                Row(children: [price(tr('a month'), card['route']['pricePerMonth']), price(tr('a day'), card['route']['pricePerDay'])]),
              ],
            ),
          ),
          SectionTitle(tr('Pickup stops')),
          Panel(child: StopList(stops: card['route']['stops'])),
          SectionTitle(tr('What parents say')),
          FutureBuilder(
            future: _reviews,
            builder: (context, snapshot) {
              if (snapshot.hasError) return Text(errorText(snapshot.error!));
              if (!snapshot.hasData) return const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator()));
              final reviews = snapshot.data as List;
              if (reviews.isEmpty) return Panel(child: Text(tr('No ratings yet'), style: context.text.bodyMedium!.copyWith(color: muted)));
              return TileGroup(
                tiles: [
                  for (final r in reviews)
                    ListTile(
                      title: Text(r['parent']),
                      subtitle: r['comment'] == null ? null : Text(r['comment']),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.star_rounded, size: 20, color: Color(0xFFE5A100)),
                          const SizedBox(width: 4),
                          Text('${r['rating']}', style: context.text.titleSmall),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
      bottomNavigationBar: BottomAction(
        child: FilledButton(
          onPressed: free > 0 ? () => open(context, RequestScreen(card: card)) : null,
          child: Text(free > 0 ? tr('Ask for a seat') : tr('This van is full')),
        ),
      ),
    );
  }
}

class RequestScreen extends StatefulWidget {
  const RequestScreen({super.key, required this.card});
  final Map card;

  @override
  State<RequestScreen> createState() => _RequestScreenState();
}

class _RequestScreenState extends State<RequestScreen> {
  int? _student;
  int? _stop;

  List get _stops => widget.card['route']['stops'];

  void _choose(Map student) => setState(() {
        _student = student['id'];
        // The stop for the child's own school is almost always the right one.
        _stop = _stops.where((s) => s['school'] == student['school']).firstOrNull?['id'] ?? _stop;
      });

  Future<List> _load() async {
    final students = await api.get('/parent/students') as List;
    if (students.length == 1 && mounted) _choose(students.first);
    return students;
  }

  Future<void> _send() async {
    if (_student == null || _stop == null) return showMessage(context, tr('Choose a child and a pickup stop.'), bad: true);
    final body = {'studentId': _student, 'routeId': widget.card['route']['id'], 'routeStopId': _stop};
    if (await run(context, () => api.post('/parent/applications', body)) == null || !mounted) return;
    showMessage(context, tr('Request sent. We will tell you when the driver replies.'));
    HomeShell.go(context, 0);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr('Ask for a seat'))),
        body: Loader<List>(
          load: _load,
          builder: (context, students) => PageList(
            children: [
              SectionTitle(tr('Which child?')),
              for (final s in students)
                Choice(
                  selected: s['id'] == _student,
                  onTap: () => _choose(s),
                  leading: Person(s['name']),
                  title: s['name'],
                  detail: s['school'],
                ),
              OutlinedButton.icon(
                onPressed: () => open(context, const StudentForm()),
                icon: const Icon(Icons.add_rounded),
                label: Text(students.isEmpty ? tr('Add child') : tr('Add another child')),
              ),
              const SizedBox(height: 8),
              SectionTitle(tr('Where should the van stop?')),
              for (final s in _stops)
                Choice(
                  selected: s['id'] == _stop,
                  onTap: () => setState(() => _stop = s['id']),
                  title: '${hhmm(s['arrivalTime'])}  ${s['school']}',
                  detail: s['pickupAddress'],
                ),
            ],
          ),
        ),
        bottomNavigationBar: BottomAction(child: BusyButton(onPressed: _send, label: tr('Send request'))),
      );
}

// --- Payments ---

class _PaymentsTab extends StatelessWidget {
  const _PaymentsTab();

  @override
  Widget build(BuildContext context) => Loader<List>(
        load: () => Future.wait([api.get('/parent/applications'), api.get('/parent/payments')]),
        builder: (context, data) {
          final [seats as List, payments as List] = data;
          // A fee the parent already paid shows below, as a payment waiting for the driver.
          final due = [
            for (final seat in seats.where((a) => a['status'] == 'Accepted'))
              for (final fee in seat['fees'] as List)
                if (fee['status'] != 'Waiting') (seat, fee),
          ];
          final months = <(int, int), List>{};
          for (final row in payments) {
            months.putIfAbsent((row['payment']['billingYear'], row['payment']['billingMonth']), () => []).add(row);
          }
          return PageList(
            children: [
              if (due.isEmpty && payments.isEmpty)
                EmptyState(
                  icon: Icons.payments_outlined,
                  title: tr('No payments yet'),
                  body: tr('Once your child has a seat, the monthly fee shows up here.'),
                ),
              if (due.isNotEmpty) SectionTitle(tr('To pay')),
              for (final (seat, fee) in due) FeeCard(seat: seat, fee: fee, showChild: true),
              for (final MapEntry(key: (year, month), value: rows) in months.entries) ...[
                SectionTitle(monthName(context, year, month)),
                TileGroup(tiles: [for (final row in rows) _PaymentRow(row)]),
              ],
            ],
          );
        },
      );
}

class _PaymentRow extends StatelessWidget {
  const _PaymentRow(this.row);
  final Map row;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(row['student'], style: context.text.titleMedium),
                  Text(
                    row['payment']['method'] == 'Bank' ? tr('Bank transfer to {driver}', {'driver': row['driver']}) : tr('Cash to {driver}', {'driver': row['driver']}),
                    style: context.text.bodyMedium!.copyWith(color: muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(money(row['payment']['amount']), style: context.text.titleMedium),
                const SizedBox(height: 4),
                _paymentPill(row['payment']),
                if (row['payment']['invoiceUrl'] != null)
                  TextButton(onPressed: () => openInvoice(context, row['payment']['invoiceUrl']), child: Text(tr('Invoice'))),
              ],
            ),
          ],
        ),
      );
}

class _BankDetails extends StatelessWidget {
  const _BankDetails(this.bank);
  final Map? bank;

  @override
  Widget build(BuildContext context) {
    final account = bank?['bankAccountNumber'] as String?;
    if (account == null || account.isEmpty) {
      return Notice(tone: Tone.wait, icon: Icons.info_rounded, title: tr('The driver has not added bank details. Call them, or pay in cash.'));
    }
    return Panel(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(account, style: context.text.titleLarge),
                Text([bank!['bankName'], bank!['bankBranch']].nonNulls.join(', '), style: context.text.bodyMedium!.copyWith(color: muted)),
              ],
            ),
          ),
          TextButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: account));
              if (context.mounted) showMessage(context, tr('Account number copied'));
            },
            icon: const Icon(Icons.copy_rounded, size: 20),
            label: Text(tr('Copy')),
          ),
        ],
      ),
    );
  }
}

class PayScreen extends StatefulWidget {
  const PayScreen({super.key, required this.seat, required this.fee});
  final Map seat;

  /// The month being paid, from the seat's fees.
  final Map fee;

  @override
  State<PayScreen> createState() => _PayScreenState();
}

class _PayScreenState extends State<PayScreen> {
  String _method = 'Bank';
  XFile? _slip;
  String? _slipUrl;

  Future<void> _pickSlip() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1600, imageQuality: 85);
    if (picked == null || !mounted) return;
    final url = await run(context, () => api.upload(File(picked.path)));
    if (url == null || !mounted) return;
    setState(() {
      _slip = picked;
      _slipUrl = url;
    });
  }

  Future<void> _submit() async {
    if (_method == 'Bank' && _slipUrl == null) return showMessage(context, tr('Add a photo of the bank slip first.'), bad: true);
    final body = {
      'applicationId': widget.seat['id'],
      'billingYear': widget.fee['year'],
      'billingMonth': widget.fee['month'],
      'method': _method,
      'slipImageUrl': _method == 'Bank' ? _slipUrl : null,
    };
    if (await run(context, () => api.post('/parent/payments', body)) == null || !mounted) return;
    showMessage(context, tr('Sent. The driver will confirm your payment.'));
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr('Pay the van fee'))),
        body: PageList(
          children: [
            Panel(
              child: Column(
                children: [
                  Text(
                    tr('{child} with {driver}', {'child': widget.seat['student']['name'], 'driver': widget.seat['driver']['fullName']}),
                    textAlign: TextAlign.center,
                    style: context.text.bodyMedium!.copyWith(color: muted),
                  ),
                  const SizedBox(height: 4),
                  Text(money(widget.fee['amount']), style: context.text.headlineMedium),
                  if (widget.fee['days'] != null)
                    Text(daysTimesPrice(widget.fee, widget.seat['route']['pricePerDay']), style: context.text.bodyMedium!.copyWith(color: muted)),
                  const SizedBox(height: 4),
                  Text(monthName(context, widget.fee['year'], widget.fee['month']), style: context.text.titleMedium),
                  const SizedBox(height: 4),
                  Text(feeWhen(context, widget.fee), textAlign: TextAlign.center, style: context.text.bodyMedium!.copyWith(color: muted)),
                ],
              ),
            ),
            SectionTitle(tr('How are you paying?')),
            Choice(
              selected: _method == 'Bank',
              onTap: () => setState(() => _method = 'Bank'),
              leading: const RoundIcon(Icons.account_balance_rounded),
              title: tr('Bank transfer'),
              detail: tr('Send it to the driver, then add a photo of the slip'),
            ),
            Choice(
              selected: _method == 'Cash',
              onTap: () => setState(() => _method = 'Cash'),
              leading: const RoundIcon(Icons.payments_rounded),
              title: tr('Cash'),
              detail: tr('Give it to the driver'),
            ),
            if (_method == 'Bank') ...[
              SectionTitle(tr("Driver's bank account")),
              _BankDetails(widget.seat['driver']['bank']),
              SectionTitle(tr('Bank slip')),
              if (_slip != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Image.file(File(_slip!.path), height: 180, width: double.infinity, fit: BoxFit.cover, cacheWidth: 900),
                  ),
                ),
              BusyButton(
                outlined: true,
                onPressed: _pickSlip,
                icon: Icons.add_a_photo_outlined,
                label: _slip == null ? tr('Add a photo of the slip') : tr('Change the photo'),
              ),
            ],
          ],
        ),
        bottomNavigationBar: BottomAction(child: BusyButton(onPressed: _submit, label: tr('Send to the driver'))),
      );
}

class RateScreen extends StatefulWidget {
  const RateScreen({super.key, required this.driver});
  final Map driver;

  @override
  State<RateScreen> createState() => _RateScreenState();
}

class _RateScreenState extends State<RateScreen> {
  int _rating = 0;
  final _comment = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadMine();
  }

  // Saving replaces the earlier rating, so start from it or its comment would be lost.
  Future<void> _loadMine() async {
    final reviews = await run(context, () => api.get('/parent/drivers/${widget.driver['id']}/reviews')) as List?;
    final mine = reviews?.where((r) => r['mine'] == true).firstOrNull;
    if (mine == null || !mounted) return;
    setState(() => _rating = mine['rating']);
    _comment.text = mine['comment'] ?? '';
  }

  Future<void> _submit() async {
    if (_rating == 0) return showMessage(context, tr('Tap a star first.'), bad: true);
    final body = {'driverId': widget.driver['id'], 'rating': _rating, 'comment': _comment.text};
    if (await run(context, () => api.post('/parent/reviews', body)) == null || !mounted) return;
    showMessage(context, tr('Thank you for your rating'));
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => FormPage(
        title: tr('Rate this driver'),
        submit: tr('Save rating'),
        onSubmit: _submit,
        children: [
          const SizedBox(height: 8),
          Center(child: Person(widget.driver['fullName'], radius: 38)),
          const SizedBox(height: 14),
          Text(
            tr('How is {driver} doing?', {'driver': widget.driver['fullName']}),
            textAlign: TextAlign.center,
            style: context.text.titleLarge,
          ),
          const SizedBox(height: 12),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              children: [
                for (var star = 1; star <= 5; star++)
                  IconButton(
                    iconSize: 44,
                    isSelected: star <= _rating,
                    icon: Icon(star <= _rating ? Icons.star_rounded : Icons.star_outline_rounded, color: const Color(0xFFE5A100)),
                    tooltip: tr('{n} of 5 stars', {'n': star}),
                    onPressed: () => setState(() => _rating = star),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          field(_comment, tr('Comment'), optional: true, lines: 4, capitals: TextCapitalization.sentences),
        ],
      );
}

// --- Profile ---

class _ProfileTab extends StatelessWidget {
  const _ProfileTab();

  @override
  Widget build(BuildContext context) => Loader<List>(
        load: () => Future.wait([api.get('/auth/me'), api.get('/parent/students')]),
        builder: (context, data) {
          final [me as Map, students as List] = data;
          return PageList(
            children: [
              ProfileHeader(me['user']),
              SectionTitle(tr('My children')),
              TileGroup(
                tiles: [
                  for (final s in students)
                    ListTile(
                      leading: Person(s['name']),
                      title: Text(s['name']),
                      subtitle: Text(s['school']),
                      trailing: const Icon(Icons.chevron_right_rounded, color: muted),
                      onTap: () => open(context, ChildScreen(id: s['id'])),
                    ),
                  ListTile(
                    leading: const RoundIcon(Icons.add_rounded),
                    title: Text(tr('Add child'), style: context.text.titleMedium!.copyWith(color: brand)),
                    onTap: () => open(context, const StudentForm()),
                  ),
                ],
              ),
              SectionTitle(tr('Your home')),
              TileGroup(
                tiles: [
                  ListTile(
                    leading: const Icon(Icons.home_outlined),
                    title: Text(me['home']['homeAddress'] ?? '-'),
                    subtitle: Text(tr('Distances to vans are measured from here.')),
                    trailing: const Icon(Icons.chevron_right_rounded, color: muted),
                    onTap: () => open(context, EditProfileScreen(user: me['user'], home: me['home'])),
                  ),
                ],
              ),
              ...accountSection(context, me['user'], home: me['home']),
            ],
          );
        },
      );
}
