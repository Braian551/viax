import 'package:flutter/material.dart';
import '../../../../../theme/app_colors.dart';
import '../../../data/services/company_vehicle_service.dart';
import '../../../domain/models/company_vehicle_models.dart';
import 'company_details_sheet.dart';
import 'trip_price_formatter.dart';
import 'package:viax/src/features/company/presentation/widgets/company_logo.dart';

class CompanyPickerSheet extends StatefulWidget {
  const CompanyPickerSheet({
    super.key,
    required this.companies,
    required this.selectedCompanyId,
    required this.onCompanySelected,
    required this.isDark,
  });

  final List<CompanyVehicleOption> companies;
  final int? selectedCompanyId;
  final ValueChanged<int?> onCompanySelected;
  final bool isDark;

  @override
  State<CompanyPickerSheet> createState() => _CompanyPickerSheetState();
}

class _CompanyPickerSheetState extends State<CompanyPickerSheet> {
  late List<CompanyVehicleOption> _filteredCompanies;
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  final Map<int, int> _companyTotalDrivers = {};

  @override
  void initState() {
    super.initState();
    _filteredCompanies = _sortCompaniesByRating(widget.companies);
    _searchController.addListener(_onSearchChanged);
    _prefetchCompanyDriverTotals();
  }

  @override
  void dispose() {
    _searchController.removeListener(_onSearchChanged);
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    final query = _searchController.text.trim().toLowerCase();
    setState(() {
      final filtered = widget.companies.where((company) {
        return company.nombre.toLowerCase().contains(query);
      }).toList();
      _filteredCompanies = _sortCompaniesByRating(filtered);
    });
  }

  List<CompanyVehicleOption> _sortCompaniesByRating(
    List<CompanyVehicleOption> companies,
  ) {
    final sorted = List<CompanyVehicleOption>.from(companies);
    sorted.sort((a, b) {
      final ratingCompare = b.calificacion.compareTo(a.calificacion);
      if (ratingCompare != 0) return ratingCompare;
      final driversCompare = _displayDriversFor(
        b,
      ).compareTo(_displayDriversFor(a));
      if (driversCompare != 0) return driversCompare;
      return a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase());
    });
    return sorted;
  }

  Future<void> _prefetchCompanyDriverTotals() async {
    final uniqueCompanyIds = widget.companies.map((c) => c.id).toSet().toList();

    await Future.wait(
      uniqueCompanyIds.map((companyId) async {
        try {
          final details = await CompanyVehicleService.getCompanyDetails(
            companyId,
          );
          if (!mounted || details == null) return;

          setState(() {
            _companyTotalDrivers[companyId] = details.totalConductores;
            _filteredCompanies = _sortCompaniesByRating(_filteredCompanies);
          });
        } catch (_) {
          // Si falla la consulta, se conserva el número de conductores recibido inicialmente.
        }
      }),
    );
  }

  int _displayDriversFor(CompanyVehicleOption company) {
    final totalDrivers = _companyTotalDrivers[company.id];
    if (totalDrivers != null && totalDrivers > 0) {
      return totalDrivers;
    }
    return company.conductores;
  }

  bool _hasDrivers(CompanyVehicleOption company) {
    return _displayDriversFor(company) > 0 ||
        company.distanciaConductorKm != null;
  }

  void _selectCompany(int? id) {
    _searchFocusNode.unfocus();
    widget.onCompanySelected(id);
    Navigator.of(context).pop();
  }

  void _showCompanyDetails(CompanyVehicleOption company) {
    _searchFocusNode.unfocus();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) =>
          CompanyDetailsSheet(empresaId: company.id, isDark: widget.isDark),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final showRandom =
        _filteredCompanies.isNotEmpty && _searchController.text.trim().isEmpty;
    final prefixCount =
        1 + (showRandom ? 1 : 0) + (_filteredCompanies.isNotEmpty ? 1 : 0);

    // El tirador, la búsqueda y la lista comparten el desplazamiento del panel.
    return AnimatedPadding(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: DraggableScrollableSheet(
        initialChildSize: 0.75,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        builder: (context, scrollController) {
          return Material(
            color: _PickerColors.background(isDark),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            clipBehavior: Clip.antiAlias,
            child: ListView.separated(
              controller: scrollController,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              physics: const AlwaysScrollableScrollPhysics(
                parent: ClampingScrollPhysics(),
              ),
              padding: EdgeInsets.fromLTRB(
                20,
                0,
                20,
                24 + MediaQuery.paddingOf(context).bottom,
              ),
              itemCount:
                  prefixCount +
                  (_filteredCompanies.isEmpty ? 1 : _filteredCompanies.length),
              separatorBuilder: (context, index) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                if (index == 0) return _buildHeader(context);
                if (showRandom && index == 1) {
                  return _RandomCompanyItem(
                    isSelected: widget.selectedCompanyId == null,
                    isDark: isDark,
                    onTap: () => _selectCompany(null),
                    onInfoTap: _showRandomInfo,
                  );
                }
                if (_filteredCompanies.isNotEmpty && index == prefixCount - 1) {
                  return Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'Empresas',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: _PickerColors.text(isDark),
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  );
                }
                if (_filteredCompanies.isEmpty) return _buildEmptyState();
                final company = _filteredCompanies[index - prefixCount];
                return _CompanyItem(
                  company: company,
                  isSelected: company.id == widget.selectedCompanyId,
                  isDark: isDark,
                  displayedDrivers: _displayDriversFor(company),
                  hasDrivers: _hasDrivers(company),
                  onTap: () => _selectCompany(company.id),
                  onDetailsTap: () => _showCompanyDetails(company),
                );
              },
            ),
          );
        },
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final isDark = widget.isDark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Center(
          child: Container(
            margin: const EdgeInsets.only(top: 12, bottom: 20),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: isDark ? AppColors.darkTextHint : const Color(0xFFBDBDBD),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
        Row(
          children: [
            const Icon(
              Icons.business_rounded,
              color: AppColors.primary,
              size: 26,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Seleccionar empresa',
                style:
                    Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: _PickerColors.text(isDark),
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                    ) ??
                    TextStyle(
                      color: _PickerColors.text(isDark),
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                    ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _searchController,
          focusNode: _searchFocusNode,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _searchFocusNode.unfocus(),
          style: TextStyle(color: _PickerColors.text(isDark), fontSize: 16),
          decoration: InputDecoration(
            hintText: 'Buscar empresa por nombre',
            hintStyle: TextStyle(color: _PickerColors.secondary(isDark)),
            prefixIcon: Icon(
              Icons.search_rounded,
              color: _PickerColors.secondary(isDark),
            ),
            suffixIcon: _searchController.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Limpiar búsqueda',
                    onPressed: () => _searchController.clear(),
                    icon: Icon(
                      Icons.close_rounded,
                      color: _PickerColors.secondary(isDark),
                    ),
                  ),
            filled: true,
            fillColor: _PickerColors.field(isDark),
            contentPadding: const EdgeInsets.symmetric(vertical: 14),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: _PickerColors.border(isDark)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: _PickerColors.border(isDark)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: AppColors.primary, width: 2),
            ),
          ),
        ),
        const SizedBox(height: 4),
      ],
    );
  }

  Widget _buildEmptyState() {
    final isDark = widget.isDark;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 32),
      child: Column(
        children: [
          Icon(
            Icons.search_off_rounded,
            size: 36,
            color: _PickerColors.secondary(isDark),
          ),
          const SizedBox(height: 10),
          Text(
            _searchController.text.trim().isEmpty
                ? 'No hay empresas disponibles'
                : 'No encontramos esa empresa',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: _PickerColors.text(isDark),
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (_searchController.text.isNotEmpty)
            TextButton(
              onPressed: _searchController.clear,
              child: const Text(
                'Limpiar búsqueda',
                style: TextStyle(color: AppColors.primary),
              ),
            ),
        ],
      ),
    );
  }

  void _showRandomInfo() {
    _searchFocusNode.unfocus();
    final isDark = widget.isDark;
    showModalBottomSheet(
      context: context,
      backgroundColor: _PickerColors.background(isDark),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      clipBehavior: Clip.antiAlias,
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.shuffle_rounded, color: AppColors.primary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '¿Cómo funciona Al azar?',
                        style: TextStyle(
                          color: _PickerColors.text(isDark),
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  'La búsqueda empieza por la empresa con el conductor más cercano. '
                  'Si nadie acepta, continúa automáticamente entre otras empresas cercanas.',
                  style: TextStyle(
                    color: _PickerColors.secondary(isDark),
                    fontSize: 14,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _PickerColors {
  static Color background(bool dark) =>
      dark ? AppColors.darkBackground : AppColors.lightBackground;
  static Color card(bool dark) =>
      dark ? AppColors.darkSurface : AppColors.lightCard;
  static Color field(bool dark) =>
      dark ? AppColors.darkSurface : AppColors.lightCard;
  static Color tile(bool dark) =>
      dark ? AppColors.darkCard : AppColors.lightBackground;
  static Color border(bool dark) =>
      dark ? AppColors.darkDivider : AppColors.lightDivider;
  static Color text(bool dark) =>
      dark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
  static Color secondary(bool dark) =>
      dark ? AppColors.darkTextSecondary : const Color(0xFF595959);
  static Color selectedCard(bool dark) =>
      dark ? AppColors.darkCard : const Color(0xFFEAF5FF);
  static Color pressed(bool dark) =>
      dark ? AppColors.darkCard : AppColors.lightDivider;
  static Color available(bool dark) =>
      dark ? const Color(0xFF81C784) : const Color(0xFF2E7D32);
}

class _OptionCard extends StatelessWidget {
  const _OptionCard({
    required this.isDark,
    required this.isSelected,
    required this.onTap,
    required this.child,
  });

  final bool isDark;
  final bool isSelected;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: isSelected,
      child: Material(
        color: isSelected
            ? _PickerColors.selectedCard(isDark)
            : _PickerColors.card(isDark),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: isSelected
                ? AppColors.primary
                : _PickerColors.border(isDark),
            width: isSelected ? 1.5 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          splashFactory: NoSplash.splashFactory,
          overlayColor: WidgetStatePropertyAll(_PickerColors.pressed(isDark)),
          child: Padding(padding: const EdgeInsets.all(14), child: child),
        ),
      ),
    );
  }
}

class _RandomCompanyItem extends StatelessWidget {
  const _RandomCompanyItem({
    required this.isSelected,
    required this.isDark,
    required this.onTap,
    required this.onInfoTap,
  });

  final bool isSelected;
  final bool isDark;
  final VoidCallback onTap;
  final VoidCallback onInfoTap;

  @override
  Widget build(BuildContext context) {
    return _OptionCard(
      isDark: isDark,
      isSelected: isSelected,
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: _PickerColors.tile(isDark),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.shuffle_rounded,
              color: AppColors.primary,
              size: 23,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Al azar',
                  style: TextStyle(
                    color: _PickerColors.text(isDark),
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Busca entre las empresas cercanas',
                  style: TextStyle(
                    color: _PickerColors.secondary(isDark),
                    fontSize: 13,
                  ),
                ),
                if (isSelected) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Seleccionada',
                    style: TextStyle(
                      color: _PickerColors.text(isDark),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
          IconButton(
            tooltip: 'Información sobre Al azar',
            onPressed: onInfoTap,
            style: ButtonStyle(
              splashFactory: NoSplash.splashFactory,
              overlayColor: WidgetStatePropertyAll(
                _PickerColors.pressed(isDark),
              ),
            ),
            icon: const Icon(
              Icons.info_outline_rounded,
              color: AppColors.primary,
            ),
          ),
        ],
      ),
    );
  }
}

class _CompanyItem extends StatelessWidget {
  const _CompanyItem({
    required this.company,
    required this.isSelected,
    required this.isDark,
    required this.displayedDrivers,
    required this.hasDrivers,
    required this.onTap,
    required this.onDetailsTap,
  });

  final CompanyVehicleOption company;
  final bool isSelected;
  final bool isDark;
  final int displayedDrivers;
  final bool hasDrivers;
  final VoidCallback onTap;
  final VoidCallback onDetailsTap;

  @override
  Widget build(BuildContext context) {
    return _OptionCard(
      isDark: isDark,
      isSelected: isSelected,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Tooltip(
                message: 'Ver detalles de ${company.nombre}',
                child: InkWell(
                  onTap: onDetailsTap,
                  borderRadius: BorderRadius.circular(12),
                  splashFactory: NoSplash.splashFactory,
                  overlayColor: WidgetStatePropertyAll(
                    _PickerColors.pressed(isDark),
                  ),
                  child: Container(
                    width: 48,
                    height: 48,
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: _PickerColors.tile(isDark),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: CompanyLogo(
                      logoKey: company.logoUrl,
                      nombreEmpresa: company.nombre,
                      size: 42,
                      fontSize: 18,
                      backgroundColor: _PickerColors.tile(isDark),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      company.nombre,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: _PickerColors.text(isDark),
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (isSelected) ...[
                      const SizedBox(height: 3),
                      Text(
                        'Seleccionada',
                        style: TextStyle(
                          color: _PickerColors.text(isDark),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    if (company.calificacion > 0) ...[
                      const SizedBox(height: 3),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.star_rounded,
                            color: Color(0xFFFFB300),
                            size: 17,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            company.calificacion.toStringAsFixed(1),
                            style: TextStyle(
                              color: _PickerColors.secondary(isDark),
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Ver detalles de la empresa',
                onPressed: onDetailsTap,
                style: ButtonStyle(
                  splashFactory: NoSplash.splashFactory,
                  overlayColor: WidgetStatePropertyAll(
                    _PickerColors.pressed(isDark),
                  ),
                ),
                icon: Icon(
                  Icons.info_outline_rounded,
                  color: _PickerColors.secondary(isDark),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.directions_car_rounded,
                    size: 17,
                    color: hasDrivers
                        ? _PickerColors.available(isDark)
                        : _PickerColors.secondary(isDark),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    hasDrivers
                        ? (displayedDrivers == 0
                              ? 'Conductor cercano'
                              : displayedDrivers == 1
                              ? '1 conductor'
                              : '$displayedDrivers conductores')
                        : 'Sin conductores',
                    style: TextStyle(
                      color: hasDrivers
                          ? _PickerColors.available(isDark)
                          : _PickerColors.secondary(isDark),
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              Text(
                formatCurrency(company.tarifaTotal),
                style: const TextStyle(
                  color: AppColors.primary,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
