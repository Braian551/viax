import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../searching_driver_state.dart';
import '../matching_status.dart';
import 'compact_sheet_row.dart';
import 'dynamic_status_header.dart';
import 'expanded_sheet_content.dart';
import 'matching_sheet_header.dart';

class SearchFlowSheet extends StatefulWidget {
  final SearchingDriverState state;
  final DraggableScrollableController sheetController;
  final List<FlowHeaderMessage> headerMessages;
  final Widget leading;
  final Widget trailing;
  final String originLabel;
  final String destinationLabel;
  final String vehicleLabel;
  final String? priceLabel;
  final String paymentLabel;
  final VoidCallback? onAuthorizeExtension;
  final VoidCallback onCancel;
  final VoidCallback? onFareSelected;
  final VoidCallback? onReviewServices;

  const SearchFlowSheet({
    super.key,
    required this.state,
    required this.headerMessages,
    required this.leading,
    required this.trailing,
    required this.originLabel,
    required this.destinationLabel,
    required this.vehicleLabel,
    required this.paymentLabel,
    this.onAuthorizeExtension,
    required this.onCancel,
    required this.sheetController,
    this.priceLabel,
    this.onFareSelected,
    this.onReviewServices,
  });

  @override
  State<SearchFlowSheet> createState() => _SearchFlowSheetState();
}

class _SearchFlowSheetState extends State<SearchFlowSheet> {
  double? _lastCompactSize;
  bool _adjustingCompact = false;

  void _expandSheet() {
    final controller = widget.sheetController;
    if (!controller.isAttached) return;
    controller.animateTo(
      SearchSheetExtent.expanded,
      duration: MediaQuery.disableAnimationsOf(context)
          ? const Duration(milliseconds: 1)
          : const Duration(milliseconds: 320),
      curve: Curves.easeInOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final isNarrow = MediaQuery.sizeOf(context).width < 360;
    final searching = widget.state.flowState == SearchFlowState.searchingDriver;
    final hasBanner =
        searching && MatchingStatus.fromState(widget.state).banner != null;
    final compactSize = SearchSheetExtent.compactFor(
      context,
      hasBanner: hasBanner,
    );
    final previous = _lastCompactSize;
    _lastCompactSize = compactSize;
    final controller = widget.sheetController;
    if (previous != null &&
        (previous - compactSize).abs() > 0.001 &&
        controller.isAttached &&
        controller.size <= previous + 0.015) {
      _adjustingCompact = true;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted || !controller.isAttached) return;
        try {
          await controller.animateTo(
            compactSize,
            duration: MediaQuery.disableAnimationsOf(context)
                ? const Duration(milliseconds: 1)
                : const Duration(milliseconds: 250),
            curve: Curves.easeOutCubic,
          );
        } finally {
          if (mounted) setState(() => _adjustingCompact = false);
        }
      });
    }

    return DraggableScrollableSheet(
      controller: widget.sheetController,
      initialChildSize: compactSize,
      // El mínimo conserva el encabezado y permite recuperar el panel.
      minChildSize: compactSize,
      maxChildSize: SearchSheetExtent.expanded,
      snap: true,
      shouldCloseOnMinExtent: false,
      builder: (context, scrollController) {
        // Solo el panel escucha el tamaño para evitar reconstruir el mapa al arrastrar.
        return ListenableBuilder(
          listenable: widget.sheetController,
          builder: (context, _) {
            final size = widget.sheetController.isAttached
                ? widget.sheetController.size
                : compactSize;
            final isExpanded = size >= 0.72;
            final showDetails = !_adjustingCompact && size > compactSize + 0.01;
            return Container(
              decoration: BoxDecoration(
                color: colorScheme.surface,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(20),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.28 : 0.12),
                    blurRadius: 26,
                    offset: const Offset(0, -8),
                  ),
                ],
              ),
              child: SingleChildScrollView(
                controller: scrollController,
                // Toda la superficie responde al deslizamiento, incluido el relleno.
                dragStartBehavior: DragStartBehavior.down,
                // El gesto sigue activo aunque el contenido compacto quepa completo.
                physics: const AlwaysScrollableScrollPhysics(
                  parent: ClampingScrollPhysics(),
                ),
                padding: EdgeInsets.fromLTRB(
                  isNarrow ? 14 : 18,
                  0,
                  isNarrow ? 14 : 18,
                  (isExpanded ? 18 : 8) + MediaQuery.of(context).padding.bottom,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      height: searching ? 24 : 36,
                      width: double.infinity,
                      child: Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: theme.dividerColor.withValues(
                              alpha: isDark ? 0.9 : 0.72,
                            ),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                    ),
                    if (isExpanded)
                      _ExpandedSheetHeader(
                        state: widget.state,
                        messages: widget.headerMessages,
                        trailing: widget.trailing,
                      )
                    else if (searching)
                      MatchingSheetHeader(
                        state: widget.state,
                        trailing: widget.trailing,
                        onExpand: showDetails ? null : _expandSheet,
                      )
                    else
                      CompactSheetRow(
                        leading:
                            widget.state.flowState ==
                                SearchFlowState.searchingDriver
                            ? null
                            : widget.leading,
                        trailing: widget.trailing,
                        messages: widget.headerMessages,
                        currentMessageIndex: widget.state.dynamicMessageIndex,
                        onExpand: showDetails ? null : _expandSheet,
                      ),
                    // Evitar animar la altura mientras el dedo controla el panel.
                    if (showDetails)
                      Padding(
                        padding: EdgeInsets.only(top: isExpanded ? 18 : 12),
                        child: ExpandedSheetContent(
                          state: widget.state,
                          originLabel: widget.originLabel,
                          destinationLabel: widget.destinationLabel,
                          vehicleLabel: widget.vehicleLabel,
                          priceLabel: widget.priceLabel,
                          paymentLabel: widget.paymentLabel,
                          onAuthorizeExtension: widget.onAuthorizeExtension,
                          onCancel: widget.onCancel,
                          onFareSelected: widget.onFareSelected,
                          onReviewServices: widget.onReviewServices,
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _ExpandedSheetHeader extends StatelessWidget {
  final SearchingDriverState state;
  final List<FlowHeaderMessage> messages;
  final Widget trailing;

  const _ExpandedSheetHeader({
    required this.state,
    required this.messages,
    required this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final searching = state.flowState == SearchFlowState.searchingDriver;
    final message = messages.isEmpty ? null : messages.first;
    final title = message?.title ?? 'Detalles del viaje';
    final subtitle = message?.subtitle ?? '';

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: colors.onSurface,
                ),
              ),
              if (subtitle.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 12),
        if (searching && state.noDriverTerminal)
          Icon(Icons.search_off_rounded, color: colors.onSurfaceVariant)
        else
          ExcludeSemantics(child: trailing),
      ],
    );
  }
}
