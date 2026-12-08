import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';

import 'firebase_options.dart';
import 'screens/shows_list_screen.dart';
import 'services/auth_service.dart';
import 'services/mock_show_service.dart';

/// Mock data is opt-in for local UI previews. Normal app launches use Firestore.
const bool _useMockData = bool.fromEnvironment(
  'USE_MOCK_DATA',
  defaultValue: false,
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Stadium Arena',
      theme: ThemeData(useMaterial3: true),
      home: ShowsListScreen(
        authService: AuthService(),
        showService: _useMockData ? MockShowService() : null,
        enableBooking: !_useMockData,
      ),
    );
  }
}
