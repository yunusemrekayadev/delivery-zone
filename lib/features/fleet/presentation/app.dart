import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/preferences.dart';
import '../../../l10n/app_localizations.dart';
import 'dashboard.dart';
import 'providers.dart';
import 'settings.dart';
import 'strings.dart';

ThemeData _theme(Brightness brightness) {
  final colors = ColorScheme.fromSeed(
    seedColor: const Color(0xff194e57),
    brightness: brightness,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: colors,
    appBarTheme: AppBarTheme(
      backgroundColor: colors.surface,
      scrolledUnderElevation: 0,
    ),
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(),
    ),
    navigationBarTheme: const NavigationBarThemeData(height: 66),
    cardTheme: const CardThemeData(elevation: 0, margin: EdgeInsets.zero),
  );
}

class DeliveryApp extends ConsumerStatefulWidget {
  const DeliveryApp({this.ready = true, super.key});
  final bool ready;
  @override
  ConsumerState<DeliveryApp> createState() => _DeliveryAppState();
}

class _DeliveryAppState extends ConsumerState<DeliveryApp> {
  late final _router = GoRouter(
    routes: [
      ShellRoute(
        builder: (context, state, child) =>
            _Shell(path: state.uri.path, child: child),
        routes: [
          GoRoute(path: '/', builder: (_, _) => const Dashboard()),
          GoRoute(path: '/events', builder: (_, _) => const EventsPage()),
          GoRoute(path: '/settings', builder: (_, _) => const SettingsPage()),
        ],
      ),
    ],
  );

  @override
  void initState() {
    super.initState();
    if (widget.ready) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ref.read(fleetProvider.notifier).start();
      });
    }
  }

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final preferences = ref.watch(preferencesProvider);
    final locale = Locale(preferences.language);
    if (!widget.ready) {
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        locale: locale,
        theme: _theme(Brightness.light),
        darkTheme: _theme(Brightness.dark),
        themeMode: preferences.theme,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) =>
              Scaffold(body: Center(child: Text(labels(context).startup))),
        ),
      );
    }
    return MaterialApp.router(
      routerConfig: _router,
      debugShowCheckedModeBanner: false,
      locale: locale,
      theme: _theme(Brightness.light),
      darkTheme: _theme(Brightness.dark),
      themeMode: preferences.theme,
      onGenerateTitle: (context) => labels(context).app,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
    );
  }
}

class _Shell extends ConsumerWidget {
  const _Shell({required this.path, required this.child});
  final String path;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = labels(context);
    final fleet = ref.watch(fleetProvider);
    const paths = ['/', '/events', '/settings'];
    final titles = [l.map, l.events, l.settings];
    const icons = [
      Icons.map_outlined,
      Icons.swap_horiz_outlined,
      Icons.settings_outlined,
    ];
    final index = paths.indexOf(path);
    final wide = MediaQuery.sizeOf(context).width >= 850;
    return Scaffold(
      appBar: AppBar(
        leading: const Icon(Icons.local_shipping_outlined),
        title: Text(l.app),
        actions: [
          IconButton(
            key: const ValueKey('refresh'),
            tooltip: l.refresh,
            onPressed: fleet.busy || !fleet.connected || !fleet.online
                ? null
                : () => ref.read(fleetProvider.notifier).refresh(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: wide
          ? Row(
              children: [
                NavigationRail(
                  selectedIndex: index,
                  labelType: NavigationRailLabelType.all,
                  onDestinationSelected: (index) => context.go(paths[index]),
                  destinations: [
                    for (var i = 0; i < paths.length; i++)
                      NavigationRailDestination(
                        icon: Icon(icons[i]),
                        label: Text(titles[i]),
                      ),
                  ],
                ),
                const VerticalDivider(width: 1),
                Expanded(child: child),
              ],
            )
          : child,
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: index,
              onDestinationSelected: (index) => context.go(paths[index]),
              destinations: [
                for (var i = 0; i < paths.length; i++)
                  NavigationDestination(
                    key: ValueKey('nav-${paths[i]}'),
                    icon: Icon(icons[i]),
                    label: titles[i],
                  ),
              ],
            ),
    );
  }
}
