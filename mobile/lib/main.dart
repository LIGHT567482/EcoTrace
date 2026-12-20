import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/api.dart';
import 'core/session.dart';
import 'core/widgets.dart';
import 'screens/home_shell.dart';
import 'screens/login_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final api = Api();
  final session = Session(api);
  runApp(EcoTraceApp(session: session));
}

class EcoTraceApp extends StatefulWidget {
  final Session session;
  const EcoTraceApp({super.key, required this.session});

  @override
  State<EcoTraceApp> createState() => _EcoTraceAppState();
}

class _EcoTraceAppState extends State<EcoTraceApp> {
  late Future<void> _init;
  final DarkMode darkMode = DarkMode();

  @override
  void initState() {
    super.initState();
    darkMode.addListener(_onThemeChanged);
    _init = widget.session.init();
  }

  void _onThemeChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    darkMode.removeListener(_onThemeChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<DarkMode>.value(
      value: darkMode,
      child: ChangeNotifierProvider<Session>.value(
        value: widget.session,
        child: MaterialApp(
          title: 'EcoTrace',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(dark: darkMode.value),
          home: FutureBuilder<void>(
            future: _init,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Scaffold(
                  body: Center(child: CircularProgressIndicator()),
                );
              }
              final session = context.watch<Session>();
              if (session.user == null) return const LoginScreen();
              return const HomeShell();
            },
          ),
        ),
      ),
    );
  }
}
