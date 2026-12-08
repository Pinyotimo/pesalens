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
}
