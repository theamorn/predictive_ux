import 'package:flutter/material.dart';

import '../services/predictive_agent.dart';
import '../widgets/prediction_panel.dart';

class PredictiveAgentScreen extends StatefulWidget {
  const PredictiveAgentScreen({super.key});

  @override
  State<PredictiveAgentScreen> createState() => _PredictiveAgentScreenState();
}

class _PredictiveAgentScreenState extends State<PredictiveAgentScreen> {
  final _agent = PredictiveAgent();
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _agent.load().then((_) => setState(() => _loaded = true));
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Predictive Agent')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: PredictionPanel(agent: _agent),
      ),
    );
  }
}
