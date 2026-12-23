import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'data/demo_repository.dart';
import 'data/firebase_repository.dart';
import 'data/repository.dart';
import 'firebase_options.dart';
import 'screens/alerts_screen.dart';
import 'screens/control_screen.dart';
import 'screens/history_screen.dart';
import 'screens/home_screen.dart';
import 'screens/settings_screen.dart';
import 'services/notification_service.dart';
import 'widgets/common.dart';

// Run with --dart-define=DEMO=true to use the simulated board even when Firebase is set up.
const forceDemo = bool.fromEnvironment('DEMO');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final messengerKey = GlobalKey<ScaffoldMessengerState>();
  final notifications = NotificationService(messengerKey);
  await notifications.init();

  String? startupError;
  DeviceRepository repo;
  final options = DefaultFirebaseOptions.currentPlatform;
  if (forceDemo || options.apiKey.startsWith('YOUR_')) {
    repo = DemoRepository();
  } else {
    try {
      await Firebase.initializeApp(options: options);
      if (FirebaseAuth.instance.currentUser == null) {
        await FirebaseAuth.instance.signInAnonymously();
      }
      repo = FirebaseRepository();
    } catch (e) {
      startupError = 'Could not connect to Firebase, showing demo data. ($e)';
      repo = DemoRepository();
    }
  }

  final state = AppState(repo, notifications)..error = startupError;
  runApp(SmartHomeApp(state: state, messengerKey: messengerKey));
}

class SmartHomeApp extends StatelessWidget {
  const SmartHomeApp({super.key, required this.state, required this.messengerKey});

  final AppState state;
  final GlobalKey<ScaffoldMessengerState> messengerKey;

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF0B6E5F);
    return AppScope(
      state: state,
      child: MaterialApp(
        title: 'Smart Home',
        debugShowCheckedModeBanner: false,
        scaffoldMessengerKey: messengerKey,
        theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: seed)),
        darkTheme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.dark),
        ),
        home: const MainShell(),
      ),
    );
  }
}

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _tab = 0;

  void _goTo(int tab) => setState(() => _tab = tab);

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final alertCount = activeAlertCount(state);
    final pages = [
      HomeScreen(onOpenTab: _goTo),
      const ControlScreen(),
      const AlertsScreen(),
      const HistoryScreen(),
      const SettingsScreen(),
    ];
    return Scaffold(
      body: IndexedStack(index: _tab, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: _goTo,
        destinations: [
          const NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
          const NavigationDestination(
            icon: Icon(Icons.lightbulb_outline),
            selectedIcon: Icon(Icons.lightbulb),
            label: 'Lighting',
          ),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: alertCount > 0,
              label: Text('$alertCount'),
              child: const Icon(Icons.notifications_outlined),
            ),
            selectedIcon: Badge(
              isLabelVisible: alertCount > 0,
              label: Text('$alertCount'),
              child: const Icon(Icons.notifications),
            ),
            label: 'Alerts',
          ),
          const NavigationDestination(icon: Icon(Icons.history), label: 'History'),
          const NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}
