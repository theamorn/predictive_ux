import 'package:flutter/material.dart';
import 'package:battery_plus/battery_plus.dart';
import 'package:network_info_plus/network_info_plus.dart';
import 'package:activity_recognition_flutter/activity_recognition_flutter.dart';
import 'package:permission_handler/permission_handler.dart';

import '../models/prediction_result.dart';
import '../services/predictive_agent.dart';
import 'prediction_result_card.dart';

enum _InputMode { mock, sensors }

/// Values from the last successful Sensors run (what was passed to the model).
class _LiveSnapshot {
  const _LiveSnapshot({
    required this.when,
    this.wifiSsid,
    required this.batteryFraction,
    required this.isCharging,
    required this.activityForModel,
    this.activityRaw,
  });

  final DateTime when;
  final String? wifiSsid;
  final double batteryFraction;
  final bool isCharging;
  final String activityForModel;
  final String? activityRaw;
}

class PredictionPanel extends StatefulWidget {
  final PredictiveAgent agent;

  const PredictionPanel({required this.agent, super.key});

  @override
  State<PredictionPanel> createState() => _PredictionPanelState();
}

class _PredictionPanelState extends State<PredictionPanel> {
  _InputMode _mode = _InputMode.mock;

  // Mock controls
  String _activity = 'WALKING';
  String? _wifiSsid;
  double _battery = 0.85;
  bool _isCharging = false;
  DateTime _dateTime = DateTime.now();

  // Sensor helpers
  final _batteryPlugin = Battery();
  final _networkInfo = NetworkInfo();

  PredictionResult? _result;
  bool _running = false;
  _LiveSnapshot? _liveSnapshot;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SegmentedButton<_InputMode>(
          segments: const [
            ButtonSegment(
              value: _InputMode.mock,
              label: Text('Mock'),
              icon: Icon(Icons.tune),
            ),
            ButtonSegment(
              value: _InputMode.sensors,
              label: Text('Sensors'),
              icon: Icon(Icons.sensors),
            ),
          ],
          selected: {_mode},
          onSelectionChanged: (s) {
            setState(() {
              _mode = s.first;
              if (_mode == _InputMode.mock) {
                _liveSnapshot = null;
              }
            });
          },
        ),
        const SizedBox(height: 16),
        if (_mode == _InputMode.mock) ..._buildMockControls(),
        const SizedBox(height: 16),
        FilledButton.icon(
          icon: _running
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.psychology),
          label: const Text('Run Prediction'),
          onPressed: _running ? null : _run,
        ),
        const SizedBox(height: 16),
        if (_mode == _InputMode.sensors && _liveSnapshot != null)
          _buildLiveInputsCard(_liveSnapshot!),
        if (_mode == _InputMode.sensors && _liveSnapshot != null)
          const SizedBox(height: 16),
        if (_result != null) PredictionResultCard(result: _result!),
      ],
    );
  }

  List<Widget> _buildMockControls() {
    return [
      DropdownButtonFormField<String>(
        initialValue: _activity,
        decoration: const InputDecoration(labelText: 'Activity'),
        items: ['WALKING', 'STATIONARY', 'AUTOMOTIVE']
            .map((a) => DropdownMenuItem(value: a, child: Text(a)))
            .toList(),
        onChanged: (v) => setState(() => _activity = v!),
      ),
      const SizedBox(height: 12),
      DropdownButtonFormField<String?>(
        initialValue: _wifiSsid,
        decoration: const InputDecoration(labelText: 'WiFi Network'),
        items: const [
          DropdownMenuItem(
            value: null,
            child: Text('None (Cellular) - trust 0.0'),
          ),
          DropdownMenuItem(
            value: 'Home_Wifi_5G',
            child: Text('Home_Wifi_5G - trust 1.0'),
          ),
          DropdownMenuItem(
            value: 'Home_Wifi_2.4G',
            child: Text('Home_Wifi_2.4G - trust 1.0'),
          ),
          DropdownMenuItem(
            value: 'Work_Wifi',
            child: Text('Work_Wifi - trust 0.5'),
          ),
        ],
        onChanged: (v) => setState(() => _wifiSsid = v),
      ),
      const SizedBox(height: 12),
      Row(children: [
        const SizedBox(width: 8),
        Text('Battery: ${(_battery * 100).round()}%'),
        Expanded(
          child: Slider(
            value: _battery,
            min: 0.0,
            max: 1.0,
            divisions: 20,
            onChanged: (v) => setState(() => _battery = v),
          ),
        ),
      ]),
      SwitchListTile(
        title: const Text('Is Charging'),
        value: _isCharging,
        onChanged: (v) => setState(() => _isCharging = v),
      ),
      ListTile(
        title: Text(
          'Date: ${_dateTime.year}-'
          '${_dateTime.month.toString().padLeft(2, '0')}-'
          '${_dateTime.day.toString().padLeft(2, '0')}',
        ),
        trailing: const Icon(Icons.calendar_today),
        onTap: () async {
          final picked = await showDatePicker(
            context: context,
            initialDate: _dateTime,
            firstDate: DateTime(2024),
            lastDate: DateTime(2030),
          );
          if (picked != null) {
            setState(() {
              _dateTime = DateTime(
                picked.year,
                picked.month,
                picked.day,
                _dateTime.hour,
                _dateTime.minute,
              );
            });
          }
        },
      ),
      ListTile(
        title: Text(
          'Time: ${_dateTime.hour.toString().padLeft(2, '0')}'
          ':${_dateTime.minute.toString().padLeft(2, '0')}',
        ),
        trailing: const Icon(Icons.access_time),
        onTap: () async {
          final picked = await showTimePicker(
            context: context,
            initialTime: TimeOfDay.fromDateTime(_dateTime),
          );
          if (picked != null) {
            setState(() {
              _dateTime = DateTime(
                _dateTime.year,
                _dateTime.month,
                _dateTime.day,
                picked.hour,
                picked.minute,
              );
            });
          }
        },
      ),
    ];
  }

  Future<void> _run() async {
    if (_mode == _InputMode.mock) {
      _runMock();
    } else {
      await _runLive();
    }
  }

  void _runMock() {
    final result = widget.agent.predict(
      now: _dateTime,
      wifiSsid: _wifiSsid,
      activityType: _activity,
      batteryLevel: _battery,
      isCharging: _isCharging,
    );
    setState(() {
      _result = result;
      _liveSnapshot = null;
    });
  }

  Future<void> _runLive() async {
    setState(() => _running = true);
    try {
      final activityStatus =
          await Permission.activityRecognition.request();
      final locationStatus =
          await Permission.locationWhenInUse.request();

      if (!activityStatus.isGranted || !locationStatus.isGranted) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Activity and location permissions are required for Sensors mode.',
              ),
            ),
          );
        }
        return;
      }

      final batteryPercent = await _batteryPlugin.batteryLevel;
      final batteryState = await _batteryPlugin.batteryState;
      final isCharging = batteryState == BatteryState.charging ||
          batteryState == BatteryState.full;

      // Android wraps SSID in double quotes
      final rawSsid = await _networkInfo.getWifiName();
      final wifiSsid = rawSsid?.replaceAll('"', '');

      ActivityEvent? latestActivity;
      await ActivityRecognition()
          .activityStream(runForegroundService: false)
          .first
          .then((event) {
        latestActivity = event;
      }).timeout(
        const Duration(seconds: 3),
        onTimeout: () {},
      );

      final now = DateTime.now();
      final activityForModel = _mapActivity(latestActivity);
      final batteryLevel = batteryPercent / 100.0;

      final result = widget.agent.predict(
        now: now,
        wifiSsid: wifiSsid,
        activityType: activityForModel,
        batteryLevel: batteryLevel,
        isCharging: isCharging,
      );
      setState(() {
        _result = result;
        _liveSnapshot = _LiveSnapshot(
          when: now,
          wifiSsid: wifiSsid,
          batteryFraction: batteryLevel,
          isCharging: isCharging,
          activityForModel: activityForModel,
          activityRaw: latestActivity?.type.name,
        );
      });
    } finally {
      setState(() => _running = false);
    }
  }

  String _mapActivity(ActivityEvent? event) {
    return switch (event?.type) {
      ActivityType.walking => 'WALKING',
      ActivityType.running => 'WALKING',
      ActivityType.inVehicle => 'AUTOMOTIVE',
      ActivityType.onBicycle => 'AUTOMOTIVE',
      _ => 'STATIONARY',
    };
  }

  Widget _buildLiveInputsCard(_LiveSnapshot s) {
    final ssid = s.wifiSsid;
    final trust = (ssid == null || ssid.isEmpty)
        ? 0.0
        : (knownWifiNetworks[ssid] ?? 0.0);
    final weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final dow = weekdays[(s.when.weekday - 1) % 7];
    final theme = Theme.of(context);

    return Card(
      elevation: 0,
      color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.info_outline, size: 20, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Text(
                  'Inputs sent to model',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _liveKv(
              theme,
              'Date',
              '${s.when.year}-${s.when.month.toString().padLeft(2, '0')}-${s.when.day.toString().padLeft(2, '0')} ($dow)',
            ),
            _liveKv(
              theme,
              'Time',
              '${s.when.hour.toString().padLeft(2, '0')}:'
              '${s.when.minute.toString().padLeft(2, '0')}:'
              '${s.when.second.toString().padLeft(2, '0')}',
            ),
            _liveKv(
              theme,
              'WiFi SSID',
              (ssid == null || ssid.isEmpty) ? '<none / not connected>' : ssid,
            ),
            _liveKv(theme, 'WiFi trust score', trust.toStringAsFixed(1)),
            _liveKv(
              theme,
              'Battery',
              '${(s.batteryFraction * 100).round()}%',
            ),
            _liveKv(theme, 'Charging', s.isCharging ? 'yes' : 'no'),
            _liveKv(theme, 'Activity (for model)', s.activityForModel),
            if (s.activityRaw != null)
              _liveKv(theme, 'Activity (raw)', s.activityRaw!),
          ],
        ),
      ),
    );
  }

  Widget _liveKv(ThemeData theme, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 148,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: theme.textTheme.bodyMedium,
            ),
          ),
        ],
      ),
    );
  }
}
