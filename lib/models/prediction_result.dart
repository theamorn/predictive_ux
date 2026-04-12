class PredictionResult {
  final bool shouldSuggest;
  final double buyProbability;
  final String shopName;
  final double amountBaht;
  final double inferenceMs;

  const PredictionResult({
    required this.shouldSuggest,
    required this.buyProbability,
    required this.shopName,
    required this.amountBaht,
    required this.inferenceMs,
  });
}
