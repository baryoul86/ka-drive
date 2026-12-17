import 'package:flutter/foundation.dart';

/// Tarifs d'une ville (référence : petit taxi).
class CityTariff {
  final String name;
  double base; // prise en charge (MAD)
  double perKm; // prix par km (MAD)
  CityTariff(this.name, this.base, this.perKm);
}

/// Règles de prix KA DRIVE.
/// Prix minimum client = (prise en charge + km × prix/km) × nuit − réduction, jamais sous le minimum absolu.
/// Le client peut proposer plus, jamais moins.
class Tarifs extends ChangeNotifier {
  Tarifs._();
  static final Tarifs instance = Tarifs._();

  final Map<String, CityTariff> cities = {
    'casablanca': CityTariff('Casablanca', 7.5, 7.0),
    'rabat': CityTariff('Rabat', 5.0, 5.0),
    // Reste du Maroc : tarif général, à ajuster dans Admin · Tarifs.
    'maroc': CityTariff('Maroc', 6.0, 6.0),
  };

  double discount = 5; // MAD retirés par course
  double absoluteMin = 10; // MAD
  double nightSurcharge = 0.5; // +50 % de 20h à 6h
  double commission = 0; // 10 % dû par le chauffeur
  double confortFactor = 1.3; // catégorie Confort
  double motoFactor = 0.6; // catégorie Moto
  double subscriptionPrice = 100; // abonnement chauffeur (MAD)
  int subscriptionDays = 30;

  double factor(String category) => category == 'confort' ? confortFactor : category == 'moto' ? motoFactor : 1;

  static bool isNight(DateTime t) => t.hour >= 20 || t.hour < 6;

  /// Prix du taxi classique, arrondi au dirham.
  int taxiPrice(String city, double km, {DateTime? at, String category = 'course'}) {
    final c = cities[city] ?? cities['maroc']!;
    var p = (c.base + km * c.perKm) * factor(category);
    if (isNight(at ?? DateTime.now())) p *= (1 + nightSurcharge);
    return p.round();
  }

  /// Prix minimum obligatoire KA DRIVE.
  int minPrice(String city, double km, {DateTime? at, String category = 'course'}) {
    final p = taxiPrice(city, km, at: at, category: category) - discount;
    return p < absoluteMin ? absoluteMin.round() : p.round();
  }

  /// Commission due par le chauffeur sur une course.
  double commissionFor(int price) => (price * commission * 100).round() / 100;

  void update(void Function(Tarifs t) change) {
    change(this);
    notifyListeners();
  }
}

String mad(num v) {
  final s = v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);
  return '${s.replaceAll('.', ',')} MAD';
}
