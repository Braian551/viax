import 'package:flutter/material.dart';
import '../services/conductor_earnings_service.dart';

enum EarningsPeriod { today, week, month, history }

class ConductorEarningsProvider with ChangeNotifier {
  EarningsModel? _earnings;
  bool _isLoading = false;
  String? _errorMessage;
  EarningsPeriod _selectedPeriod = EarningsPeriod.today;
  int _requestVersion = 0;

  EarningsModel? get earnings => _earnings;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  EarningsPeriod get selectedPeriod => _selectedPeriod;

  /// Descarta respuestas anteriores si el usuario cambia de período durante la consulta.
  Future<void> _load(Future<Map<String, dynamic>> Function() request) async {
    final version = ++_requestVersion;
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final response = await request();
      if (version != _requestVersion) return;
      if (response['success'] == true &&
          response['ganancias'] is EarningsModel) {
        _earnings = response['ganancias'] as EarningsModel;
      } else {
        _earnings = null;
        _errorMessage =
            response['message']?.toString() ?? 'Error al cargar ganancias';
      }
    } catch (_) {
      if (version != _requestVersion) return;
      _earnings = null;
      _errorMessage = 'No pudimos consultar las ganancias. Inténtalo de nuevo.';
    } finally {
      if (version == _requestVersion) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  Future<void> loadEarnings(int conductorId) {
    return _load(
      () => switch (_selectedPeriod) {
        EarningsPeriod.today => ConductorEarningsService.getTodayEarnings(
          conductorId: conductorId,
        ),
        EarningsPeriod.week => ConductorEarningsService.getWeekEarnings(
          conductorId: conductorId,
        ),
        EarningsPeriod.month => ConductorEarningsService.getMonthEarnings(
          conductorId: conductorId,
        ),
        EarningsPeriod.history =>
          ConductorEarningsService.getHistoricalEarnings(
            conductorId: conductorId,
          ),
      },
    );
  }

  /// Cargar ganancias con fechas personalizadas.
  Future<void> loadCustomEarnings(
    int conductorId,
    DateTime start,
    DateTime end,
  ) {
    return _load(
      () => ConductorEarningsService.getEarnings(
        conductorId: conductorId,
        fechaInicio: start,
        fechaFin: end,
      ),
    );
  }

  void setPeriod(EarningsPeriod period, int conductorId) {
    if (_selectedPeriod == period) return;
    _selectedPeriod = period;
    _earnings = null;
    loadEarnings(conductorId);
  }

  double get todayEarnings =>
      _selectedPeriod == EarningsPeriod.today ? _earnings?.total ?? 0 : 0;
  double get weekEarnings =>
      _selectedPeriod == EarningsPeriod.week ? _earnings?.total ?? 0 : 0;
  double get monthEarnings =>
      _selectedPeriod == EarningsPeriod.month ? _earnings?.total ?? 0 : 0;

  void clear() {
    _requestVersion++;
    _earnings = null;
    _isLoading = false;
    _errorMessage = null;
    _selectedPeriod = EarningsPeriod.today;
    notifyListeners();
  }
}
