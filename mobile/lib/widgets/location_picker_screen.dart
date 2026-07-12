import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' as ll;

import '../core/app_localizations.dart';
import '../services/geolocation.dart';
import '../services/places_api.dart';
import '../theme/glide_theme.dart';
import '../widgets/glide_ui.dart';

const _tileUrl =
    'https://{s}.basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}{r}.png';
const _defaultCenter = ll.LatLng(51.1079, 17.0385);

class LocationPickResult {
  final double lat;
  final double lng;
  final String address;

  const LocationPickResult({
    required this.lat,
    required this.lng,
    required this.address,
  });
}

class LocationPickerScreen extends StatefulWidget {
  final ll.LatLng? initialCenter;
  final AppLocalizations l10n;

  const LocationPickerScreen({
    super.key,
    this.initialCenter,
    required this.l10n,
  });

  @override
  State<LocationPickerScreen> createState() => _LocationPickerScreenState();
}

class _LocationPickerScreenState extends State<LocationPickerScreen> {
  final _mapController = MapController();
  final _placesApi = PlacesApi();
  final _geolocation = GeolocationService();

  Timer? _debounce;
  ll.LatLng _center = _defaultCenter;
  String? _resolvedAddress;
  bool _resolving = false;
  bool _confirming = false;
  bool _centeringOnUser = false;

  @override
  void initState() {
    super.initState();
    _center = widget.initialCenter ?? _defaultCenter;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _resolveAddress(_center);
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _onMapMoved(ll.LatLng center) {
    _center = center;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      _resolveAddress(center);
    });
  }

  Future<void> _resolveAddress(ll.LatLng center) async {
    setState(() => _resolving = true);
    final result = await _placesApi.reverseGeocode(center.latitude, center.longitude);
    if (!mounted) return;
    setState(() {
      _resolving = false;
      _resolvedAddress = result?.address;
    });
  }

  Future<void> _centerOnUser() async {
    setState(() => _centeringOnUser = true);
    try {
      final pos = await _geolocation.getCurrentPosition();
      final center = ll.LatLng(pos.lat, pos.lng);
      _mapController.move(center, _mapController.camera.zoom);
      _center = center;
      await _resolveAddress(center);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(widget.l10n.text('Could not get your location.')),
        ),
      );
    } finally {
      if (mounted) setState(() => _centeringOnUser = false);
    }
  }

  Future<void> _confirm() async {
    setState(() => _confirming = true);
    final result = await _placesApi.reverseGeocode(
      _center.latitude,
      _center.longitude,
    );
    if (!mounted) return;
    setState(() => _confirming = false);

    if (result == null || result.address.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(widget.l10n.text('Could not resolve address.')),
        ),
      );
      return;
    }

    Navigator.pop(
      context,
      LocationPickResult(
        lat: result.lat,
        lng: result.lng,
        address: result.address,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = GlideTheme.of(context);
    final l = widget.l10n;
    final canConfirm = !_confirming && !_resolving;

    return Scaffold(
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: _center,
              initialZoom: 15,
              interactionOptions: const InteractionOptions(
                flags:
                    InteractiveFlag.drag |
                    InteractiveFlag.pinchZoom |
                    InteractiveFlag.doubleTapZoom,
              ),
              onPositionChanged: (position, _) {
                _onMapMoved(position.center);
              },
            ),
            children: [
              TileLayer(
                urlTemplate: _tileUrl,
                subdomains: const ['a', 'b', 'c', 'd'],
                userAgentPackageName: 'com.glide.commute',
              ),
            ],
          ),
          IgnorePointer(
            child: Center(
              child: Transform.translate(
                offset: const Offset(0, -18),
                child: Icon(
                  Icons.location_on_rounded,
                  size: 44,
                  color: c.reward,
                  shadows: [
                    Shadow(
                      color: c.ink.withValues(alpha: 0.25),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
              ),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: () => Navigator.pop(context),
                        style: IconButton.styleFrom(
                          backgroundColor: c.card.withValues(alpha: 0.94),
                        ),
                        icon: Icon(Icons.close_rounded, color: c.ink),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          l.text('Pick on map'),
                          style: sora(
                            color: c.ink,
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: l.text('Use current location'),
                        onPressed: _centeringOnUser ? null : _centerOnUser,
                        style: IconButton.styleFrom(
                          backgroundColor: c.card.withValues(alpha: 0.94),
                        ),
                        icon: _centeringOnUser
                            ? SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: c.flow,
                                ),
                              )
                            : Icon(Icons.my_location_rounded, color: c.flow),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                  child: GlideCard(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          l.text('Move the map to place the pin'),
                          style: TextStyle(
                            color: c.ink2,
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 10),
                        if (_resolving)
                          Row(
                            children: [
                              SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: c.flow,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Text(
                                l.text('Resolving address...'),
                                style: TextStyle(
                                  color: c.ink2,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          )
                        else
                          Text(
                            _resolvedAddress ??
                                l.text('Could not resolve address.'),
                            style: TextStyle(
                              color: _resolvedAddress != null ? c.ink : c.hazard,
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                              height: 1.35,
                            ),
                          ),
                        const SizedBox(height: 14),
                        PrimaryButton(
                          label: l.text('Confirm location'),
                          icon: Icons.check_rounded,
                          onPressed: canConfirm ? _confirm : null,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
