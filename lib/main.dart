import 'package:flutter/material.dart';

import 'screens/account_screen.dart';
import 'screens/apps_screen.dart';
import 'screens/home_screen.dart';
import 'screens/permissions_screen.dart';
import 'screens/settings_screen.dart';
import 'services/presence_store.dart';
import 'theme.dart';
import 'widgets/glass.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MyPresenceApp());
}

class MyPresenceApp extends StatelessWidget {
  const MyPresenceApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'MyPresence',
      theme: DiscordTheme.dark,
      darkTheme: DiscordTheme.dark,
      themeMode: ThemeMode.dark,
      home: const _Root(),
      debugShowCheckedModeBanner: false,
    );
  }
}

class _Root extends StatefulWidget {
  const _Root();

  @override
  State<_Root> createState() => _RootState();
}

class _RootState extends State<_Root> {
  final PresenceStore _store = PresenceStore();
  int _index = 0;
  bool _navShrunk = false;

  @override
  void initState() {
    super.initState();
    _store.load().then((_) {
      // Pulihkan token OAuth2 tersimpan (jika ada) di latar belakang.
      _store.restoreSavedToken();
      if (mounted) setState(() {});
    });
  }

  void _onScrollNotification(ScrollNotification notification) {
    if (notification is ScrollUpdateNotification &&
        notification.metrics.axis == Axis.vertical) {
      if (notification.scrollDirection == ScrollDirection.forward &&
          notification.metrics.pixels > 140 &&
          !_navShrunk) {
        setState(() => _navShrunk = true);
      } else if (notification.scrollDirection == ScrollDirection.reverse &&
          notification.metrics.pixels < 60 &&
          _navShrunk) {
        setState(() => _navShrunk = false);
      }
    }
  }

  Future<void> _onDestinationSelected(int i) async {
    setState(() {
      _index = i;
      _navShrunk = false;
    });
    // Segarkan status saat pindah ke halaman yang bergantung padanya.
    if (i == 3 || i == 4) {
      await _store.refreshStatus();
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomeScreen(store: _store),
      AppsScreen(key: const ValueKey('apps'), store: _store),
      SettingsScreen(store: _store),
      PermissionsScreen(store: _store),
      AccountScreen(store: _store),
    ];
    return ListenableBuilder(
      listenable: _store,
      builder: (context, _) {
        return Scaffold(
          backgroundColor: DiscordTheme.glassBase,
          body: Stack(
            children: [
              AnimatedGradientBackground(reduced: _store.reduceEffects),
              SafeArea(
                child: Padding(
                  // Ruang untuk nav bar kapsul melayang di bawah.
                  padding: const EdgeInsets.only(bottom: 88),
                  child: NotificationListener<ScrollNotification>(
                    onNotification: _onScrollNotification,
                    child: AnimatedSwitcher(
                      duration: _store.reduceEffects
                          ? Duration.zero
                          : const Duration(milliseconds: 280),
                      transitionBuilder: (child, animation) {
                        return FadeTransition(
                          opacity: animation,
                          child: SlideTransition(
                            position: Tween<Offset>(
                              begin: const Offset(0, 0.06),
                              end: Offset.zero,
                            ).animate(CurvedAnimation(
                              parent: animation,
                              curve: Curves.easeOutCubic,
                            )),
                            child: child,
                          ),
                        );
                      },
                      child: KeyedSubtree(
                        key: ValueKey(_index),
                        child: pages[_index],
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 16,
                right: 16,
                bottom: 14,
                child: GlassNavBar(
                  destinations: const [
                    GlassNavDestination(
                        icon: Icons.home_outlined, label: 'Beranda'),
                    GlassNavDestination(
                        icon: Icons.apps_outlined, label: 'Aplikasi'),
                    GlassNavDestination(
                        icon: Icons.settings_outlined, label: 'Pengaturan'),
                    GlassNavDestination(
                        icon: Icons.vpn_key_outlined, label: 'Izin'),
                    GlassNavDestination(
                        icon: Icons.account_circle_outlined, label: 'Akun'),
                  ],
                  selectedIndex: _index,
                  onDestinationSelected: _onDestinationSelected,
                  shrunk: _navShrunk,
                  reduced: _store.reduceEffects,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
