import 'package:viax/src/shared/widgets/global_overlay_message.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';
import 'package:shimmer/shimmer.dart';
import '../../../../../global/models/simple_location.dart';
import '../../../../../global/services/location_suggestion_service.dart';
import '../../../../../theme/app_colors.dart';
import '../map_location_picker_sheet.dart';

/// Bottom sheet para buscar origen o destino (cuando hay paradas)
class LocationSearchSheet extends StatefulWidget {
  final String title;
  final IconData icon;
  final Color accentColor;
  final SimpleLocation? currentValue;
  final LatLng? userLocation;
  final LocationSuggestionService suggestionService;
  final bool isOrigin;

  /// Ubicación del otro campo (origen si esto es destino, y viceversa) para validar duplicados
  final SimpleLocation? otherLocation;
  final bool temporaryBoatMode;
  final LatLng? fluvialReferencePoint;

  const LocationSearchSheet({
    super.key,
    required this.title,
    required this.icon,
    required this.accentColor,
    this.currentValue,
    this.userLocation,
    required this.suggestionService,
    this.isOrigin = false,
    this.otherLocation,
    this.temporaryBoatMode = false,
    this.fluvialReferencePoint,
  });

  @override
  State<LocationSearchSheet> createState() => _LocationSearchSheetState();
}

class _LocationSearchSheetState extends State<LocationSearchSheet> {
  static const double _maxFluvialDestinationDistanceMeters = 80000;

  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  List<SimpleLocation> _suggestions = [];
  bool _isLoading = false;
  Timer? _debounce;

  bool get _isFluvialDestination =>
      widget.temporaryBoatMode && !widget.isOrigin;

  LatLng? get _fluvialReference =>
      widget.fluvialReferencePoint ?? widget.userLocation;

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 300), () {
      if (mounted) _searchFocusNode.requestFocus();
    });
    _loadRecentSuggestions();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  void _onSearchChanged(String query) {
    _debounce?.cancel();

    if (query.trim().length < 2) {
      _loadRecentSuggestions();
      return;
    }

    _debounce = Timer(const Duration(milliseconds: 400), () {
      _searchSuggestions(query.trim());
    });
  }

  Future<void> _searchSuggestions(String query) async {
    setState(() => _isLoading = true);

    try {
      if (_isFluvialDestination) {
        debugPrint('[BoatSearch] query=$query');
        widget.suggestionService.setReferencePoint(_fluvialReference);
      }

      final results = await widget.suggestionService.searchSuggestions(
        query: query,
        limit: 8,
        localFirst: true,
      );
      final visibleResults = _isFluvialDestination
          ? await _resolveAndFilterFluvialCandidates(query, results)
          : results;

      if (mounted) {
        setState(() => _suggestions = visibleResults);
      }
    } catch (e) {
      debugPrint('Search error: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _loadRecentSuggestions() async {
    setState(() => _isLoading = true);
    try {
      final recents = await widget.suggestionService.getRecentSuggestions(
        limit: 6,
      );
      final visibleRecents = _isFluvialDestination
          ? recents
                .where(
                  (candidate) => _validateFluvialCandidate(
                    candidate,
                    query: 'recientes',
                    showMessage: false,
                  ),
                )
                .toList()
          : recents;
      if (mounted && _searchController.text.trim().length < 2) {
        setState(() => _suggestions = visibleRecents);
      }
    } catch (e) {
      debugPrint('Recent search sheet error: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _selectLocation(SimpleLocation location) async {
    HapticFeedback.selectionClick();

    // Si el lugar necesita obtener detalles (coordenadas), hacerlo ahora
    SimpleLocation finalLocation = location;
    if (location.needsDetails) {
      final detailedLocation = await widget.suggestionService.getPlaceDetails(
        location,
      );
      if (detailedLocation != null) {
        finalLocation = detailedLocation;
      } else {
        return; // No se pudieron obtener detalles
      }
    }

    if (!_validateFluvialCandidate(
      finalLocation,
      query: _searchController.text.trim().isEmpty
          ? 'selection'
          : _searchController.text.trim(),
      showMessage: true,
    )) {
      return;
    }

    widget.suggestionService.saveRecentSelection(finalLocation);

    // VALIDACIÓN: Verificar que no sea igual al otro campo
    if (widget.otherLocation != null && mounted) {
      final distance = const Distance().as(
        LengthUnit.Meter,
        LatLng(finalLocation.latitude, finalLocation.longitude),
        LatLng(widget.otherLocation!.latitude, widget.otherLocation!.longitude),
      );

      debugPrint(
        '📍 LocationSearchSheet: Distancia al otro punto: ${distance}m',
      );

      // Check dirección exacta o distancia menor a 50m
      if (finalLocation.address.trim() ==
              widget.otherLocation!.address.trim() ||
          distance < 50) {
        debugPrint('🚫 Ubicación duplicada detectada en LocationSearchSheet');
        _showDuplicateAlert();
        return; // No cerrar el sheet
      }
    }

    if (mounted) {
      Navigator.pop(context, finalLocation);
    }
  }

  void _showDuplicateAlert() {
    final otherName = widget.isOrigin ? 'destino' : 'origen';
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Ubicación duplicada'),
        content: Text(
          'Esta ubicación es muy cercana al $otherName. Por favor selecciona un punto diferente.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Entendido'),
          ),
        ],
      ),
    );
  }

  Future<void> _useCurrentLocation() async {
    if (widget.userLocation == null) return;

    final address = await widget.suggestionService.reverseGeocode(
      widget.userLocation!.latitude,
      widget.userLocation!.longitude,
    );

    _selectLocation(
      SimpleLocation(
        latitude: widget.userLocation!.latitude,
        longitude: widget.userLocation!.longitude,
        address: address ?? 'Mi ubicación',
      ),
    );
  }

  Future<void> _openMapPicker() async {
    final result = await showMapLocationPicker(
      context: context,
      initialLocation: widget.currentValue,
      userLocation: widget.userLocation,
      title: widget.title,
      accentColor: widget.accentColor,
    );

    if (result != null && mounted) {
      _selectLocation(result);
    }
  }

  bool _validateFluvialCandidate(
    SimpleLocation location, {
    required String query,
    required bool showMessage,
  }) {
    if (!_isFluvialDestination) return true;

    final distanceMeters = _distanceToFluvialReference(location);
    final accepted =
        distanceMeters != null &&
        distanceMeters <= _maxFluvialDestinationDistanceMeters;
    final reason = distanceMeters == null
        ? 'missing_coordinates_or_distance'
        : accepted
        ? 'within_fluvial_context'
        : 'too_far_from_fluvial_origin';

    _logBoatSearchCandidate(
      query: query,
      location: location,
      distanceMeters: distanceMeters,
      accepted: accepted,
      reason: reason,
    );

    if (!accepted && showMessage) {
      _showFluvialDestinationRejected();
    }
    return accepted;
  }

  double? _distanceToFluvialReference(SimpleLocation location) {
    final reference = _fluvialReference;
    if (reference == null ||
        (location.latitude == 0 && location.longitude == 0)) {
      return location.distanceKm == null ? null : location.distanceKm! * 1000;
    }
    return const Distance().as(
      LengthUnit.Meter,
      reference,
      LatLng(location.latitude, location.longitude),
    );
  }

  Future<List<SimpleLocation>> _resolveAndFilterFluvialCandidates(
    String query,
    List<SimpleLocation> candidates,
  ) async {
    final visible = <SimpleLocation>[];
    for (final candidate in candidates) {
      final resolved = await _resolveFluvialCandidate(candidate);
      if (resolved != null &&
          _validateFluvialCandidate(
            resolved,
            query: query,
            showMessage: false,
          )) {
        visible.add(resolved);
      }
    }
    return visible;
  }

  Future<SimpleLocation?> _resolveFluvialCandidate(
    SimpleLocation candidate,
  ) async {
    if (_hasUsableCoordinates(candidate)) return candidate;
    if (!candidate.needsDetails) return candidate;

    // El modo lancha necesita coordenadas reales para filtrar por corredor.
    return widget.suggestionService.getPlaceDetails(candidate);
  }

  bool _hasUsableCoordinates(SimpleLocation location) {
    return location.latitude != 0 || location.longitude != 0;
  }

  void _logBoatSearchCandidate({
    required String query,
    required SimpleLocation location,
    required double? distanceMeters,
    required bool accepted,
    required String reason,
  }) {
    debugPrint('[BoatSearch] query=$query');
    debugPrint(
      '[BoatSearch] candidate=${location.address} distance_to_origin_m=${distanceMeters?.toStringAsFixed(1) ?? 'unknown'}',
    );
    debugPrint('[BoatSearch] accepted=$accepted reason=$reason');
    if (!accepted) {
      debugPrint('[BoatSearch] rejected_reason=$reason');
    }
  }

  void _showFluvialDestinationRejected() {
    if (!mounted) return;
    GlobalOverlayMessage.showSnackBar(
      SnackBar(
        content: const Text(
          'Ese destino no parece estar cerca de una ruta fluvial disponible. Selecciona un punto sobre el rio o cerca del corredor fluvial.',
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final screenHeight = MediaQuery.of(context).size.height;

    return Container(
      height: screenHeight * 0.75,
      decoration: BoxDecoration(
        color: isDark ? Colors.grey[900] : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        children: [
          // Handle para drag
          Container(
            margin: const EdgeInsets.only(top: 12),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: isDark ? Colors.white24 : Colors.grey[300],
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: widget.accentColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(widget.icon, color: widget.accentColor, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    widget.title,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : Colors.grey[900],
                    ),
                  ),
                ),
                GestureDetector(
                  onTap: _openMapPicker,
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : Colors.grey[100],
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.map_outlined,
                      color: isDark ? Colors.white70 : Colors.grey[700],
                      size: 22,
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Campo de búsqueda
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Container(
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.06)
                    : Colors.grey[100],
                borderRadius: BorderRadius.circular(14),
              ),
              child: TextField(
                controller: _searchController,
                focusNode: _searchFocusNode,
                onChanged: _onSearchChanged,
                style: TextStyle(
                  fontSize: 16,
                  color: isDark ? Colors.white : Colors.grey[900],
                ),
                decoration: InputDecoration(
                  hintText: _isFluvialDestination
                      ? 'Buscar destino fluvial'
                      : 'Buscar dirección...',
                  hintStyle: TextStyle(
                    color: isDark ? Colors.white38 : Colors.grey[500],
                  ),
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    color: isDark ? Colors.white38 : Colors.grey[500],
                  ),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? GestureDetector(
                          onTap: () {
                            _searchController.clear();
                            setState(() => _suggestions = []);
                          },
                          child: Icon(
                            Icons.close_rounded,
                            color: isDark ? Colors.white38 : Colors.grey[500],
                          ),
                        )
                      : null,
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 16,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          // Contenido
          Expanded(child: _buildContent(isDark)),
          SizedBox(height: bottomInset),
        ],
      ),
    );
  }

  Widget _buildContent(bool isDark) {
    if (_isLoading) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
        child: Shimmer.fromColors(
          baseColor: isDark
              ? Colors.white.withValues(alpha: 0.05)
              : Colors.grey[300]!,
          highlightColor: isDark
              ? Colors.white.withValues(alpha: 0.1)
              : Colors.grey[100]!,
          child: ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: 4,
            separatorBuilder: (context, index) => const SizedBox(height: 24),
            itemBuilder: (context, index) {
              return Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: double.infinity,
                          height: 14,
                          color: Colors.white,
                        ),
                        const SizedBox(height: 6),
                        Container(width: 150, height: 12, color: Colors.white),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      );
    }

    if (_suggestions.isNotEmpty) {
      return ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        itemCount: _suggestions.length,
        separatorBuilder: (context, index) => Divider(
          height: 1,
          indent: 52,
          color: isDark
              ? Colors.white.withValues(alpha: 0.06)
              : Colors.grey.withValues(alpha: 0.1),
        ),
        itemBuilder: (context, index) {
          final location = _suggestions[index];
          return _buildSuggestionTile(location, isDark);
        },
      );
    }

    // Estado vacío
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Ubicación actual (solo origen)
          if (widget.isOrigin && widget.userLocation != null)
            _buildQuickOption(
              icon: Icons.my_location_rounded,
              title: 'Usar ubicación actual',
              subtitle: 'Tu posición GPS',
              color: AppColors.primary,
              isDark: isDark,
              onTap: _useCurrentLocation,
            ),
          if (widget.isOrigin && widget.userLocation != null)
            const SizedBox(height: 12),
          _buildQuickOption(
            icon: Icons.map_outlined,
            title: 'Seleccionar en el mapa',
            subtitle: _isFluvialDestination
                ? 'Elige un punto sobre el rio'
                : 'Toca para elegir ubicación',
            color: widget.accentColor,
            isDark: isDark,
            onTap: _openMapPicker,
          ),
          const SizedBox(height: 24),
          Text(
            'Escribe para buscar',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white54 : Colors.grey[600],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Ingresa una dirección para ver sugerencias',
            style: TextStyle(
              fontSize: 14,
              color: isDark ? Colors.white38 : Colors.grey[400],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSuggestionTile(SimpleLocation location, bool isDark) {
    // Usar las propiedades mejoradas de SimpleLocation
    final name = location.displayName;
    final subtitle = location.displaySubtitle;
    final distance = location.formattedDistance;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _selectLocation(location),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      AppColors.primary.withValues(alpha: 0.15),
                      AppColors.primary.withValues(alpha: 0.08),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: AppColors.primary.withValues(alpha: 0.2),
                    width: 0.5,
                  ),
                ),
                child: Icon(
                  _getIconForPlaceType(location.placeType),
                  color: AppColors.primary,
                  size: 18,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: isDark ? Colors.white : Colors.grey[900],
                        letterSpacing: -0.2,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (subtitle.isNotEmpty)
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark ? Colors.white38 : Colors.grey[500],
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              ),
              // Mostrar distancia si está disponible
              if (distance.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.08)
                        : Colors.grey.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    distance,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: isDark ? Colors.white54 : Colors.grey[600],
                    ),
                  ),
                )
              else
                Icon(
                  Icons.north_west_rounded,
                  size: 16,
                  color: isDark ? Colors.white24 : Colors.grey[400],
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Icono basado en el tipo de lugar
  IconData _getIconForPlaceType(String? placeType) {
    switch (placeType) {
      case 'recent':
        return Icons.history_rounded;
      case 'poi':
        return Icons.place_rounded;
      case 'address':
        return Icons.home_rounded;
      case 'place':
        return Icons.location_city_rounded;
      case 'neighborhood':
        return Icons.apartment_rounded;
      default:
        return Icons.location_on_rounded;
    }
  }

  Widget _buildQuickOption({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: color.withValues(alpha: 0.15)),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: isDark ? Colors.white : Colors.grey[900],
                      ),
                    ),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 13,
                        color: isDark ? Colors.white54 : Colors.grey[600],
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: color),
            ],
          ),
        ),
      ),
    );
  }
}

/// Mostrar el sheet de búsqueda de ubicación
Future<SimpleLocation?> showLocationSearchSheet({
  required BuildContext context,
  required String title,
  required IconData icon,
  required Color accentColor,
  SimpleLocation? currentValue,
  LatLng? userLocation,
  required LocationSuggestionService suggestionService,
  bool isOrigin = false,
  SimpleLocation? otherLocation,
  bool temporaryBoatMode = false,
  LatLng? fluvialReferencePoint,
}) {
  return showModalBottomSheet<SimpleLocation>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (context) => LocationSearchSheet(
      title: title,
      icon: icon,
      accentColor: accentColor,
      currentValue: currentValue,
      userLocation: userLocation,
      suggestionService: suggestionService,
      isOrigin: isOrigin,
      otherLocation: otherLocation,
      temporaryBoatMode: temporaryBoatMode,
      fluvialReferencePoint: fluvialReferencePoint,
    ),
  );
}
