import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme.dart';
import '../domain/fleet.dart';
import 'fleet_map.dart';
import 'providers.dart';
import 'strings.dart';

class Dashboard extends ConsumerStatefulWidget {
  const Dashboard({super.key});

  @override
  ConsumerState<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends ConsumerState<Dashboard> {
  String? _zone;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(fleetProvider);
    final selected = ref.watch(vehicleFilterProvider);
    final snapshot = state.snapshot;
    final vehicle =
        snapshot?.vehicles.where((row) => row.id == selected).firstOrNull ??
        snapshot?.vehicles.firstOrNull;
    final l = labels(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return FleetPage(
      children: [
        Row(
          children: [
            Expanded(child: Text(l.map, style: theme.textTheme.headlineMedium)),
            const SizedBox(width: 8),
            Flexible(child: _LinkStatus(state)),
          ],
        ),
        if (state.issue case final issue?) IssueNotice(l.message(issue)),
        if (snapshot == null) ...[
          const SizedBox(height: 16),
          if (state.busy || !state.started)
            LinearProgressIndicator(semanticsLabel: l.load)
          else
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(state.connected ? l.noFleet : l.connectHint),
            ),
        ] else ...[
          const SizedBox(height: 6),
          Row(
            children: [
              Icon(
                Icons.schedule_rounded,
                size: 16,
                color: colors.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${l.snapshot} · ${localTime(context, snapshot.fetchedAt)}',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (state.demo) ...[
            FilledButton.icon(
              key: const ValueKey('advance'),
              style: FilledButton.styleFrom(
                backgroundColor: context.fleet.accent,
                foregroundColor: context.fleet.onAccent,
              ),
              icon: const Icon(Icons.play_arrow_rounded),
              label: Text(l.advance),
              onPressed: state.busy || !state.online
                  ? null
                  : () => ref.read(fleetProvider.notifier).replay(),
            ),
            const SizedBox(height: 14),
          ],
          FleetMap(
            snapshot: snapshot,
            selectedVehicle: vehicle?.id,
            selectedZone: _zone,
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(
                Icons.pinch_outlined,
                size: 15,
                color: colors.onSurfaceVariant,
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  l.zoomHint,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (snapshot.zones.isNotEmpty)
            SectionCard(
              icon: Icons.layers_outlined,
              title: l.zones,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final (index, zone) in snapshot.zones.indexed)
                      FilterChip(
                        key: ValueKey('zone-${zone.id}'),
                        label: Text(zone.label),
                        selected: _zone == zone.id,
                        avatar: Icon(
                          Icons.square_rounded,
                          color: zoneColor(colors, index),
                          size: 15,
                        ),
                        onSelected: (selected) =>
                            setState(() => _zone = selected ? zone.id : null),
                      ),
                  ],
                ),
              ],
            ),
          if (vehicle != null) ...[
            DropdownButtonFormField<String>(
              key: ValueKey('vehicle-${vehicle.id}'),
              initialValue: vehicle.id,
              borderRadius: BorderRadius.circular(16),
              decoration: InputDecoration(
                labelText: l.vehicle,
                prefixIcon: const Icon(Icons.local_shipping_outlined),
              ),
              items: [
                for (final row in snapshot.vehicles)
                  DropdownMenuItem(value: row.id, child: Text(row.label)),
              ],
              onChanged: (value) =>
                  ref.read(vehicleFilterProvider.notifier).select(value),
            ),
            const SizedBox(height: 12),
            _VehicleDetail(
              vehicle: vehicle,
              snapshot: snapshot,
              demo: state.demo,
            ),
          ],
        ],
      ],
    );
  }
}

class _LinkStatus extends StatelessWidget {
  const _LinkStatus(this.state);
  final FleetState state;

  @override
  Widget build(BuildContext context) {
    final labelsFor = labels(context);
    final theme = Theme.of(context);
    final palette = context.fleet;
    final cached = state.cacheOnly;
    final connected =
        state.connected &&
        state.online &&
        !cached &&
        state.issue != FleetIssue.unavailable;
    final color = cached
        ? palette.warning
        : connected
        ? palette.live
        : theme.colorScheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(30),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (connected)
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            )
          else
            Icon(
              cached ? Icons.inventory_2_outlined : Icons.cloud_off_outlined,
              size: 15,
              color: color,
            ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              cached
                  ? labelsFor.cache
                  : connected
                  ? state.demo
                        ? labelsFor.demo
                        : labelsFor.live
                  : labelsFor.offline,
              key: const ValueKey('fleet-link'),
              style: theme.textTheme.labelMedium?.copyWith(
                color: color,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _VehicleDetail extends StatelessWidget {
  const _VehicleDetail({
    required this.vehicle,
    required this.snapshot,
    required this.demo,
  });
  final VehicleStatus vehicle;
  final FleetSnapshot snapshot;
  final bool demo;

  @override
  Widget build(BuildContext context) {
    final l = labels(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final palette = context.fleet;
    final fix = vehicle.fix;
    Widget row(IconData icon, Widget child) => Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          Icon(icon, size: 17, color: colors.onSurfaceVariant),
          const SizedBox(width: 8),
          Expanded(child: child),
        ],
      ),
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    gradient: palette.hero,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    Icons.local_shipping_rounded,
                    color: palette.accent,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(vehicle.label, style: theme.textTheme.titleLarge),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (fix == null)
              row(Icons.gps_off_rounded, Text(l.noFix))
            else ...[
              row(
                Icons.schedule_rounded,
                Text(
                  '${l.lastFix} · ${localTime(context, fix.at)}',
                  key: const ValueKey('last-fix'),
                ),
              ),
              if (!demo &&
                  DateTime.now().difference(fix.at) >
                      const Duration(minutes: 2))
                row(
                  Icons.warning_amber_rounded,
                  Text(l.stale, style: TextStyle(color: colors.error)),
                ),
              row(
                Icons.my_location_rounded,
                Text(
                  '${fix.point.latitude.toStringAsFixed(6)}, ${fix.point.longitude.toStringAsFixed(6)}',
                ),
              ),
              row(
                Icons.satellite_alt_outlined,
                Text('${l.source} · ${l.fixSource(vehicle.source)}'),
              ),
              const SizedBox(height: 12),
              if (fix.zoneIds.isEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    l.outside,
                    key: const ValueKey('outside'),
                    style: theme.textTheme.labelLarge,
                  ),
                )
              else
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final id in fix.zoneIds)
                      Chip(
                        key: ValueKey('in-zone-$id'),
                        avatar: Icon(
                          Icons.location_on_rounded,
                          size: 17,
                          color: zoneColor(
                            colors,
                            snapshot.zones.indexWhere((zone) => zone.id == id),
                          ),
                        ),
                        label: Text(snapshot.zone(id)?.label ?? id),
                      ),
                  ],
                ),
            ],
          ],
        ),
      ),
    );
  }
}

enum _EventFilter { all, enter, exit }

class EventsPage extends ConsumerStatefulWidget {
  const EventsPage({super.key});
  @override
  ConsumerState<EventsPage> createState() => _EventsPageState();
}

class _EventsPageState extends ConsumerState<EventsPage> {
  _EventFilter _filter = _EventFilter.all;
  String? _vehicle;

  @override
  Widget build(BuildContext context) {
    final l = labels(context);
    final state = ref.watch(fleetProvider);
    final snapshot = state.snapshot;
    final theme = Theme.of(context);
    final choices = {
      _EventFilter.all: l.allEvents,
      _EventFilter.enter: l.enter,
      _EventFilter.exit: l.exit,
    };
    final matches =
        snapshot?.events
            .where(
              (event) =>
                  (_vehicle == null || _vehicle == event.vehicleId) &&
                  (_filter == _EventFilter.all ||
                      _filter.name == event.direction.name),
            )
            .toList() ??
        [];
    return FleetPage(
      children: [
        Text(l.events, style: theme.textTheme.headlineMedium),
        const SizedBox(height: 8),
        if (state.cacheOnly)
          Row(
            children: [
              Icon(
                Icons.inventory_2_outlined,
                size: 16,
                color: context.fleet.warning,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  l.cache,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: context.fleet.warning,
                  ),
                ),
              ),
            ],
          ),
        if (snapshot != null && snapshot.vehicles.isNotEmpty) ...[
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('events-vehicle'),
            initialValue: _vehicle ?? '',
            isExpanded: true,
            borderRadius: BorderRadius.circular(16),
            decoration: InputDecoration(
              labelText: l.vehicle,
              prefixIcon: const Icon(Icons.local_shipping_outlined),
            ),
            items: [
              DropdownMenuItem(value: '', child: Text(l.allVehicles)),
              for (final van in snapshot.vehicles)
                DropdownMenuItem(value: van.id, child: Text(van.label)),
            ],
            onChanged: (value) =>
                setState(() => _vehicle = value == '' ? null : value),
          ),
          const SizedBox(height: 12),
        ],
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final entry in choices.entries)
              ChoiceChip(
                key: ValueKey('events-${entry.key.name}'),
                showCheckmark: false,
                avatar: Icon(switch (entry.key) {
                  _EventFilter.all => Icons.swap_horiz_rounded,
                  _EventFilter.enter => Icons.login_rounded,
                  _EventFilter.exit => Icons.logout_rounded,
                }, size: 18),
                selected: entry.key == _filter,
                label: Text(entry.value),
                onSelected: (_) => setState(() => _filter = entry.key),
              ),
          ],
        ),
        const SizedBox(height: 14),
        if (matches.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 28),
            child: Column(
              children: [
                CircleAvatar(
                  radius: 32,
                  backgroundColor: theme.colorScheme.primaryContainer,
                  child: Icon(
                    Icons.route_outlined,
                    size: 30,
                    color: theme.colorScheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  l.noEvents,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        for (final event in matches)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Card(
              key: ValueKey(
                'event-${event.direction.name}-${event.zoneId}-${event.id}',
              ),
              margin: EdgeInsets.zero,
              child: ListTile(
                contentPadding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
                leading: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color:
                        (event.direction == CrossingDirection.enter
                                ? context.fleet.enter
                                : context.fleet.exit)
                            .withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    event.direction == CrossingDirection.enter
                        ? Icons.login_rounded
                        : Icons.logout_rounded,
                    color: event.direction == CrossingDirection.enter
                        ? context.fleet.enter
                        : context.fleet.exit,
                  ),
                ),
                title: Text(
                  '${l.direction(event.direction)} · ${snapshot?.zone(event.zoneId)?.label ?? event.zoneId}',
                ),
                subtitle: Text(
                  '${snapshot?.vehicle(event.vehicleId)?.label ?? event.vehicleId} · ${localTime(context, event.at)}',
                ),
              ),
            ),
          ),
      ],
    );
  }
}
