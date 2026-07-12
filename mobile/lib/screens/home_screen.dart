import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart' as ll;
import 'package:provider/provider.dart';

import '../core/drive_feel_rating.dart';
import '../core/format.dart';
import '../core/home_forecast_copy.dart';
import '../core/route_comparison.dart';
import '../core/route_stats.dart';
import '../core/app_localizations.dart';
import '../services/storage.dart';
import '../state/app_state.dart';
import '../theme/glide_theme.dart';
import '../widgets/address_autocomplete_field.dart';
import '../widgets/calm_signal_chips.dart';
import '../widgets/congestion_legend.dart';
import '../widgets/drive_feel_badge.dart';
import '../widgets/commute_search_loading.dart';
import '../widgets/glide_ui.dart';
import '../widgets/location_picker_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool showOriginPicker = false;
  bool showRouteDetails = false;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final c = GlideTheme.of(context);
    final l = app.l10n;

    final awaitingTrip = app.destinationAddress.trim().isEmpty;
    final hasForecast = app.hasCommuteForecast;

    final originLabel = app.originMode == 'current'
        ? app.locationStatus == 'searching'
              ? l.text('Finding your location...')
              : app.locationStatus == 'ready'
              ? l.text('Current location')
              : l.text('Current location (unavailable)')
        : shortAddress(
                app.originPlace?.label ?? app.originPlace?.address ?? '',
              ) !=
              ''
        ? shortAddress(l.placeLabel(app.originPlace!.label))
        : l.text('Saved place');

    final destLabel = shortAddress(app.destinationAddress).isNotEmpty
        ? shortAddress(app.destinationAddress)
        : l.text('Destination');

    final placeSuggestions = StorageService.uniquePlaces(
      app.savedPlaces.where((p) => p.address.trim().isNotEmpty).toList(),
    );

    final quickPlaces = <SavedPlace>[];
    if (app.homeAddress.trim().isNotEmpty) {
      quickPlaces.add(
        SavedPlace(
          id: app.homeAddress.trim().toLowerCase(),
          label: 'Home',
          address: app.homeAddress.trim(),
        ),
      );
    }
    if (app.workAddress.trim().isNotEmpty &&
        app.workAddress.trim().toLowerCase() !=
            app.homeAddress.trim().toLowerCase()) {
      quickPlaces.add(
        SavedPlace(
          id: app.workAddress.trim().toLowerCase(),
          label: 'Work',
          address: app.workAddress.trim(),
        ),
      );
    }
    for (final place in placeSuggestions) {
      final addr = place.address.trim().toLowerCase();
      if (addr == app.homeAddress.trim().toLowerCase() ||
          addr == app.workAddress.trim().toLowerCase()) {
        continue;
      }
      quickPlaces.add(place);
      if (quickPlaces.length >= 5) break;
    }

    return GlideScaffold(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    PremiumPill(label: l.text(greeting()), color: c.flow2),
                    const SizedBox(height: 4),
                    Text(
                      l.text('Move better.'),
                      style: sora(
                        fontSize: 36,
                        fontWeight: FontWeight.w900,
                        color: c.ink,
                        height: 1.1,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => app.go('settings'),
                style: IconButton.styleFrom(
                  backgroundColor: c.card2,
                  minimumSize: const Size(48, 48),
                ),
                icon: Icon(Icons.tune_rounded, color: c.ink),
              ),
            ],
          ),
          const SizedBox(height: 20),
          GlideCard(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _tripRow(
                  c,
                  l.text('From'),
                  originLabel,
                  isStart: true,
                  onTap: () {
                    setState(() => showOriginPicker = !showOriginPicker);
                  },
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _mapPickButton(
                        context,
                        c,
                        l,
                        forDestination: false,
                        app: app,
                      ),
                      IconButton(
                        tooltip: l.text('Use current location'),
                        onPressed: app.locationStatus == 'searching'
                            ? null
                            : () {
                                app.setOriginCurrent();
                                setState(() => showOriginPicker = false);
                              },
                        style: IconButton.styleFrom(
                          minimumSize: const Size(40, 40),
                          padding: EdgeInsets.zero,
                          backgroundColor: app.originMode == 'current'
                              ? c.flow.withValues(alpha: 0.15)
                              : c.card2,
                        ),
                        icon: Icon(
                          Icons.my_location_rounded,
                          size: 20,
                          color: app.originMode == 'current' ? c.flow : c.ink2,
                        ),
                      ),
                    ],
                  ),
                ),
                if (showOriginPicker) ...[
                  const SizedBox(height: 8),
                  _originOption(
                    context,
                    app,
                    l.text('Current location'),
                    null,
                    app.originMode == 'current',
                  ),
                  ...placeSuggestions.map(
                    (p) => _originOption(
                      context,
                      app,
                      l.placeLabel(p.label),
                      p.address,
                      app.originMode == 'saved' && app.originPlace?.id == p.id,
                      place: p,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                _tripRow(
                  c,
                  l.text('To'),
                  null,
                  isStart: false,
                  child: AddressAutocompleteField(
                    value: app.destinationAddress,
                    hintText: l.text('Enter destination'),
                    clearTooltip: l.text('Clear destination'),
                    textStyle: TextStyle(
                      color: c.ink,
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                    ),
                    onChanged: app.setDestinationAddress,
                    onPlaceSelected: app.commitDestination,
                  ),
                  trailing: _mapPickButton(
                    context,
                    c,
                    l,
                    forDestination: true,
                    app: app,
                  ),
                ),
                if (quickPlaces.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: quickPlaces.map((place) {
                      final active =
                          app.destinationAddress.trim() == place.address.trim();
                      return InkWell(
                        onTap: () {
                          app.setDestinationAddress(place.address);
                          app.commitDestination(
                            place.address,
                            label: place.label,
                          );
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 8,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                place.label == 'Home'
                                    ? Icons.home_rounded
                                    : place.label == 'Work'
                                    ? Icons.work_rounded
                                    : Icons.history_rounded,
                                color: active ? c.flow : c.ink3,
                                size: 17,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                l.placeLabel(place.label),
                                style: TextStyle(
                                  color: active ? c.flow : c.ink,
                                  fontWeight: FontWeight.w900,
                                  decoration: active
                                      ? TextDecoration.underline
                                      : null,
                                  decorationColor: c.flow,
                                  decorationThickness: 2,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
                if (app.loading) ...[
                  const SizedBox(height: 16),
                  LinearProgressIndicator(
                    minHeight: 3,
                    borderRadius: BorderRadius.circular(99),
                    color: c.flow,
                    backgroundColor: c.line,
                  ),
                ],
              ],
            ),
          ),
          const SectionDivider(),
          GlideCard(
            child: _buildForecastCard(
              context,
              app: app,
              c: c,
              originLabel: originLabel,
              destLabel: destLabel,
              awaitingTrip: awaitingTrip,
              hasForecast: hasForecast,
            ),
          ),
          const SizedBox(height: 20),
          PrimaryButton(
            label: l.text('Review best route'),
            icon: Icons.arrow_forward_rounded,
            onPressed:
                app.destinationAddress.trim().isEmpty || !app.routesAvailable
                ? null
                : app.startDrive,
          ),
          SecondaryButton(
            label: l.text("View this week's flow"),
            onPressed: () => app.go('trends'),
          ),
        ],
      ),
    );
  }

  Widget _buildForecastCard(
    BuildContext context, {
    required AppState app,
    required GlideColors c,
    required String originLabel,
    required String destLabel,
    required bool awaitingTrip,
    required bool hasForecast,
  }) {
    final l = app.l10n;
    final route = hasForecast ? app.calmRoute! : null;
    final driveFeel = route != null
        ? computeDriveFeelRatingRelative(route, app.routes)
        : null;
    final badgeLabel = app.loading
        ? l.text('Planning your route')
        : hasForecast && driveFeel != null
        ? forecastStatusLabel(driveFeel, polish: l.isPolish)
        : awaitingTrip
        ? l.text('Waiting')
        : l.text('No route');
    final badgeColor = app.loading
        ? c.flow
        : hasForecast && driveFeel != null
        ? forecastStatusColor(driveFeel, c)
        : awaitingTrip
        ? c.ink3
        : c.hazard;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            IconLabel(
              icon: app.loading
                  ? Icons.route_rounded
                  : hasForecast && driveFeel != null
                  ? forecastStatusIcon(driveFeel)
                  : awaitingTrip
                  ? Icons.more_horiz_rounded
                  : Icons.error_outline_rounded,
              label: badgeLabel,
              color: badgeColor,
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (app.loading)
          CommuteSearchLoading(l10n: l, colors: c)
        else if (hasForecast)
          Builder(
            builder: (context) {
              final route = app.calmRoute!;
              final stats = computeRouteStats(route);
              final fastest = app.fastestRoute;
              final extraMinutes = fastest == null
                  ? 0
                  : ((route.seconds - fastest.seconds) / 60).round().clamp(
                      0,
                      999,
                    );
              final arrival = formatArrivalFromSeconds(route.seconds);
              final driveFeel = computeDriveFeelRatingRelative(route, app.routes);
              final tradeoff = formatTradeoffVsFastest(
                route,
                fastest,
                polish: l.isPolish,
              );
              final reasonTitle = calmPickReasonTitle(
                route,
                fastest,
                polish: l.isPolish,
                pool: app.routes,
              );
              final reasonDetail = calmPickReasonDetail(
                route,
                fastest,
                l,
                pool: app.routes,
              );

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: 118,
                        height: 118,
                        child: DriveFeelBadge(
                          rating: driveFeel,
                          size: 112,
                        ),
                      ),
                      const SizedBox(width: 18),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l.text('BEST CHOICE NOW'),
                              style: sora(
                                color: c.reward,
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.1,
                              ),
                            ),

                            const SizedBox(height: 8),
                            Text(
                              l.text('Leave now.'),
                              style: sora(
                                color: c.ink,
                                fontSize: 29,
                                fontWeight: FontWeight.w900,
                                height: 1,
                                letterSpacing: -.6,
                              ),
                            ),
                            const SizedBox(height: 9),
                            Text(
                              l.isPolish
                                  ? '${formatMinutes(route.seconds)} min · na miejscu o $arrival'
                                  : '${formatMinutes(route.seconds)} min · arrive $arrival',
                              style: TextStyle(
                                color: c.ink2,
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SectionDivider(),
                  Text(
                    l.text('WHY THIS ROUTE'),
                    style: sora(
                      color: c.ink3,
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.3,
                    ),
                  ),
                  const SizedBox(height: 16),
                  _routeReason(
                    c,
                    icon: Icons.waves_rounded,
                    color: c.reward,
                    title: reasonTitle,
                    detail: reasonDetail,
                  ),
                  const SizedBox(height: 18),
                  _routeReason(
                    c,
                    icon: extraMinutes == 0
                        ? Icons.bolt_rounded
                        : Icons.balance_rounded,
                    color: c.flow,
                    title: timeTradeoffTitle(extraMinutes, l),
                    detail: tradeoff,
                  ),
                  const SizedBox(height: 18),
                  _routeReason(
                    c,
                    icon: Icons.route_rounded,
                    color: c.flow2,
                    title:
                        '${formatDistance(route.meters)} · ${l.turns(stats.turns)}',
                    detail: l.isPolish
                        ? '$originLabel → $destLabel'
                        : '$originLabel to $destLabel',
                  ),
                  const SizedBox(height: 10),
                  TextButton.icon(
                    onPressed: () =>
                        setState(() => showRouteDetails = !showRouteDetails),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      foregroundColor: c.flow,
                    ),
                    icon: AnimatedRotation(
                      turns: showRouteDetails ? .5 : 0,
                      duration: const Duration(milliseconds: 220),
                      child: const Icon(Icons.keyboard_arrow_down_rounded),
                    ),
                    label: Text(
                      showRouteDetails
                          ? l.text('Hide route details')
                          : l.text('How this route feels'),
                      style: const TextStyle(fontWeight: FontWeight.w900),
                    ),
                  ),
                  AnimatedCrossFade(
                    duration: const Duration(milliseconds: 260),
                    crossFadeState: showRouteDetails
                        ? CrossFadeState.showSecond
                        : CrossFadeState.showFirst,
                    firstChild: const SizedBox.shrink(),
                    secondChild: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 8),
                        Text(
                          l.text(
                            'Glide weighs traffic, stops, lights, bumps and turns to estimate how the drive will feel. Items you care about most are highlighted.',
                          ),
                          style: TextStyle(
                            color: c.ink2,
                            fontWeight: FontWeight.w600,
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: 16),
                        CongestionBreakdownBar(route: route),
                        const SizedBox(height: 16),
                        CalmSignalChips(route: route, showTrafficChip: false),
                      ],
                    ),
                  ),
                ],
              );
            },
          )
        else
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Column(
              children: [
                Icon(
                  awaitingTrip
                      ? Icons.route_outlined
                      : Icons.location_off_outlined,
                  color: c.ink3,
                  size: 40,
                ),
                const SizedBox(height: 12),
                Text(
                  awaitingTrip
                      ? l.text('Enter a destination to check the route')
                      : l.text(app.routeError ?? 'No route for this trip'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: awaitingTrip ? c.ink2 : c.hazard,
                    fontWeight: FontWeight.w600,
                    height: 1.4,
                  ),
                ),
                if (!awaitingTrip) ...[
                  const SizedBox(height: 8),
                  Text(
                    l.text('Try another start or destination.'),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: c.ink2, fontSize: 13),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }

  Widget _routeReason(
    GlideColors c, {
    required IconData icon,
    required Color color,
    required String title,
    required String detail,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: color, size: 25),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: sora(
                  color: c.ink,
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                detail,
                style: TextStyle(
                  color: c.ink2,
                  fontWeight: FontWeight.w600,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _tripRow(
    GlideColors c,
    String label,
    String? value, {
    required bool isStart,
    VoidCallback? onTap,
    Widget? child,
    Widget? trailing,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 12,
          height: 12,
          margin: const EdgeInsets.only(top: 6),
          decoration: BoxDecoration(
            color: isStart ? c.flow : c.reward,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: TextStyle(color: c.ink3, fontSize: 12)),
              const SizedBox(height: 2),
              if (child != null)
                child
              else
                InkWell(
                  onTap: onTap,
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            value ?? '',
                            style: TextStyle(
                              color: c.ink,
                              fontWeight: FontWeight.w700,
                              fontSize: 16,
                            ),
                          ),
                        ),
                        if (onTap != null)
                          Icon(
                            Icons.expand_more_rounded,
                            size: 20,
                            color: c.ink3,
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: 4), trailing],
      ],
    );
  }

  Widget _mapPickButton(
    BuildContext context,
    GlideColors c,
    AppLocalizations l, {
    required bool forDestination,
    required AppState app,
  }) {
    return IconButton(
      tooltip: l.text('Pick on map'),
      onPressed: () => _pickOnMap(
        context,
        app: app,
        forDestination: forDestination,
      ),
      style: IconButton.styleFrom(
        minimumSize: const Size(40, 40),
        padding: EdgeInsets.zero,
        backgroundColor: c.card2,
      ),
      icon: Icon(Icons.map_outlined, size: 20, color: c.ink2),
    );
  }

  Future<void> _pickOnMap(
    BuildContext context, {
    required AppState app,
    required bool forDestination,
  }) async {
    ll.LatLng? initial;
    if (forDestination) {
      if (app.currentLocation != null) {
        initial = ll.LatLng(app.currentLocation!.lat, app.currentLocation!.lng);
      }
    } else if (app.originMode == 'current' && app.currentLocation != null) {
      initial = ll.LatLng(app.currentLocation!.lat, app.currentLocation!.lng);
    } else if (app.originPlace?.lat != null && app.originPlace?.lng != null) {
      initial = ll.LatLng(app.originPlace!.lat!, app.originPlace!.lng!);
    }

    final result = await Navigator.push<LocationPickResult>(
      context,
      MaterialPageRoute(
        builder: (_) => LocationPickerScreen(
          initialCenter: initial,
          l10n: app.l10n,
        ),
      ),
    );
    if (result == null || !mounted) return;

    if (forDestination) {
      await app.setDestinationFromMap(
        result.lat,
        result.lng,
        result.address,
      );
    } else {
      await app.setOriginFromMap(result.lat, result.lng, result.address);
      setState(() => showOriginPicker = false);
    }
  }

  Widget _originOption(
    BuildContext context,
    AppState app,
    String label,
    String? address,
    bool active, {
    SavedPlace? place,
  }) {
    final c = GlideTheme.of(context);
    final subtitle = address != null && shortAddress(address) != label
        ? shortAddress(address)
        : null;
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      title: Text(
        label,
        style: TextStyle(
          color: active ? c.flow : c.ink,
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: subtitle != null
          ? Text(subtitle, style: TextStyle(color: c.ink2, fontSize: 12))
          : null,
      onTap: () {
        if (place != null) {
          app.setOriginPlace(place);
        } else {
          app.setOriginCurrent();
        }
        setState(() => showOriginPicker = false);
      },
    );
  }
}
