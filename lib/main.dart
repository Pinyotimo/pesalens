import 'package:flutter/material.dart';
import 'data/database.dart';
import 'features/reports/reports_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(MpesaPlannerApp(db: AppDb()));
}

class MpesaPlannerApp extends StatelessWidget {
  final AppDb db;
  const MpesaPlannerApp({super.key, required this.db});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'M-Pesa Planner',
        theme: ThemeData(colorSchemeSeed: Colors.teal, useMaterial3: true),
        home: ReportsScreen(db: db),
      );
}
