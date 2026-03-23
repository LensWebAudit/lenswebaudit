import 'package:flutter/material.dart';

import 'core/presentation/page/app_shell.dart';
import 'core/presentation/theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const LensWebAuditApp());
}

class LensWebAuditApp extends StatefulWidget {
  const LensWebAuditApp({super.key});

  @override
  State<LensWebAuditApp> createState() => _LensWebAuditAppState();
}

class _LensWebAuditAppState extends State<LensWebAuditApp> {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'LensWebAudit',
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ThemeMode.light,
      home: const AppShell(),
    );
  }
}
