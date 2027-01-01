import 'package:flutter/material.dart';

import 'ui/app_state.dart';
import 'ui/screens/home_shell.dart';
import 'ui/screens/login_screen.dart';
import 'ui/theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const YcustJwxtApp());
}

class YcustJwxtApp extends StatefulWidget {
  const YcustJwxtApp({super.key});

  @override
  State<YcustJwxtApp> createState() => _YcustJwxtAppState();
}

class _YcustJwxtAppState extends State<YcustJwxtApp> {
  final AppState _state = AppState();

  @override
  void initState() {
    super.initState();
    _state.addListener(_onStateChanged);
    _state.init();
  }

  void _onStateChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _state.removeListener(_onStateChanged);
    _state.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final seed = _state.appearance.seedColorValue;
    return MaterialApp(
      title: '银科教务',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(seed),
      darkTheme: AppTheme.dark(seed),
      themeMode: _state.themeMode,
      home: !_state.initialized
          ? const Scaffold(body: Center(child: CircularProgressIndicator()))
          : _state.loggedIn
              ? HomeShell(state: _state)
              : LoginScreen(state: _state),
    );
  }
}
