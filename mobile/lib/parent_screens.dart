import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'auth_screens.dart';
import 'map_screens.dart';
import 'widgets.dart';

class ParentHome extends StatelessWidget {
  const ParentHome({super.key});

  @override
  Widget build(BuildContext context) => const HomeShell(pages: [
        ('My children', Icons.child_care_rounded, 'Children', _StudentsTab()),
        ('Find a van', Icons.search_rounded, 'Find', _FindTab()),
        ('Seat requests', Icons.event_seat_rounded, 'Requests', _ApplicationsTab()),
        ('Payments', Icons.payments_rounded, 'Payments', _PaymentsTab()),
        ('Profile', Icons.person_rounded, 'Profile', _ProfileTab()),
      ]);
}

class _StudentsTab extends StatelessWidget {
  const _StudentsTab();

  @override
  Widget build(BuildContext context) => Loader<dynamic>(
        load: () => api.get('/parent/students'),
        builder: (context, data, reload) {
          final students = data as List;
          Future<void> open(Widget form) async {
            if (await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => form)) == true) reload();
          }

          return Scaffold(
            floatingActionButton: FloatingActionButton(onPressed: () => open(const StudentForm()), child: const Icon(Icons.add)),
            body: students.isEmpty
                ? emptyState(Icons.child_care_rounded, 'Add your child with + to start looking for a van.')
                : ListView(
                    padding: const EdgeInsets.only(top: 8, bottom: 88),
                    children: [
                      for (final s in students)
                        Card(
                          child: ListTile(
                            leading: avatar(s['name']),
                            title: Text(s['name']),
                            subtitle: Text('${s['school']} · ${s['schoolAddress']}'),
                            onTap: () => open(StudentForm(student: s)),
                            trailing: IconButton(
                              icon: const Icon(Icons.delete_outline),
                              tooltip: 'Remove child',
                              onPressed: () async {
                                if (!await confirm(context, 'Remove ${s['name']}?') || !context.mounted) return;
                                if (await run(context, () => api.delete('/parent/students/${s['id']}')) != null) reload();
                              },
                            ),
                          ),
                        ),
                    ],
                  ),
          );
        },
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
    Map<String, dynamic> body() => {
          'name': _name.text,
          'school': _school.text,
          'schoolAddress': _address.text,
          'schoolLatitude': requireLocation('School location', _schoolAt).latitude,
          'schoolLongitude': _schoolAt!.longitude,
          'primaryContactNumber': _primary.text,
          'emergencyContactNumber': _emergency.text,
        };
    final saved = await run(
      context,
      () => widget.student == null ? api.post('/parent/students', body()) : api.put('/parent/students/${widget.student!['id']}', body()),
    );
    if (saved != null && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr(widget.student == null ? 'Add child' : 'Edit child'))),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            field(_name, 'Child\'s name'),
            field(_school, 'School'),
            field(_address, 'School address'),
            locationField(context, 'School location', _schoolAt, (p) => setState(() => _schoolAt = p)),
            field(_primary, 'Primary contact number', keyboard: TextInputType.phone),
            field(_emergency, 'Emergency contact number', keyboard: TextInputType.phone),
            const SizedBox(height: 8),
            BusyButton(onPressed: _save, label: 'Save'),
          ],
        ),
      );
}

class _FindTab extends StatefulWidget {
  const _FindTab();

  @override
  State<_FindTab> createState() => _FindTabState();
}

class _FindTabState extends State<_FindTab> {
  final _school = TextEditingController();
  final _radius = TextEditingController(text: '10');
  String _query = '?radiusKm=10';

  void _search() => setState(() {
        _query = '?radiusKm=${Uri.encodeQueryComponent(_radius.text)}&school=${Uri.encodeQueryComponent(_school.text)}';
      });

  Future<void> _apply(BuildContext context, Map card) async {
    final sent = await showDialog<bool>(context: context, builder: (_) => _ApplyDialog(card: card));
    if (sent == true && context.mounted) showMessage(context, 'Seat request sent. The driver will accept or decline it.');
  }

  void _showReviews(BuildContext context, Map driver) => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (context) => Loader<dynamic>(
          load: () => api.get('/parent/drivers/${driver['id']}/reviews'),
          builder: (context, data, reload) {
            final reviews = data as List;
            if (reviews.isEmpty) return emptyState(Icons.star_rounded, 'No ratings yet');
            return ListView(
              children: [
                for (final r in reviews)
                  ListTile(
                    leading: chip(Icons.star_rounded, '${r['rating']}'),
                    title: Text(r['comment'] ?? tr('No comment')),
                    subtitle: Text(r['parent']),
                  ),
              ],
            );
          },
        ),
      );

  Widget _card(BuildContext context, Map c) {
    final stops = c['route']['stops'] as List;
    final photos = c['vehicle']['photoUrls'] as List;
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (photos.isNotEmpty)
            Image.network(photos.first, height: 140, width: double.infinity, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox.shrink()),
          ListTile(
            leading: avatar(c['driver']['fullName']),
            title: Text('${c['driver']['fullName']} · ${c['route']['name']}'),
            subtitle: Text('${money(c['route']['pricePerMonth'])}/month · ${money(c['route']['pricePerDay'])}/day\n'
                'Van ${c['vehicle']['registrationNumber']} · ${c['driver']['phoneNumber']}'),
            isThreeLine: true,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: () => _showReviews(context, c['driver']),
                  child: stars(c['rating']['average'], c['rating']['count']),
                ),
                chip(Icons.near_me_rounded, '${c['distanceKm']} km from home'),
                chip(Icons.event_seat_rounded, '${c['seatsAvailable']} seats free'),
              ],
            ),
          ),
          ExpansionTile(
            title: Text('Stops (${stops.length})'),
            children: [for (final s in stops) stopTile(s)],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(onPressed: c['seatsAvailable'] > 0 ? () => _apply(context, c) : null, child: Text(tr('Apply for seat'))),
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
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
            child: Row(
              children: [
                Expanded(child: field(_school, 'School (optional)')),
                const SizedBox(width: 8),
                SizedBox(width: 96, child: field(_radius, 'Within km', keyboard: TextInputType.number)),
                const SizedBox(width: 8),
                IconButton.filled(icon: const Icon(Icons.search_rounded), tooltip: 'Search', onPressed: _search),
              ],
            ),
          ),
          Expanded(
            child: Loader<dynamic>(
              key: ValueKey(_query),
              load: () => api.get('/parent/drivers$_query'),
              builder: (context, data, reload) {
                final cards = data as List;
                if (cards.isEmpty) return emptyState(Icons.directions_bus_rounded, 'No vans found. Try a wider radius.');
                return ListView(padding: const EdgeInsets.only(bottom: 16), children: [for (final c in cards) _card(context, c)]);
              },
            ),
          ),
        ],
      );
}

class _ApplyDialog extends StatefulWidget {
  const _ApplyDialog({required this.card});
  final Map card;

  @override
  State<_ApplyDialog> createState() => _ApplyDialogState();
}

class _ApplyDialogState extends State<_ApplyDialog> {
  int? _studentId;
  int? _stopId;

  Future<void> _submit() async {
    if (_studentId == null || _stopId == null) {
      showMessage(context, 'Choose a child and a pickup stop');
      return;
    }
    final body = {'studentId': _studentId, 'routeId': widget.card['route']['id'], 'routeStopId': _stopId};
    if (await run(context, () => api.post('/parent/applications', body)) != null && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final stops = widget.card['route']['stops'] as List;
    return AlertDialog(
      title: Text('Apply to ${widget.card['driver']['fullName']}'),
      content: SizedBox(
        width: double.maxFinite,
        child: Loader<dynamic>(
          load: () => api.get('/parent/students'),
          builder: (context, data, reload) {
            final students = data as List;
            if (students.isEmpty) return Text(tr('Add a child first.'));
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<int>(
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Child'),
                  initialValue: _studentId,
                  items: [for (final s in students) DropdownMenuItem(value: s['id'] as int, child: Text(s['name']))],
                  onChanged: (v) => setState(() => _studentId = v),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Pickup stop'),
                  initialValue: _stopId,
                  items: [
                    for (final s in stops) DropdownMenuItem(value: s['id'] as int, child: Text('${s['school']} · ${hhmm(s['arrivalTime'])}')),
                  ],
                  onChanged: (v) => setState(() => _stopId = v),
                ),
              ],
            );
          },
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: Text(tr('Cancel'))),
        BusyButton(onPressed: _submit, label: 'Apply'),
      ],
    );
  }
}

class _ApplicationsTab extends StatelessWidget {
  const _ApplicationsTab();

  Future<void> _pay(BuildContext context, Map application) async {
    final sent = await showDialog<bool>(context: context, builder: (_) => _PaymentDialog(application: application));
    if (sent == true && context.mounted) showMessage(context, 'Payment submitted. The driver will confirm it.');
  }

  @override
  Widget build(BuildContext context) => Loader<dynamic>(
        load: () => api.get('/parent/applications'),
        builder: (context, data, reload) {
          final apps = data as List;
          if (apps.isEmpty) return emptyState(Icons.event_seat_rounded, 'No seat requests yet. Find a van to apply.');
          return ListView(
            padding: const EdgeInsets.symmetric(vertical: 8),
            children: [
              for (final a in apps)
                Card(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ListTile(
                        leading: avatar(a['student']['name']),
                        title: Text('${a['student']['name']} · ${a['route']['name']}'),
                        subtitle: Text('Pickup: ${a['stop']['school']} at ${hhmm(a['stop']['arrivalTime'])}\n'
                            'Driver: ${a['driver']['fullName']} · ${a['driver']['phoneNumber']}'),
                        isThreeLine: true,
                        trailing: pill(a['status']),
                      ),
                      if (a['driver']['bank'] != null)
                        Container(
                          width: double.infinity,
                          margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
                          child: Text(
                            '${money(a['route']['pricePerMonth'])}/month · Bank transfer to: '
                            '${a['driver']['bank']['bankName'] ?? '-'} ${a['driver']['bank']['bankBranch'] ?? ''} '
                            '${a['driver']['bank']['bankAccountNumber'] ?? ''}',
                            style: const TextStyle(fontSize: 13, color: navy),
                          ),
                        ),
                      if (a['status'] == 'Accepted')
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                          child: Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => TrackingScreen(application: a))),
                                  icon: Icon(Icons.navigation_rounded, color: a['tripActive'] == true ? navy : muted),
                                  label: Text(tr(a['tripActive'] == true ? 'Track live' : 'Track van')),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () async {
                                    final rated = await showDialog<bool>(context: context, builder: (_) => _RateDialog(application: a));
                                    if (rated == true) reload();
                                  },
                                  icon: const Icon(Icons.star_rounded, color: navy),
                                  label: Text(a['myRating'] == null ? tr('Rate driver') : '${tr('Your rating')}: ${a['myRating']}'),
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (a['status'] == 'Accepted')
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                          child: SizedBox(
                            width: double.infinity,
                            child: FilledButton(onPressed: () => _pay(context, a), child: Text(tr('Pay this month'))),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          );
        },
      );
}

class _PaymentDialog extends StatefulWidget {
  const _PaymentDialog({required this.application});
  final Map application;

  @override
  State<_PaymentDialog> createState() => _PaymentDialogState();
}

class _PaymentDialogState extends State<_PaymentDialog> {
  DateTime _period = DateTime(DateTime.now().year, DateTime.now().month);
  String _method = 'Bank';
  String? _slipUrl;
  bool _uploading = false;

  Future<void> _pickSlip() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (picked == null || !mounted) return;
    setState(() => _uploading = true);
    final url = await run(context, () => api.upload(File(picked.path)));
    if (mounted) {
      setState(() {
        _slipUrl = url;
        _uploading = false;
      });
    }
  }

  Future<void> _submit() async {
    final body = {
      'applicationId': widget.application['id'],
      'billingYear': _period.year,
      'billingMonth': _period.month,
      'method': _method,
      'slipImageUrl': _slipUrl,
    };
    if (await run(context, () => api.post('/parent/payments', body)) != null && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text('Pay ${money(widget.application['route']['pricePerMonth'])}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            periodPicker(_period, (m) => setState(() => _period = DateTime(_period.year, _period.month + m))),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(value: 'Bank', label: Text(tr('Bank transfer'))),
                ButtonSegment(value: 'Cash', label: Text(tr('Paid cash'))),
              ],
              selected: {_method},
              onSelectionChanged: (s) => setState(() => _method = s.first),
            ),
            if (_method == 'Bank') const SizedBox(height: 12),
            if (_method == 'Bank')
              OutlinedButton.icon(
                onPressed: _uploading ? null : _pickSlip,
                icon: _uploading ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.upload_file),
                label: Text(tr(_slipUrl == null ? 'Upload transfer slip' : 'Slip uploaded')),
              ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(tr('Cancel'))),
          BusyButton(onPressed: _submit, label: 'Submit'),
        ],
      );
}

class _PaymentsTab extends StatelessWidget {
  const _PaymentsTab();

  @override
  Widget build(BuildContext context) => Loader<dynamic>(
        load: () => api.get('/parent/payments'),
        builder: (context, data, reload) {
          final rows = data as List;
          if (rows.isEmpty) return emptyState(Icons.payments_rounded, 'No payments yet');
          return ListView(
            padding: const EdgeInsets.symmetric(vertical: 8),
            children: [
              for (final r in rows)
                Card(
                  child: ListTile(
                    leading: iconBadge(r['payment']['status'] == 'Completed' ? Icons.check_rounded : Icons.schedule_rounded,
                        solid: r['payment']['status'] == 'Completed'),
                    title: Text('${ym(r['payment']['billingYear'], r['payment']['billingMonth'])} · ${r['student']}'),
                    subtitle: Text('${r['driver']} · ${r['route']}\n${money(r['payment']['amount'])} · ${r['payment']['method']}'),
                    isThreeLine: true,
                    trailing: pill(r['payment']['status']),
                  ),
                ),
            ],
          );
        },
      );
}

class _ProfileTab extends StatelessWidget {
  const _ProfileTab();

  @override
  Widget build(BuildContext context) => Loader<dynamic>(
        load: () => api.get('/auth/me'),
        builder: (context, me, reload) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            profileHeader(me['user']),
            sectionTitle('Home'),
            ListTile(
              tileColor: cloud,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              leading: const Icon(Icons.home_outlined),
              title: Text(me['home']['homeAddress'] ?? '-'),
              subtitle: Text(tr('Van search measures distance from here.')),
            ),
            const SizedBox(height: 24),
            ...accountActions(context, me['user'], reload),
          ],
        ),
      );
}

class _RateDialog extends StatefulWidget {
  const _RateDialog({required this.application});
  final Map application;

  @override
  State<_RateDialog> createState() => _RateDialogState();
}

class _RateDialogState extends State<_RateDialog> {
  late int _rating = widget.application['myRating'] ?? 0;
  final _comment = TextEditingController();

  Future<void> _submit() async {
    if (_rating == 0) return showMessage(context, 'Tap a star to choose a rating');
    final body = {'driverId': widget.application['driver']['id'], 'rating': _rating, 'comment': _comment.text};
    if (await run(context, () => api.post('/parent/reviews', body)) != null && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text('${tr('Rate')} ${widget.application['driver']['fullName']}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var star = 1; star <= 5; star++)
                  IconButton(
                    icon: Icon(star <= _rating ? Icons.star_rounded : Icons.star_outline_rounded, color: navy, size: 32),
                    tooltip: '$star',
                    onPressed: () => setState(() => _rating = star),
                  ),
              ],
            ),
            field(_comment, 'Comment (optional)'),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(tr('Cancel'))),
          BusyButton(onPressed: _submit, label: 'Submit'),
        ],
      );
}
