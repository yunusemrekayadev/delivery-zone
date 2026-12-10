import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
        if (state.issue case final issue?)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              l.message(issue),
              style: TextStyle(color: colors.error),
            ),
          ),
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
          const SizedBox(height: 8),
          Text('${l.snapshot} · ${localTime(context, snapshot.fetchedAt)}'),
          const SizedBox(height: 14),
          if (state.demo)
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                key: const ValueKey('advance'),
                icon: const Icon(Icons.play_arrow_outlined),
                label: Text(l.advance),
                onPressed: state.busy || !state.online
                    ? null
                    : () => ref.read(fleetProvider.notifier).replay(),
              ),
            ),
          const SizedBox(height: 10),
          FleetMap(
            snapshot: snapshot,
            selectedVehicle: vehicle?.id,
            selectedZone: _zone,
          ),
          const SizedBox(height: 6),
          Text(l.zoomHint, style: theme.textTheme.labelSmall),
          const SizedBox(height: 14),
          if (snapshot.zones.isNotEmpty) ...[
            Text(l.zones, style: theme.textTheme.titleMedium),
            const SizedBox(height: 6),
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
            const SizedBox(height: 14),
          ],
          if (vehicle != null) ...[
            DropdownButtonFormField<String>(
              key: ValueKey('vehicle-${vehicle.id}'),
              initialValue: vehicle.id,
              decoration: InputDecoration(labelText: l.vehicle),
              items: [
                for (final row in snapshot.vehicles)
                  DropdownMenuItem(value: row.id, child: Text(row.label)),
              ],
              onChanged: (value) =>
                  ref.read(vehicleFilterProvider.notifier).select(value),
            ),
            const SizedBox(height: 10),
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
    final colors = Theme.of(context).colorScheme;
    final cached = state.cacheOnly;
    final connected =
        state.connected &&
        state.online &&
        !cached &&
        state.issue != FleetIssue.unavailable;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
      decoration: BoxDecoration(
        color: connected
            ? colors.primaryContainer
            : colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(30),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(connected ? Icons.sensors : Icons.cloud_off_outlined, size: 16),
          const SizedBox(width: 5),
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
              style: Theme.of(context).textTheme.labelMedium,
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
    final fix = vehicle.fix;
    return Card(
      color: theme.colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(vehicle.label, style: theme.textTheme.titleLarge),
            const SizedBox(height: 6),
            if (fix == null)
              Text(l.noFix)
            else ...[
              Text(
                '${l.lastFix} · ${localTime(context, fix.at)}',
                key: const ValueKey('last-fix'),
              ),
              if (!demo &&
                  DateTime.now().difference(fix.at) >
                      const Duration(minutes: 2))
                Text(l.stale, style: TextStyle(color: theme.colorScheme.error)),
              Text(
                '${fix.point.latitude.toStringAsFixed(6)}, ${fix.point.longitude.toStringAsFixed(6)}',
              ),
              Text('${l.source} · ${l.fixSource(vehicle.source)}'),
              const SizedBox(height: 10),
              if (fix.zoneIds.isEmpty)
                Text(l.outside, key: const ValueKey('outside'))
              else
                Wrap(
                  spacing: 6,
                  runSpacing: 5,
                  children: [
                    for (final id in fix.zoneIds)
                      Chip(
                        key: ValueKey('in-zone-$id'),
                        avatar: const Icon(
                          Icons.location_on_outlined,
                          size: 17,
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
        if (state.cacheOnly) Text(l.cache),
        if (snapshot != null && snapshot.vehicles.isNotEmpty) ...[
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: const ValueKey('events-vehicle'),
            initialValue: _vehicle ?? '',
            isExpanded: true,
            decoration: InputDecoration(labelText: l.vehicle),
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
                selected: entry.key == _filter,
                label: Text(entry.value),
                onSelected: (_) => setState(() => _filter = entry.key),
              ),
          ],
        ),
        const SizedBox(height: 14),
        if (matches.isEmpty) Text(l.noEvents),
        for (final event in matches)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Card(
              key: ValueKey(
                'event-${event.direction.name}-${event.zoneId}-${event.id}',
              ),
              color: theme.colorScheme.surfaceContainerLow,
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: event.direction == CrossingDirection.enter
                      ? theme.colorScheme.primaryContainer
                      : theme.colorScheme.tertiaryContainer,
                  child: Icon(
                    event.direction == CrossingDirection.enter
                        ? Icons.login
                        : Icons.logout,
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
