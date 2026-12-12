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

// Its spoken text also names the map, which has no other words on it.
Widget _credit() => Align(
      alignment: Alignment.bottomLeft,
      child: ColoredBox(
        color: const Color(0xCCFFFFFF),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          child: Text(
            '© OpenStreetMap',
            semanticsLabel: '${tr('Map')}, © OpenStreetMap',
            style: const TextStyle(fontSize: 11, color: ink),
          ),
        ),
      ),
    );

Marker _pin(LatLng at) => Marker(
      point: at,
      width: 44,
      height: 44,
      alignment: Alignment.topCenter,
      child: const Icon(Icons.location_on, size: 44, color: brand),
    );

Marker _vanMarker(LatLng at) => Marker(
      point: at,
      width: 52,
      height: 52,
      child: Container(
        decoration: BoxDecoration(
          color: van,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 4),
          boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 6, offset: Offset(0, 2))],
        ),
        child: const Icon(Icons.airport_shuttle_rounded, color: ink),
      ),
    );

LatLng? latLngOf(Object? latitude, Object? longitude) =>
    latitude is num && longitude is num ? LatLng(latitude.toDouble(), longitude.toDouble()) : null;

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

/// Required form field for a place: a small map of the picked spot that opens the full map to change it.
class LocationField extends StatelessWidget {
  const LocationField({super.key, required this.label, required this.value, required this.onChanged});
  final String label;
  final LatLng? value;
  final ValueChanged<LatLng> onChanged;

  @override
  Widget build(BuildContext context) => Labelled(
        label,
        child: FormField<LatLng>(
          validator: (_) => value == null ? tr('Pick the place on the map') : null,
          builder: (field) {
            Future<void> pick() async {
              final picked = await open<LatLng>(context, LocationPicker(title: label, initial: value));
              if (picked == null) return;
              onChanged(picked);
              if (field.mounted) field.didChange(picked); // also clears the error
            }

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Material(
                  color: Colors.white,
                  clipBehavior: Clip.antiAlias,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(color: field.hasError ? Tone.bad.color : fieldLine),
                  ),
                  child: InkWell(
                    onTap: pick,
                    child: Column(
                      children: [
                        if (value != null)
                          SizedBox(
                            height: 120,
                            child: IgnorePointer(
                              child: FlutterMap(
                                key: ValueKey(value),
                                options: MapOptions(
                                  initialCenter: value!,
                                  initialZoom: 15,
                                  interactionOptions: const InteractionOptions(flags: InteractiveFlag.none),
                                ),
                                children: [_tiles(), MarkerLayer(markers: [_pin(value!)]), _credit()],
                              ),
                            ),
                          ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                          child: Row(
                            children: [
                              const Icon(Icons.map_outlined, color: brand),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  value == null ? tr('Choose on the map') : tr('Change on the map'),
                                  style: context.text.labelLarge!.copyWith(color: brand),
                                ),
                              ),
                              const Icon(Icons.chevron_right_rounded, color: muted),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (field.hasError)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
                    child: Text(field.errorText!, style: Theme.of(context).inputDecorationTheme.errorStyle),
                  ),
              ],
            );
          },
        ),
      );
}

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
  bool _locating = false;

  Future<void> _locate() async {
    setState(() => _locating = true);
    final here = await run(context, currentLocation);
    if (!mounted) return;
    setState(() => _locating = false);
    if (here != null) _map.move(here, 17);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.title)),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Text(tr('Move the map until the pin points at the right place.'), style: context.text.bodyMedium!.copyWith(color: muted)),
            ),
            Expanded(
              child: Stack(
                alignment: Alignment.center,
                children: [
                  FlutterMap(
                    mapController: _map,
                    options: MapOptions(initialCenter: widget.initial ?? _colombo, initialZoom: widget.initial == null ? 12 : 16),
                    children: [_tiles(), _credit()],
                  ),
                  // The pin's tip, not its middle, marks the spot.
                  const IgnorePointer(
                    child: Padding(padding: EdgeInsets.only(bottom: 48), child: Icon(Icons.location_on, size: 48, color: brand)),
                  ),
                  Positioned(
                    right: 16,
                    bottom: 16,
                    child: FloatingActionButton.extended(
                      onPressed: _locating ? null : _locate,
                      backgroundColor: Colors.white,
                      foregroundColor: brand,
                      icon: _locating
                          ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.5))
                          : const Icon(Icons.my_location_rounded),
                      label: Text(tr('Use my location')),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        bottomNavigationBar: BottomAction(
          child: FilledButton(onPressed: () => Navigator.pop(context, _map.camera.center), child: Text(tr('Use this place'))),
        ),
      );
}

/// Where a child's ride is: 0 not started, 1 the van is on its way, 2 picked up, 3 dropped off.
// shortcut: the server does not say which trip an event belongs to, so during a trip anything over two hours old counts as the earlier (morning) one
int rideStep(bool active, Map? lastEvent) {
  if (lastEvent == null) return active ? 1 : 0;
  final age = DateTime.now().difference(DateTime.parse(lastEvent['at']));
  if (active && age > const Duration(hours: 2)) return 1;
  return lastEvent['type'] == 'PickedUp' ? 2 : 3;
}

/// Parent's live view of the van for one accepted seat. Refreshes every 10 seconds while open.
class TrackingScreen extends StatefulWidget {
  const TrackingScreen({super.key, required this.seat});
  final Map seat;

  @override
  State<TrackingScreen> createState() => _TrackingScreenState();
}

class _TrackingScreenState extends State<TrackingScreen> {
  final _map = MapController();
  Timer? _timer;
  Map? _ride;
  String? _error;
  bool _follow = true; // until the parent moves the map themselves

  LatLng? get _van => latLngOf(_ride?['latitude'], _ride?['longitude']);
  LatLng get _stop => latLngOf(widget.seat['stop']['latitude'], widget.seat['stop']['longitude']) ?? _colombo;

  @override
  void initState() {
    super.initState();
    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 10), (_) {
      final state = WidgetsBinding.instance.lifecycleState;
      if (state == null || state == AppLifecycleState.resumed) _refresh();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    try {
      final ride = await api.get('/parent/applications/${widget.seat['id']}/tracking') as Map;
      if (!mounted) return;
      final before = _van;
      setState(() {
        _ride = ride;
        _error = null;
      });
      if (_follow && _van != before) _showVan();
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    }
  }

  /// The van and the child's stop together, as close up as they fit.
  void _showVan() {
    _follow = true;
    _map.fitCamera(CameraFit.coordinates(coordinates: [_stop, ?_van], padding: const EdgeInsets.all(64), maxZoom: 16));
  }

  Widget _panel(BuildContext context) {
    final ride = _ride;
    final seat = widget.seat;
    final last = ride?['lastEvent'] as Map?;
    final active = ride?['active'] == true;
    final step = ride == null ? 0 : rideStep(active, last);
    final title = ride == null
        ? tr('Loading…')
        : switch (step) {
            3 => tr('Dropped off at {time}', {'time': clock(last!['at'])}),
            2 => tr('Picked up at {time}', {'time': clock(last!['at'])}),
            1 => tr('The van is on the way'),
            _ => tr('The van is not on the road right now'),
          };
    final detail = ride == null || !active
        ? null
        : (ride['updatedAt'] == null
            ? tr('Waiting for the van to share its location.')
            : tr('Location updated at {time}', {'time': clock(ride['updatedAt'])}));
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(liveRegion: true, child: Text(title, style: context.text.titleLarge)),
            if (_error != null)
              Text(_error!, style: TextStyle(color: Tone.bad.color))
            else if (detail != null)
              Text(detail, style: context.text.bodyMedium!.copyWith(color: muted)),
            if (step > 0) ...[const SizedBox(height: 16), JourneyStrip(step: step)],
            const SizedBox(height: 16),
            Row(
              children: [
                const RoundIcon(Icons.place_rounded),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(tr('Pickup at {time}', {'time': hhmm(seat['stop']['arrivalTime'])}), style: context.text.titleMedium),
                      Text(seat['stop']['pickupAddress'], style: context.text.bodyMedium!.copyWith(color: muted)),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: 28),
            PersonRow(
              name: seat['driver']['fullName'],
              detail: seat['vehicle'] == null ? null : Align(alignment: Alignment.centerLeft, child: Plate(seat['vehicle']['registrationNumber'])),
              trailing: ContactButtons(name: seat['driver']['fullName'], phone: seat['driver']['phoneNumber'], whatsApp: seat['driver']['whatsApp']),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final map = Stack(
      children: [
        FlutterMap(
          mapController: _map,
          options: MapOptions(
            initialCenter: _stop,
            initialZoom: 14,
            onPositionChanged: (_, byHand) {
              if (byHand) _follow = false;
            },
          ),
          children: [
            _tiles(),
            MarkerLayer(markers: [_pin(_stop), if (_van != null) _vanMarker(_van!)]),
            _credit(),
          ],
        ),
        Positioned(
          right: 12,
          bottom: 12,
          child: FloatingActionButton.small(
            onPressed: _showVan,
            backgroundColor: Colors.white,
            foregroundColor: brand,
            tooltip: _van == null ? tr('Show the pickup stop') : tr('Show the van'),
            child: Icon(_van == null ? Icons.place_rounded : Icons.airport_shuttle_rounded),
          ),
        ),
      ],
    );
    final size = MediaQuery.sizeOf(context);
    final panel = SingleChildScrollView(child: _panel(context));
    return Scaffold(
      appBar: AppBar(title: Text(widget.seat['student']['name'])),
      body: size.width > size.height && size.width >= 600
          ? Row(children: [Expanded(child: map), SizedBox(width: 360, child: panel)])
          : Column(children: [
              Expanded(child: map),
              ConstrainedBox(constraints: BoxConstraints(maxHeight: size.height * 0.55), child: panel),
            ]),
    );
  }
}
