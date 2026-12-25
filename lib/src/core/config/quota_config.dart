/// Límites y umbrales públicos para el seguimiento de cuotas.
class QuotaConfig {
  static const bool enableQuotaMonitoring = true;
  static const int mapboxMonthlyRequestLimit = 100000;
  static const int mapboxMonthlyRoutingLimit = 100000;
  static const int tomtomDailyRequestLimit = 2500;
  static const double warningThreshold = 0.5;
  static const double dangerThreshold = 0.75;
  static const double criticalThreshold = 0.9;
}
