import 'package:flutter/material.dart';

import 'screens/predictive_agent_screen.dart';

void main() {
  runApp(const PredictiveUxApp());
}

class PredictiveUxApp extends StatelessWidget {
  const PredictiveUxApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Predictive Agent',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
      ),
      home: const PredictiveAgentScreen(),
    );
  }
}
