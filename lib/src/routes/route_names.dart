class RouteNames {
  static const String splash = '/splash';
  static const String onboarding = '/onboarding';
  static const String authWrapper = '/auth-wrapper';
  static const String welcome = '/welcome';
  static const String emailAuth = '/email-auth';
  static const String emailVerification = '/email-verification';
  static const String login = '/login';
  static const String register = '/register';
  static const String empresaRegister = '/empresa-register';
  static const String welcomeSplash = '/welcome-splash';
  static const String phoneAuth = '/phone-auth';
  static const String phoneRequired = '/phone-required';

  // Rutas de recuperación de contraseña
  static const String forgotPassword = '/forgot-password';
  static const String passwordRecoveryVerification =
      '/password-recovery-verification';
  static const String resetPassword = '/reset-password';
  static const String pendingDeletionReactivation =
      '/pending-deletion-reactivation';
  static const String passwordChangeVerification =
      '/password-change-verification';
  static const String passwordChangeSetNew = '/password-change-set-new';

  static const String home = '/home';
  static const String locationPicker = '/location-picker';
  static const String driverRegistration = '/driver-registration';

  // Rutas de usuario
  static const String requestTrip = '/request_trip';
  static const String boatRequestTrip = '/temporary/boat/request_trip';
  static const String confirmTrip = '/confirm_trip';
  static const String trackingTrip = '/tracking_trip';
  static const String userProfile = '/user_profile';
  static const String editProfile = '/edit_profile';
  static const String tripHistory = '/trip_history';
  static const String notifications = '/notifications';
  static const String favoritePlaces = '/favorite_places';
  static const String promotions = '/promotions';
  static const String settings = '/settings';
  static const String appearanceSettings = '/settings/appearance';
  static const String help = '/help';
  static const String about = '/about';
  static const String terms = '/terms';
  static const String privacy = '/privacy';

  // Rutas de administrador
  static const String adminHome = '/admin/home';
  static const String supportHome = '/support/home';
  static const String adminUsers = '/admin/users';
  static const String adminStatistics = '/admin/statistics';
  static const String adminAuditLogs = '/admin/audit-logs';
  static const String adminConfig = '/admin/config';
  static const String adminConductorDocs = '/admin/conductor-docs';
  static const String adminSupport = '/admin/support';

  static const String adminEmpresas = '/admin/empresas';
  static const String adminPlatformEarnings = '/admin/platform-earnings';
  static const String adminCompanyPaymentReports =
      '/admin/company-payment-reports';

  // Rutas de empresa
  static const String companyHome = '/company/home';
  // Rutas de conductor
  static const String conductorHome = '/conductor/home';
  static const String conductorTrips = '/conductor/trips';
  static const String conductorEarnings = '/conductor/earnings';
  static const String conductorCommissions = '/conductor/commissions';
  static const String conductorProfile = '/conductor/profile';
  static const String conductorVehicle = '/conductor/vehicle';
  static const String conductorDocuments = '/conductor/documents';
  static const String conductorSettings = '/conductor/settings';
  static const String conductorHelp = '/conductor/help';
  static const String conductorActiveTrip = '/conductor/active-trip';

  // Rutas de viaje activo
  static const String userSearchingDriver = '/user/searching-driver';
  static const String userActiveTrip = '/user/active-trip';
  static const String userTripAccepted = '/user/trip-accepted';

  // Compartir ubicación
  static const String sharedLocationView = '/share/location';

  // Sistema Legal Anti-Bypass
  static const String legalAcceptance = '/legal/acceptance';
  static const String backgroundLocationDisclosure =
      '/legal/background-location-disclosure';
}
