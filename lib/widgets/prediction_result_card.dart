import 'package:flutter/material.dart';

import '../models/prediction_result.dart';

class PredictionResultCard extends StatelessWidget {
  final PredictionResult result;

  const PredictionResultCard({required this.result, super.key});

  /// Avoid `toStringAsFixed(0)` hiding small amounts (e.g. ~25 baht → "0").
  static String _formatBaht(double baht) {
    if (baht >= 100) return baht.round().toString();
    return baht.toStringAsFixed(1);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color =
        result.shouldSuggest ? Colors.green.shade700 : Colors.grey.shade600;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(
                result.shouldSuggest
                    ? Icons.payments_outlined
                    : Icons.do_not_disturb_outlined,
                color: color,
              ),
              const SizedBox(width: 8),
              Text(
                result.shouldSuggest ? 'Suggested Payment' : 'No Suggestion',
                style: theme.textTheme.titleMedium?.copyWith(color: color),
              ),
            ]),
            if (result.shouldSuggest) ...[
              const SizedBox(height: 12),
              Text('Shop: ${result.shopName}'),
              Text(
                'Amount: ฿${_formatBaht(result.amountBaht)}',
              ),
            ],
            const SizedBox(height: 16),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: result.buyProbability,
                minHeight: 8,
                backgroundColor: Colors.grey.shade200,
                valueColor: AlwaysStoppedAnimation<Color>(color),
              ),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Confidence: ${(result.buyProbability * 100).toStringAsFixed(1)}%',
                  style: theme.textTheme.bodySmall,
                ),
                Text(
                  'Inference: ${result.inferenceMs.toStringAsFixed(2)} ms',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: Colors.grey.shade500,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
