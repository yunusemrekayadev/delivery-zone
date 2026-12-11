import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/preferences.dart';
import '../../../core/theme.dart';
import '../domain/fleet.dart';
import 'providers.dart';
import 'strings.dart';

class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsState();
}

class _SettingsState extends ConsumerState<SettingsPage> {
  final _access = TextEditingController();

  @override
  void dispose() {
    _access.dispose();
    super.dispose();
  }

  Future<void> _change({required bool connect}) async {
    FocusScope.of(context).unfocus();
    final controller = ref.read(fleetProvider.notifier);
    final result = connect
        ? await controller.connect(_access.text.trim())
        : await controller.disconnect();
    if (!mounted) return;
    switch (result) {
      case Ok():
        _access.clear();
      case Err(:final issue):
        feedback(context, labels(context).message(issue));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = labels(context);
    final state = ref.watch(fleetProvider);
    final preferences = ref.watch(preferencesProvider);
    final names = {
      ThemeMode.system: l.system,
      ThemeMode.light: l.light,
      ThemeMode.dark: l.dark,
    };
    return FleetPage(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 16),
          child: Text(
            l.settings,
            style: Theme.of(context).textTheme.headlineMedium,
          ),
        ),
        SectionCard(
          icon: Icons.tune_rounded,
          title: l.preferences,
          children: [
            DropdownButtonFormField<ThemeMode>(
              key: const ValueKey('theme'),
              initialValue: preferences.theme,
              borderRadius: BorderRadius.circular(16),
              decoration: InputDecoration(
                labelText: l.appearance,
                prefixIcon: const Icon(Icons.palette_outlined),
              ),
              items: [
                for (final row in names.entries)
                  DropdownMenuItem(value: row.key, child: Text(row.value)),
              ],
              onChanged: (value) async {
                if (value != null &&
                    !await ref
                        .read(preferencesProvider.notifier)
                        .theme(value) &&
                    context.mounted) {
                  feedback(context, l.storage);
                }
              },
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              key: const ValueKey('language'),
              initialValue: preferences.language,
              borderRadius: BorderRadius.circular(16),
              decoration: InputDecoration(
                labelText: l.language,
                prefixIcon: const Icon(Icons.translate_rounded),
              ),
              items: const [
                DropdownMenuItem(value: 'en', child: Text('English')),
                DropdownMenuItem(value: 'tr', child: Text('Türkçe')),
              ],
              onChanged: (value) async {
                if (value != null &&
                    !await ref
                        .read(preferencesProvider.notifier)
                        .language(value) &&
                    context.mounted) {
                  feedback(context, l.storage);
                }
              },
            ),
          ],
        ),
        SectionCard(
          icon: Icons.router_outlined,
          title: state.demo ? l.demoSettings : l.connection,
          children: [
            if (state.demo) ...[
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                key: const ValueKey('simulate-offline'),
                title: Text(l.simulateOffline),
                value: !state.online,
                onChanged: state.busy
                    ? null
                    : (value) =>
                          ref.read(fleetProvider.notifier).demoOnline(!value),
              ),
            ] else if (state.connected) ...[
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  Icons.verified_rounded,
                  color: context.fleet.live,
                ),
                title: Text(l.live),
              ),
              OutlinedButton.icon(
                key: const ValueKey('disconnect'),
                onPressed: state.busy ? null : () => _change(connect: false),
                icon: const Icon(Icons.link_off_rounded),
                label: Text(l.disconnect),
              ),
            ] else ...[
              TextField(
                key: const ValueKey('read-key'),
                controller: _access,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  labelText: l.readKey,
                  prefixIcon: const Icon(Icons.key_outlined),
                ),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                key: const ValueKey('connect'),
                onPressed: state.busy || !state.started
                    ? null
                    : () => _change(connect: true),
                icon: const Icon(Icons.login_rounded),
                label: Text(l.connect),
              ),
            ],
            if (state.busy) ...[
              const SizedBox(height: 12),
              LinearProgressIndicator(semanticsLabel: l.load),
            ],
          ],
        ),
      ],
    );
  }
}
