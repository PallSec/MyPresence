import 'package:flutter/material.dart';

import 'screens/account_screen.dart';
import 'screens/apps_screen.dart';
import 'screens/home_screen.dart';
import 'screens/permissions_screen.dart';
import 'screens/settings_screen.dart';
import 'services/presence_store.dart';
import 'theme.dart';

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

  @override
  void initState() {
    super.initState();
    _store.load().then((_) {
      // Pulihkan token OAuth2 tersimpan (jika ada) di latar belakang.
      _store.restoreSavedToken();
      if (mounted) setState(() {});
    });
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
    return Scaffold(
      body: SafeArea(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 150),
          child: KeyedSubtree(
            key: ValueKey(_index),
            child: pages[_index],
          ),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) async {
          setState(() => _index = i);
          // Segarkan status saat pindah ke halaman yang bergantung padanya.
          if (i == 3 || i == 4) {
            await _store.refreshStatus();
            if (mounted) setState(() {});
          }
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Beranda',
          ),
          NavigationDestination(
            icon: Icon(Icons.apps_outlined),
            selectedIcon: Icon(Icons.apps),
            label: 'Aplikasi',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Pengaturan',
          ),
          NavigationDestination(
            icon: Icon(Icons.vpn_key_outlined),
            selectedIcon: Icon(Icons.vpn_key),
            label: 'Izin',
          ),
          NavigationDestination(
            icon: Icon(Icons.account_circle_outlined),
            selectedIcon: Icon(Icons.account_circle),
            label: 'Akun',
          ),
        ],
      ),
    );
  }
}
