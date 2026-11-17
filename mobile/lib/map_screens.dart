import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import 'api.dart';
import 'widgets.dart';

export 'package:latlong2/latlong.dart' show LatLng;

const _colombo = LatLng(6.9271, 79.8612);

// shortcut: public OpenStreetMap tiles, fine for testing and light use; switch to a paid tile provider before a public launch (OSM's tile policy forbids heavy app traffic)
Widget _tiles() => TileLayer(
      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
      userAgentPackageName: 'com.goschool.goschool_mobile',
    );

Marker _marker(LatLng point, IconData icon, {bool solid = false}) =>
    Marker(point: point, width: 44, height: 44, child: iconBadge(icon, radius: 22, solid: solid));

String coordinates(LatLng p) => '${p.latitude.toStringAsFixed(5)}, ${p.longitude.toStringAsFixed(5)}';

LatLng? latLngOf(Object? latitude, Object? longitude) =>
    latitude is num && longitude is num ? LatLng(latitude.toDouble(), longitude.toDouble()) : null;

/// For use inside [run]: fails with a readable message when the form's location was never picked.
LatLng requireLocation(String label, LatLng? value) => value ?? (throw ApiException(0, tr('Pick the location on the map: ') + tr(label)));

/// The phone's current position, asking for permission the first time.
Future<LatLng> currentLocation() async {
  if (!await Geolocator.isLocationServiceEnabled()) throw ApiException(0, tr('Turn on location services to use your current location.'));
  var permission = await Geolocator.checkPermission();
  if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
  if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
    throw ApiException(0, tr('Location permission is needed. Allow it in your phone settings.'));
  }
  final p = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high));
  return LatLng(p.latitude, p.longitude);
}

/// Form row that shows a picked position and opens the map to change it.
Widget locationField(BuildContext context, String label, LatLng? value, ValueChanged<LatLng> onChanged) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: ListTile(
        tileColor: cloud,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        leading: const Icon(Icons.place_outlined),
        title: Text(tr(label)),
        subtitle: Text(value == null ? tr('Tap to pick on the map') : coordinates(value)),
        trailing: const Icon(Icons.chevron_right),
        onTap: () async {
          final picked = await Navigator.of(context).push<LatLng>(MaterialPageRoute(builder: (_) => LocationPicker(title: label, initial: value)));
          if (picked != null) onChanged(picked);
        },
      ),
    );

/// Full-screen map with a fixed pin: drag the map under the pin, or jump to the phone's position.
class LocationPicker extends StatefulWidget {
  const LocationPicker({super.key, required this.title, this.initial});
  final String title;
  final LatLng? initial;

  @override
  State<LocationPicker> createState() => _LocationPickerState();
}

class _LocationPickerState extends State<LocationPicker> {
  final _map = MapController();
  late LatLng _center = widget.initial ?? _colombo;

  Future<void> _locate() async {
    final here = await run(context, currentLocation);
    if (here == null || !mounted) return;
    _map.move(here, 17);
    setState(() => _center = here);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr(widget.title))),
        body: Stack(
          alignment: Alignment.center,
          children: [
            FlutterMap(
              mapController: _map,
              options: MapOptions(
                initialCenter: _center,
                initialZoom: widget.initial == null ? 12 : 16,
                onPositionChanged: (camera, _) => setState(() => _center = camera.center),
              ),
              children: [_tiles()],
            ),
            // The pin's tip, not its middle, marks the spot.
            const Padding(padding: EdgeInsets.only(bottom: 44), child: Icon(Icons.location_on, size: 44, color: navy)),
            Positioned(
              right: 16,
              bottom: 16,
              child: FloatingActionButton(onPressed: _locate, tooltip: tr('Use my location'), child: const Icon(Icons.my_location)),
            ),
          ],
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(coordinates(_center), textAlign: TextAlign.center, style: const TextStyle(color: muted)),
                const SizedBox(height: 8),
                FilledButton(onPressed: () => Navigator.pop(context, _center), child: Text(tr('Use this location'))),
              ],
            ),
          ),
        ),
      );
}

/// Parent's live view of the van for one accepted seat. Refreshes every 10 seconds while open.
class TrackingScreen extends StatefulWidget {
  const TrackingScreen({super.key, required this.application});
  final Map application;

  @override
  State<TrackingScreen> createState() => _TrackingScreenState();
}

class _TrackingScreenState extends State<TrackingScreen> {
  final _map = MapController();
  Timer? _timer;
  Map? _tracking;
  String? _error;

  @override
  void initState() {
    super.initState();
    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 10), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    try {
      final t = await api.get('/parent/applications/${widget.application['id']}/tracking') as Map;
      if (!mounted) return;
      final van = latLngOf(t['latitude'], t['longitude']);
      final moved = van != null && van != latLngOf(_tracking?['latitude'], _tracking?['longitude']);
      setState(() {
        _tracking = t;
        _error = null;
      });
      if (moved) _map.move(van, _map.camera.zoom);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  static String _clock(String iso) {
    final t = DateTime.parse(iso).toLocal();
    return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  }

  String get _status {
    final t = _tracking!;
    if (t['active'] != true) return tr('The van is not on the road right now.');
    if (t['updatedAt'] == null) return tr('Trip started. Waiting for the van\'s location.');
    return '${tr('Van location updated at')} ${_clock(t['updatedAt'])}';
  }

  @override
  Widget build(BuildContext context) {
    final t = _tracking;
    final stopMap = widget.application['stop'] as Map;
    final stop = latLngOf(stopMap['latitude'], stopMap['longitude']) ?? _colombo;
    final van = latLngOf(t?['latitude'], t?['longitude']);
    final last = t?['lastEvent'] as Map?;
    return Scaffold(
      appBar: AppBar(title: Text('${widget.application['student']['name']}')),
      body: FlutterMap(
        mapController: _map,
        options: MapOptions(initialCenter: stop, initialZoom: 14),
        children: [
          _tiles(),
          MarkerLayer(markers: [
            _marker(stop, Icons.flag_rounded),
            if (van != null) _marker(van, Icons.directions_bus_rounded, solid: true),
          ]),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Card(
          margin: const EdgeInsets.all(16),
          child: ListTile(
            leading: iconBadge(Icons.directions_bus_rounded, solid: t?['active'] == true),
            title: Text(_error ?? (t == null ? tr('Loading…') : _status)),
            subtitle: Text(
              last == null
                  ? '${tr('Pickup')}: ${stopMap['school']} · ${hhmm(stopMap['arrivalTime'])}'
                  : '${tr(last['type'] == 'PickedUp' ? 'Picked up at' : 'Dropped off at')} ${_clock(last['at'])}',
            ),
          ),
        ),
      ),
    );
  }
}
