/// A holding with its latest cached price, ready to value.
class HoldingValue {
  const HoldingValue({
    required this.id,
    required this.symbol,
    required this.shares,
    required this.avgBuyPrice,
    required this.price,
  });

  final int id;
  final String symbol;
  final double shares;
  final double avgBuyPrice;
  final double price;

  double get value => shares * price;
  double get cost => shares * avgBuyPrice;
  double get pl => value - cost;

  /// Gain or loss as a percentage of cost; 0 when there is no cost basis.
  double get gainPercent => cost == 0 ? 0 : pl / cost * 100;
}
