import 'package:flutter/material.dart';

import '../../../core/theme.dart';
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

/// Rounded card with an icon-led title for grouping related content.
class SectionCard extends StatelessWidget {
  const SectionCard({required this.children, this.icon, this.title, super.key});
  final IconData? icon;
  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (title case final title?) ...[
              Row(
                children: [
                  if (icon case final icon?) ...[
                    Icon(icon, size: 20, color: theme.colorScheme.primary),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Text(title, style: theme.textTheme.titleMedium),
                  ),
                ],
              ),
              const SizedBox(height: 12),
            ],
            ...children,
          ],
        ),
      ),
    );
  }
}

/// The app mark: a delivery van on the route gradient.
class FleetMark extends StatelessWidget {
  const FleetMark({this.size = 34, super.key});
  final double size;

  @override
  Widget build(BuildContext context) {
    final palette = context.fleet;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: palette.hero,
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      child: Icon(
        Icons.local_shipping_rounded,
        color: palette.accent,
        size: size * 0.56,
      ),
    );
  }
}

/// Inline notice for errors.
class IssueNotice extends StatelessWidget {
  const IssueNotice(this.message, {super.key});
  final String message;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.errorContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(
            Icons.error_outline_rounded,
            size: 20,
            color: colors.onErrorContainer,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: colors.onErrorContainer),
            ),
          ),
        ],
      ),
    );
  }
}
