import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../domain/fleet.dart';

AppLocalizations labels(BuildContext context) => AppLocalizations.of(context)!;

extension FleetStrings on AppLocalizations {
  String message(FleetIssue issue) => switch (issue) {
    FleetIssue.invalid => invalid,
    FleetIssue.unauthorized => unauthorized,
    FleetIssue.unavailable => unavailable,
    FleetIssue.storage => storage,
  };

  String direction(CrossingDirection direction) =>
      direction == CrossingDirection.enter ? enter : exit;

  String fixSource(LocationSource fix) => switch (fix) {
    LocationSource.redis => redis,
    LocationSource.postgres => postgres,
    LocationSource.demo => demoFix,
    LocationSource.none => noFix,
  };
}

String localTime(BuildContext context, DateTime time) {
  final date = time.toLocal();
  final locale = MaterialLocalizations.of(context);
  return '${locale.formatShortDate(date)} · ${locale.formatTimeOfDay(TimeOfDay.fromDateTime(date))}';
}

void feedback(BuildContext context, String value) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(value)));
}

class FleetPage extends StatelessWidget {
  const FleetPage({required this.children, super.key});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 950),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
        children: children,
      ),
    ),
  );
}
