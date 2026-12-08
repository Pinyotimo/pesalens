/// One cached NSE quote, as served by the proxy and stored locally.
class NseQuote {
  final String symbol;
  final String name;
  final double price;
  final double change;
  final double changePercent;
  final int? volume;
  final double dividendYield;
  final DateTime updatedAt;

  const NseQuote({
    required this.symbol,
    required this.name,
    required this.price,
    required this.change,
    required this.changePercent,
    this.volume,
    required this.dividendYield,
    required this.updatedAt,
  });

  bool get isUp => change >= 0;

  factory NseQuote.fromJson(Map<String, dynamic> json) {
    return NseQuote(
      symbol: (json['symbol'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      price: (json['price'] as num?)?.toDouble() ?? 0,
      change: (json['change'] as num?)?.toDouble() ?? 0,
      changePercent: (json['changePercent'] as num?)?.toDouble() ?? 0,
      volume: (json['volume'] as num?)?.toInt(),
      dividendYield: (json['dividendYield'] as num?)?.toDouble() ?? 0,
      updatedAt: DateTime.tryParse(json['updatedAt']?.toString() ?? '') ??
          DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
        'symbol': symbol,
        'name': name,
        'price': price,
        'change': change,
        'changePercent': changePercent,
        'volume': volume,
        'dividendYield': dividendYield,
        'updatedAt': updatedAt.toIso8601String(),
      };
}
