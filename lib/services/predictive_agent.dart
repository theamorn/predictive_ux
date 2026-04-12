import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:tflite_flutter/tflite_flutter.dart';

import '../models/prediction_result.dart';

const Map<String, double> knownWifiNetworks = {
  'Home_Wifi_5G': 1.0,
  'Home_Wifi_2.4G': 1.0,
  'Work_Wifi': 0.5,
};

List<double> encodeTimeFeatures(DateTime dt) {
  final timeFloat = dt.hour + (dt.minute / 60.0);
  final dayFloat = dt.day.toDouble();
  // Python weekday(): 0=Monday … 6=Sunday
  // Dart weekday: 1=Monday … 7=Sunday
  final dowFloat = (dt.weekday - 1) % 7;
  return [
    math.sin(2 * math.pi * timeFloat / 24.0),
    math.cos(2 * math.pi * timeFloat / 24.0),
    math.sin(2 * math.pi * dayFloat / 31.0),
    math.cos(2 * math.pi * dayFloat / 31.0),
    math.sin(2 * math.pi * dowFloat / 7.0),
    math.cos(2 * math.pi * dowFloat / 7.0),
  ];
}

List<double> encodeContextFeatures({
  String? wifiSsid,
  required String activityType,
  double batteryLevel = 0.5,
  bool isCharging = false,
}) {
  final wifiVal =
      wifiSsid != null ? (knownWifiNetworks[wifiSsid] ?? 0.0) : 0.0;
  final actVec = switch (activityType) {
    'AUTOMOTIVE' => [1.0, 0.0, 0.0],
    'WALKING' => [0.0, 1.0, 0.0],
    'STATIONARY' => [0.0, 0.0, 1.0],
    _ => [0.0, 0.0, 0.0],
  };
  return [wifiVal, ...actVec, batteryLevel, isCharging ? 1.0 : 0.0];
}

class PredictiveAgent {
  late final Interpreter _interpreter;

  /// Filled in [load] — maps TFLite output tensor index → semantic head.
  late int _outShopIdx;
  late int _outBuyIdx;
  late int _outAmountIdx;

  static const double _maxAmount = 2000.0;

  static const Map<int, String> shopNames = {
    0: 'None',
    1: 'Starbucks Coffee',
    2: 'Pa-Lek Street Food',
    3: 'Office Food Court',
    4: 'Fuji Japanese Restaurant',
    5: 'MK Gold Restaurant',
    6: 'Shopee TH',
    7: 'Lazada TH',
  };

  /// Mid-range typical ฿ from the synthetic data (Part 2). Used only when the
  /// amount head outputs ~0 (ReLU dead zone — see notebook `loss_weights` on
  /// `output_amount`). Replace with model output after retraining the amount head.
  static const Map<int, double> _typicalBahtWhenAmountHeadIsZero = {
    1: 50.0,
    2: 55.0,
    3: 55.0,
    4: 250.0,
    5: 1750.0,
    6: 500.0,
    7: 500.0,
  };

  Future<void> load() async {
    _interpreter = await Interpreter.fromAsset(
      'lib/assets/model/predictive_agent_v1.tflite',
    );
    _resolveOutputIndices();
  }

  /// TFLite output tensor order is not guaranteed to match Keras. Match the
  /// notebook Step 5 logic: shop = only [..., 8] tensor; buy vs amount = the
  /// two [..., 1] tensors, disambiguated by `StatefulPartitionedCall:N` suffix
  /// (lowest N = buy, highest N = amount).
  void _resolveOutputIndices() {
    final tensors = _interpreter.getOutputTensors();
    if (tensors.length != 3) {
      throw StateError(
        'Expected 3 output tensors, got ${tensors.length}',
      );
    }

    int? shopIdx;
    final singles = <({int idx, int suffix})>[];

    for (var i = 0; i < tensors.length; i++) {
      final shape = tensors[i].shape;
      final last = shape.isEmpty ? 0 : shape.last;
      if (last == 8) {
        shopIdx = i;
      } else if (last == 1) {
        final name = tensors[i].name;
        final suffix = int.tryParse(name.split(':').last) ?? i;
        singles.add((idx: i, suffix: suffix));
      }
    }

    if (shopIdx == null || singles.length != 2) {
      // Fallback: assume same order as notebook smoke test
      _outShopIdx = 0;
      _outBuyIdx = 1;
      _outAmountIdx = 2;
      if (kDebugMode) {
        debugPrint(
          '[PredictiveAgent] TFLite output layout fallback 0=shop,1=buy,2=amount '
          '(shopIdx=$shopIdx singles=${singles.length})',
        );
      }
      return;
    }

    singles.sort((a, b) => a.suffix.compareTo(b.suffix));
    _outShopIdx = shopIdx;
    _outBuyIdx = singles[0].idx;
    _outAmountIdx = singles[1].idx;

    if (kDebugMode) {
      final t = _interpreter.getOutputTensors();
      debugPrint(
        '[PredictiveAgent] TFLite outputs: '
        'shop[$_outShopIdx]=${t[_outShopIdx].name} ${t[_outShopIdx].shape}, '
        'buy[$_outBuyIdx]=${t[_outBuyIdx].name} ${t[_outBuyIdx].shape}, '
        'amount[$_outAmountIdx]=${t[_outAmountIdx].name} ${t[_outAmountIdx].shape}',
      );
    }
  }

  PredictionResult predict({
    required DateTime now,
    String? wifiSsid,
    required String activityType,
    required double batteryLevel,
    required bool isCharging,
  }) {
    final timeFeats = encodeTimeFeatures(now);
    final contextFeats = encodeContextFeatures(
      wifiSsid: wifiSsid,
      activityType: activityType,
      batteryLevel: batteryLevel,
      isCharging: isCharging,
    );

    final row = [...timeFeats, ...contextFeats];
    final input = [row];

    if (kDebugMode) {
      // Paste this 12-vector into Colab as test_input = np.array([[...]], dtype=np.float32)
      // then run the notebook’s TFLite cells — Keras model.predict() is NOT the .tflite.
      debugPrint(
        '[PredictiveAgent] input_12 (compare to Colab TFLite, not Keras predict): '
        '${row.map((e) => e.toStringAsFixed(6)).join(', ')}',
      );
    }

    final outShop = [List.filled(8, 0.0)];
    final outBuy = [List.filled(1, 0.0)];
    final outAmount = [List.filled(1, 0.0)];

    final sw = Stopwatch()..start();
    _interpreter.runForMultipleInputs([input], {
      _outShopIdx: outShop,
      _outBuyIdx: outBuy,
      _outAmountIdx: outAmount,
    });
    sw.stop();

    final buyProbability = outBuy[0][0];
    final shopClass = outShop[0].indexOf(
      outShop[0].reduce(math.max),
    );
    final amountNorm = outAmount[0][0];
    var amountBaht = amountNorm * _maxAmount;

    if (buyProbability > 0.5 &&
        shopClass > 0 &&
        amountBaht < 1.0 &&
        _typicalBahtWhenAmountHeadIsZero.containsKey(shopClass)) {
      final fallback = _typicalBahtWhenAmountHeadIsZero[shopClass]!;
      if (kDebugMode) {
        debugPrint(
          '[PredictiveAgent] amount head ~0 (${amountBaht.toStringAsFixed(4)} ฿) — '
          'using demo fallback $fallback ฿ for shop class $shopClass '
          '(retrain amount head or raise its loss weight in the notebook to fix).',
        );
      }
      amountBaht = fallback;
    } else if (kDebugMode) {
      debugPrint(
        '[PredictiveAgent] raw: buy=${buyProbability.toStringAsFixed(6)} '
        'amount_norm=${amountNorm.toStringAsFixed(8)} '
        'amount_baht=${amountBaht.toStringAsFixed(4)} shop_class=$shopClass',
      );
    }

    return PredictionResult(
      shouldSuggest: buyProbability > 0.5,
      buyProbability: buyProbability,
      shopName: shopNames[shopClass] ?? 'Unknown',
      amountBaht: amountBaht,
      inferenceMs: sw.elapsedMicroseconds / 1000.0,
    );
  }
}
