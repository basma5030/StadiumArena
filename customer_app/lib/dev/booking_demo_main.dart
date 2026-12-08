// TEMPORARY test entry point for Member 5's booking feature.
//
// It does NOT replace lib/main.dart (Member 3 owns the real customer flow:
// register / login / browse). It only lets the team try booking on the
// local emulators before Member 3's screens are ready:
//
//   flutter run -t lib/dev/booking_demo_main.dart
//
// Requires the Firestore Emulator (8085) and Auth Emulator (9099) running.
// Each "user" is an anonymous Auth Emulator account; "Switch user" signs in
// as a new one so you can test two customers on one phone.

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stadium_shared/stadium_shared.dart';

import '../booking/booking_screen.dart';
import '../firebase_options.dart';

const String _emulatorHost = String.fromEnvironment(
  'EMULATOR_HOST',
  defaultValue: '10.0.2.2',
);

/// Shown on screen when the demo cannot reach the emulators.
String? _startupProblem;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  // Demo only: never show data cached from an older emulator session.
  // The emulator forgets everything when restarted, so a local cache would
  // show shows that no longer exist.
  // (run-booking-demo.bat also reinstalls the app, which wipes old data.)
  // Settings and the emulator must be set before ANY other Firestore call.
  FirebaseFirestore.instance.settings = const Settings(
    persistenceEnabled: false,
  );
  FirebaseFirestore.instance.useFirestoreEmulator(_emulatorHost, 8085);
  await FirebaseAuth.instance.useAuthEmulator(_emulatorHost, 9099);

  // An account from an older Auth Emulator session no longer exists.
  await FirebaseAuth.instance.signOut();
  try {
    await FirebaseAuth.instance.signInAnonymously().timeout(
      const Duration(seconds: 10),
    );
  } catch (error) {
    _startupProblem =
        'Cannot reach the Auth Emulator at $_emulatorHost:9099.\n'
        'Make sure the "Auth Emulator" window is open.\n($error)';
  }

  if (_startupProblem == null) {
    try {
      await FirebaseFirestore.instance
          .collection('shows')
          .limit(1)
          .where('status', isEqualTo: 'active')
          .get(const GetOptions(source: Source.server))
          .timeout(const Duration(seconds: 10));
    } catch (error) {
      _startupProblem =
          'Cannot reach the Firestore Emulator at $_emulatorHost:8085.\n'
          'Make sure the "Firestore Emulator" window is open.\n($error)';
    }
  }

  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Booking demo',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
        useMaterial3: true,
      ),
      home: const _DemoShowsScreen(),
    ),
  );
}

class _UserBadge extends StatelessWidget {
  const _UserBadge();

  Future<void> _switchUser(BuildContext context) async {
    await FirebaseAuth.instance.signOut();
    await FirebaseAuth.instance.signInAnonymously();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Signed in as a new test user.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        final uid = snapshot.data?.uid ?? '-';
        final short = uid.length > 6 ? uid.substring(0, 6) : uid;
        return TextButton.icon(
          onPressed: () => _switchUser(context),
          icon: const Icon(Icons.switch_account),
          label: Text('User $short'),
        );
      },
    );
  }
}

class _DemoShowsScreen extends StatelessWidget {
  const _DemoShowsScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Booking demo'),
        actions: const [_UserBadge()],
      ),
      body: _startupProblem != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  _startupProblem!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.red),
                ),
              ),
            )
          : StreamBuilder<List<ShowModel>>(
        stream: ShowService().watchActiveShows(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final shows = snapshot.data!;
          if (shows.isEmpty) {
            return const Center(
              child: Text('No shows. Add one from the Vendor app first.'),
            );
          }
          return ListView(
            children: [
              for (final show in shows)
                ListTile(
                  leading: const Icon(Icons.stadium),
                  title: Text(show.title),
                  subtitle: Text('${show.slotCount} slot(s)'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => _DemoSlotsScreen(show: show),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _DemoSlotsScreen extends StatelessWidget {
  const _DemoSlotsScreen({required this.show});

  final ShowModel show;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(show.title),
        actions: const [_UserBadge()],
      ),
      body: StreamBuilder<List<SlotModel>>(
        stream: ShowService().watchSlots(show.id),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final slots = snapshot.data!;
          if (slots.isEmpty) {
            return const Center(
              child: Text('No slots. Add one from the Vendor app first.'),
            );
          }
          return ListView(
            children: [
              for (final slot in slots)
                ListTile(
                  enabled: !slot.isCancelled,
                  leading: const Icon(Icons.schedule),
                  title: Text(
                    '${TimeOfDay.fromDateTime(slot.startAt).format(context)}'
                    '  ·  ${slot.label}',
                  ),
                  subtitle: Text(
                    slot.isCancelled
                        ? 'Cancelled'
                        : '${slot.availableSeats} of ${slot.totalSeats} free',
                  ),
                  trailing: const Icon(Icons.event_seat),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => BookingScreen(
                        showId: show.id,
                        slotId: slot.id,
                        showTitle: show.title,
                        slotLabel: slot.label,
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
