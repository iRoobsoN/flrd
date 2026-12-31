import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import '../../../core/localization/app_strings.dart';
import '../../../core/localization/language_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../core/window/custom_titlebar.dart';
import '../../marketplace/presentation/widgets/publish_template_dialog.dart';
import '../../projects/models/registered_project.dart';
import '../../projects/providers/projects_provider.dart';
import '../../projects/services/project_analyzer_service.dart';
import '../models/connected_device.dart';
import '../models/route_node.dart';
import '../providers/android_debug_provider.dart';
import '../providers/studio_provider.dart';
import '../providers/terminal_provider.dart';
import '../services/live_device_screen_tracker_service.dart';
import 'firebase_hub.dart';
import 'widgets/ai_screen_generator_dialog.dart';
import 'widgets/android_debug_controls.dart';
import 'widgets/embedded_code_viewer.dart';
import 'widgets/project_packages_permissions_hub.dart';
import 'widgets/route_connector_painter.dart';
import 'widgets/route_node_card.dart';
import 'widgets/screen_materials_builder.dart';

class AppStudioScreen extends ConsumerStatefulWidget {
  final RegisteredProject project;

  const AppStudioScreen({super.key, required this.project});

  /// Opens a 750px wide code dialog displaying EmbeddedCodeViewer for the given node.
  static Future<void> showFullscreenCodeModal(
    BuildContext context, {
    required String projectPath,
    required RouteNode node,
  }) {
    return showDialog(
      context: context,
      barrierDismissible: true,
      barrierColor: Colors.black.withValues(alpha: 0.7),
      builder: (dialogContext) {
        return LanguageReactiveBuilder(
          builder: (_) => Dialog(
            backgroundColor: AppColors.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: const BorderSide(color: AppColors.border),
            ),
            insetPadding:
                const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
            child: SizedBox(
              width: 750,
              height: 650,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: EmbeddedCodeViewer(
                  projectPath: projectPath,
                  node: node,
                  isExpanded: true,
                  onToggleExpand: () => Navigator.of(dialogContext).pop(),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  ConsumerState<AppStudioScreen> createState() => _AppStudioScreenState();
}

class _AppStudioScreenState extends ConsumerState<AppStudioScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TransformationController _transformationController =
      TransformationController();
  int _inspectorTabIndex = 0; // 0: Route Details, 1: View Dart Code
  int _lastTabIndex = 0;
  final ValueNotifier<bool> _isDraggingNodeNotifier =
      ValueNotifier<bool>(false);
  final ValueNotifier<NodeDragOverride?> _dragOverrideNotifier =
      ValueNotifier<NodeDragOverride?>(null);
  bool _isRescanningRoutes = false;
  bool _isDiagramCollapsed = false;
  late RegisteredProject _currentProject;
  bool _showAndroidConsole = false;
  String? _currentCode;
  String? _lastSelectedNodeId;

  void _onCodeViewerChanged(String code) {
    if (_currentCode == code) return;
    _currentCode = code;
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        setState(() {});
      }
    });
  }

  Offset? _findNodePosition(String nodeId) {
    final nodes = ref.read(studioProvider).nodes;
    for (final node in nodes) {
      if (node.id == nodeId) return node.position;
    }
    return null;
  }

  void _onNodeDragStart(RouteNode node) {
    if (!mounted) return;
    _dragOverrideNotifier.value = (nodeId: node.id, position: node.position);
    if (!_isDraggingNodeNotifier.value) {
      _isDraggingNodeNotifier.value = true;
    }
  }

  void _onNodeDragEnd(String nodeId) {
    if (!mounted) return;
    final active = _dragOverrideNotifier.value;
    if (active != null && active.nodeId == nodeId) {
      ref
          .read(studioProvider.notifier)
          .updateNodePosition(nodeId, active.position);
      _dragOverrideNotifier.value = null;
    }
    if (_isDraggingNodeNotifier.value) {
      _isDraggingNodeNotifier.value = false;
    }
  }

  Size _lastCanvasViewportSize = const Size(1200, 800);

  void _onNodeDragUpdate(String nodeId, Offset delta) {
    if (delta == Offset.zero) return;
    final current = _dragOverrideNotifier.value;
    final basePos = (current != null && current.nodeId == nodeId)
        ? current.position
        : _findNodePosition(nodeId);
    if (basePos == null) return;
    // GestureDetector inside InteractiveViewer already receives delta transformed
    // into canvas coordinates; applying delta directly keeps 1:1 mouse tracking
    // across all zoom levels without double-dividing by scale.
    _dragOverrideNotifier.value = (
      nodeId: nodeId,
      position: basePos + delta,
    );
  }

  @override
  void initState() {
    super.initState();
    _currentProject = widget.project;
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(() {
      if (!mounted) return;
      if (_lastTabIndex != _tabController.index) {
        _lastTabIndex = _tabController.index;
        setState(() {});
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (kIsWeb && Uri.base.queryParameters['inspect'] == 'true') {
        final nodes = ref.read(studioProvider).nodes;
        if (nodes.isNotEmpty) {
          ref.read(studioProvider.notifier).selectNode(nodes.first.id);
          setState(() {
            _inspectorTabIndex = 1;
          });
        }
      }
      if (!kIsWeb && !Platform.environment.containsKey('FLUTTER_TEST')) {
        ref.read(androidDebugProvider.notifier).scanDevices();
      }
    });
  }

  @override
  void didUpdateWidget(covariant AppStudioScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.project != widget.project) {
      _currentProject = widget.project;
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _transformationController.dispose();
    _isDraggingNodeNotifier.dispose();
    _dragOverrideNotifier.dispose();
    super.dispose();
  }

  void _fitView(List<RouteNode> nodes) {
    if (nodes.isEmpty) {
      _transformationController.value = Matrix4.identity();
      return;
    }

    double minX = double.infinity;
    double minY = double.infinity;
    double maxX = double.negativeInfinity;
    double maxY = double.negativeInfinity;

    for (final node in nodes) {
      final double cardH = node.isCollapsed ? 38.0 : 110.0;
      const double cardW = 260.0;
      if (node.position.dx < minX) minX = node.position.dx;
      if (node.position.dy < minY) minY = node.position.dy;
      if (node.position.dx + cardW > maxX) maxX = node.position.dx + cardW;
      if (node.position.dy + cardH > maxY) maxY = node.position.dy + cardH;
    }

    final contentWidth = maxX - minX;
    final contentHeight = maxY - minY;

    if (contentWidth <= 0 || contentHeight <= 0) {
      _transformationController.value = Matrix4.identity();
      return;
    }

    const padding = 60.0;
    final availableWidth =
        (_lastCanvasViewportSize.width - padding * 2).clamp(100.0, 10000.0);
    final availableHeight =
        (_lastCanvasViewportSize.height - padding * 2).clamp(100.0, 10000.0);

    final scaleX = availableWidth / contentWidth;
    final scaleY = availableHeight / contentHeight;
    final targetScale = (scaleX < scaleY ? scaleX : scaleY).clamp(0.1, 1.5);

    final centerX = (minX + maxX) / 2;
    final centerY = (minY + maxY) / 2;

    final tx = (_lastCanvasViewportSize.width / 2) - (centerX * targetScale);
    final ty = (_lastCanvasViewportSize.height / 2) - (centerY * targetScale);

    final matrix = Matrix4.identity()
      ..translateByDouble(tx, ty, 0, 1)
      ..scaleByDouble(targetScale, targetScale, targetScale, 1);

    _transformationController.value = matrix;
  }

  Offset _resolveZoomFocalPoint() {
    final viewportCenter = Offset(
      _lastCanvasViewportSize.width / 2,
      _lastCanvasViewportSize.height / 2,
    );
    final studio = ref.read(studioProvider);
    final matrix = _transformationController.value;
    final selected = studio.selectedNode;
    if (selected != null) {
      final cardCenter = Offset(
        selected.position.dx + 130.0,
        selected.position.dy + (selected.isCollapsed ? 19.0 : 55.0),
      );
      final screenPt = MatrixUtils.transformPoint(matrix, cardCenter);
      if (screenPt.dx >= 0 &&
          screenPt.dx <= _lastCanvasViewportSize.width &&
          screenPt.dy >= 0 &&
          screenPt.dy <= _lastCanvasViewportSize.height) {
        return screenPt;
      }
    }
    if (studio.nodes.isNotEmpty) {
      var minX = double.infinity;
      var minY = double.infinity;
      var maxX = double.negativeInfinity;
      var maxY = double.negativeInfinity;
      for (final node in studio.nodes) {
        final h = node.isCollapsed ? 38.0 : 110.0;
        if (node.position.dx < minX) minX = node.position.dx;
        if (node.position.dy < minY) minY = node.position.dy;
        if (node.position.dx + 260.0 > maxX) maxX = node.position.dx + 260.0;
        if (node.position.dy + h > maxY) maxY = node.position.dy + h;
      }
      final topLeft = MatrixUtils.transformPoint(matrix, Offset(minX, minY));
      final bottomRight =
          MatrixUtils.transformPoint(matrix, Offset(maxX, maxY));
      final fitsWidth =
          (bottomRight.dx - topLeft.dx) <= _lastCanvasViewportSize.width;
      final fitsHeight =
          (bottomRight.dy - topLeft.dy) <= _lastCanvasViewportSize.height;
      if (fitsWidth && fitsHeight) {
        return Offset(
          (topLeft.dx + bottomRight.dx) / 2,
          (topLeft.dy + bottomRight.dy) / 2,
        );
      }
    }
    return viewportCenter;
  }

  void _zoomBy(double factor) {
    final current = _transformationController.value;
    final currentScale = current.getMaxScaleOnAxis().clamp(0.1, 2.5);
    final targetScale = (currentScale * factor).clamp(0.1, 2.5);
    final ratio = targetScale / currentScale;
    if ((ratio - 1.0).abs() < 0.0001) return;
    final focal = _resolveZoomFocalPoint();
    final next = Matrix4.identity()
      ..translateByDouble(focal.dx, focal.dy, 0, 1)
      ..scaleByDouble(ratio, ratio, ratio, 1)
      ..translateByDouble(-focal.dx, -focal.dy, 0, 1)
      ..multiply(current);
    _transformationController.value = next;
  }

  void _zoomIn() => _zoomBy(1.2);

  void _zoomOut() => _zoomBy(0.8);

  void _resetZoom() {
    final currentScale =
        _transformationController.value.getMaxScaleOnAxis().clamp(0.1, 2.5);
    _zoomBy(1.0 / currentScale);
  }

  Future<void> _rescanProjectRoutes() async {
    if (_isRescanningRoutes) return;
    if (kIsWeb) {
      AppToast.info(
        context,
        tr(
            'O reescaneamento de arquivos locais está disponível no app desktop.',
            'Rescanning local files is available in the desktop app.',
            'El reescaneo de archivos locales está disponible en la app de escritorio.'),
      );
      return;
    }

    final pubspecFile = File(p.join(widget.project.path, 'pubspec.yaml'));
    if (!pubspecFile.existsSync()) {
      AppToast.warning(
        context,
        tr(
            'Projeto não encontrado no disco para reescanear rotas.',
            'Project not found on disk to rescan routes.',
            'Proyecto no encontrado en disco para reescanear rutas.'),
      );
      return;
    }

    setState(() => _isRescanningRoutes = true);
    try {
      final result =
          await ProjectAnalyzerService.analyzeProject(widget.project.path);
      if (!mounted) return;
      ref.read(projectsProvider.notifier).registerProject(result.project);
      ref.read(studioProvider.notifier).setNodes(result.routeNodes);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _fitView(result.routeNodes);
      });
      final count = result.routeNodes.length;
      AppToast.success(
        context,
        tr(
            '$count ${count == 1 ? 'tela/rota detectada' : 'telas/rotas detectadas'} em ${result.project.name}.',
            '$count ${count == 1 ? 'screen/route detected' : 'screens/routes detected'} in ${result.project.name}.',
            '$count ${count == 1 ? 'pantalla/ruta detectada' : 'pantallas/rutas detectadas'} en ${result.project.name}.'),
      );
    } catch (e) {
      if (!mounted) return;
      AppToast.error(
        context,
        tr(
            'Falha ao reescanear rotas do projeto: $e',
            'Failed to rescan project routes: $e',
            'Error al reescanear las rutas del proyecto: $e'),
      );
    } finally {
      if (mounted) {
        setState(() => _isRescanningRoutes = false);
      }
    }
  }

  Future<void> _openVsCode() async {
    if (kIsWeb) {
      AppToast.info(
        context,
        tr(
            'Abra no seu terminal local: code "${widget.project.path}"',
            'Open in your local terminal: code "${widget.project.path}"',
            'Ábrelo en tu terminal local: code "${widget.project.path}"'),
      );
      return;
    }
    try {
      await Process.run('code', [widget.project.path], runInShell: true);
    } catch (e) {
      if (mounted) {
        AppToast.error(
            context,
            tr('Erro ao abrir VS Code: $e', 'Error opening VS Code: $e',
                'Error al abrir VS Code: $e'));
      }
    }
  }

  Future<void> _openDirectory() async {
    if (kIsWeb) return;
    try {
      if (Platform.isWindows) {
        await Process.run(
            'explorer', [widget.project.path.replaceAll('/', '\\')]);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(appLanguageProvider);
    final studio = ref.watch(studioProvider);
    final studioNotifier = ref.read(studioProvider.notifier);
    final selectedNode = studio.selectedNode;
    final liveDeviceInfo = ref.watch(
      androidDebugProvider.select(
        (s) => (
          isRunning: s.isRunningOrReloading,
          liveScreen: s.liveDeviceScreen,
          deviceName: s.selectedDevice?.name,
        ),
      ),
    );
    final matchedLiveNode =
        (liveDeviceInfo.isRunning && liveDeviceInfo.liveScreen != null)
            ? LiveDeviceScreenTrackerService.matchRouteNode(
                liveDeviceInfo.liveScreen!,
                studio.nodes,
              )
            : null;

    ref.listen<AndroidDebugState>(androidDebugProvider, (prev, next) {
      if (!mounted) return;
      final wasActive = prev?.isActiveSession ?? false;
      final isNowActive = next.isActiveSession;

      if (!wasActive && isNowActive) {
        ref
            .read(terminalProvider.notifier)
            .setProjectDirectory(widget.project.path);
        ref.read(terminalProvider.notifier).focusDebugTab();
        setState(() {
          _showAndroidConsole = true;
        });
      } else if (wasActive && !isNowActive) {
        setState(() {
          // Persistent VS Code-style terminal: keep panel visible after stop/failure/disconnect.
          _showAndroidConsole = true;
        });
      } else if (!isNowActive &&
          next.status == DeviceRunStatus.error &&
          prev?.status != DeviceRunStatus.error) {
        ref.read(terminalProvider.notifier).focusDebugTab();
        setState(() {
          _showAndroidConsole = true;
        });
      }
    });

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            // Custom TitleBar with Back Button
            CustomTitleBar(
              showBackButton: true,
              onBack: () => Navigator.of(context).pop(),
            ),

            // Studio Header & Project Bar with integrated compact view switcher
            _buildProjectHeader(studio, studioNotifier),

            // Non-intrusive live indicator showing which screen is open on the phone
            if (liveDeviceInfo.isRunning &&
                liveDeviceInfo.liveScreen != null &&
                liveDeviceInfo.liveScreen!.hasLocation)
              _buildLiveDeviceScreenBar(
                liveScreen: liveDeviceInfo.liveScreen!,
                deviceName: liveDeviceInfo.deviceName,
                matchedNode: matchedLiveNode,
                selectedNodeId: studio.selectedNodeId,
                studioNotifier: studioNotifier,
              ),

            // Tab Views
            Expanded(
              child: TabBarView(
                controller: _tabController,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  // Tab 1: Interactive Route Flowchart
                  _buildFlowchartTab(
                    context,
                    studio,
                    studioNotifier,
                    selectedNode,
                    liveDeviceNodeId: matchedLiveNode?.id,
                  ),

                  // Tab 2: Unified Packages (pub.dev) & Native Permissions Hub
                  ProjectPackagesPermissionsHub(
                    project: _currentProject,
                    onProjectUpdated: (updated) {
                      setState(() => _currentProject = updated);
                    },
                  ),

                  // Tab 3: Firebase guided provisioning
                  FirebaseHub(project: _currentProject),
                ],
              ),
            ),

            if (_showAndroidConsole)
              RepaintBoundary(
                child: AndroidDebugConsolePanel(
                  projectPath: widget.project.path,
                  onClose: () => setState(() => _showAndroidConsole = false),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildProjectHeader(
      StudioState studio, StudioNotifier studioNotifier) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: const BoxDecoration(
        color: AppColors.backgroundSecondary,
        border: Border(
          bottom: BorderSide(color: AppColors.borderSubtle),
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(
              Icons.hub_rounded,
              color: AppColors.primary,
              size: 16,
            ),
          ),
          const SizedBox(width: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 120),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  widget.project.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  widget.project.path,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    color: AppColors.textMuted.withValues(alpha: 0.8),
                    fontSize: 8.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),

          // Integrated Studio View Switcher + Quick Action Buttons in one unified
          // scrollable bar so neither section gets starved by a 50/50 Flex split.
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildStudioViewSwitcher(),
                  const SizedBox(width: 8),
                  AndroidDebugToolbarControls(
                    projectPath: widget.project.path,
                    isConsoleOpen: _showAndroidConsole,
                    onToggleConsole: () => setState(
                      () => _showAndroidConsole = !_showAndroidConsole,
                    ),
                  ),
                  const SizedBox(width: 4),
                  OutlinedButton.icon(
                    key: const ValueKey('collapse_all_button'),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: AppColors.border),
                      backgroundColor: AppColors.surface,
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 5,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    onPressed: () {
                      final allCollapsed = studio.nodes.isNotEmpty &&
                          studio.nodes.every((n) => n.isCollapsed);
                      studioNotifier.setAllNodesCollapsed(!allCollapsed);
                    },
                    icon: Icon(
                      studio.nodes.isNotEmpty &&
                              studio.nodes.every((n) => n.isCollapsed)
                          ? Icons.unfold_more_rounded
                          : Icons.unfold_less_rounded,
                      size: 12,
                      color: AppColors.textSecondary,
                    ),
                    label: Text(
                      studio.nodes.isNotEmpty &&
                              studio.nodes.every((n) => n.isCollapsed)
                          ? tr('Expandir Tudo', 'Expand All', 'Expandir Todo')
                          : tr(
                              'Recolher Tudo', 'Collapse All', 'Contraer Todo'),
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  OutlinedButton.icon(
                    key: const ValueKey('toolbar_fit_view_button'),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: AppColors.border),
                      backgroundColor: AppColors.surface,
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 5,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    onPressed: () => _fitView(studio.nodes),
                    icon: const Icon(
                      Icons.fit_screen_rounded,
                      size: 12,
                      color: AppColors.textSecondary,
                    ),
                    label: Text(
                      tr('Ajustar à Tela', 'Fit View', 'Ajustar Vista'),
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),

                  // Toggle Diagram Collapse Button (Full width expansion for Inspector / Code)
                  OutlinedButton.icon(
                    key: const ValueKey('toggle_diagram_collapse_button'),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(
                        color: _isDiagramCollapsed
                            ? AppColors.primary
                            : AppColors.border,
                      ),
                      backgroundColor: _isDiagramCollapsed
                          ? AppColors.primary.withValues(alpha: 0.12)
                          : AppColors.surface,
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 5,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    onPressed: () {
                      setState(() {
                        _isDiagramCollapsed = !_isDiagramCollapsed;
                        if (_isDiagramCollapsed &&
                            studio.selectedNodeId == null &&
                            studio.nodes.isNotEmpty) {
                          studioNotifier.selectNode(studio.nodes.first.id);
                          _inspectorTabIndex = 1;
                        }
                      });
                    },
                    icon: Icon(
                      _isDiagramCollapsed
                          ? Icons.arrow_right_rounded
                          : Icons.arrow_left_rounded,
                      size: 12,
                      color: _isDiagramCollapsed
                          ? AppColors.primary
                          : AppColors.textSecondary,
                    ),
                    label: Text(
                      _isDiagramCollapsed
                          ? tr('▶ Mostrar Diagrama', '▶ Show Diagram',
                              '▶ Mostrar Diagrama')
                          : tr('◀ Recolher Diagrama', '◀ Collapse Diagram',
                              '◀ Contraer Diagrama'),
                      style: TextStyle(
                        color: _isDiagramCollapsed
                            ? AppColors.primary
                            : AppColors.textPrimary,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Tooltip(
                    message: tr(
                        'Reescanear telas e rotas do projeto em disco',
                        'Rescan project screens and routes on disk',
                        'Reescanear pantallas y rutas del proyecto en disco'),
                    child: InkWell(
                      key: const ValueKey('studio_rescan_routes_button'),
                      onTap: _isRescanningRoutes ? null : _rescanProjectRoutes,
                      borderRadius: BorderRadius.circular(6),
                      child: Container(
                        padding: const EdgeInsets.all(4.5),
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: _isRescanningRoutes
                            ? const SizedBox(
                                width: 12,
                                height: 12,
                                child: CircularProgressIndicator(
                                  strokeWidth: 1.6,
                                  color: AppColors.primary,
                                ),
                              )
                            : const Icon(
                                Icons.refresh_rounded,
                                size: 13,
                                color: AppColors.textSecondary,
                              ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: AppColors.border),
                      backgroundColor: AppColors.surface,
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 5,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    onPressed: _openDirectory,
                    icon: const Icon(
                      Icons.folder_open_rounded,
                      size: 12,
                      color: AppColors.textSecondary,
                    ),
                    label: Text(
                      tr('Pasta', 'Folder', 'Carpeta'),
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 9.5,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 3,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    onPressed: _openVsCode,
                    icon: const Icon(Icons.code_rounded, size: 12),
                    label: Text(
                      tr('Abrir no VS Code', 'Open VS Code',
                          'Abrir en VS Code'),
                      style: const TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: AppColors.secondary),
                      backgroundColor: AppColors.surface,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 3,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    onPressed: () => PublishTemplateDialog.show(
                      context,
                      projectPath: widget.project.path,
                    ),
                    icon: const Icon(
                      Icons.verified_user_outlined,
                      size: 12,
                      color: AppColors.secondary,
                    ),
                    label: Text(
                      tr('Publicar', 'Publish', 'Publicar'),
                      style: const TextStyle(
                        color: AppColors.secondary,
                        fontSize: 9.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStudioViewSwitcher() {
    return AnimatedBuilder(
      animation: _tabController,
      builder: (context, _) {
        final currentIndex = _tabController.index;
        return Container(
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.borderSubtle),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildStudioViewTab(
                index: 0,
                icon: Icons.alt_route_rounded,
                label: tr('Fluxograma de Rotas', 'Routes Flowchart',
                    'Diagrama de Rutas'),
                isSelected: currentIndex == 0,
              ),
              const SizedBox(width: 2),
              _buildStudioViewTab(
                index: 1,
                icon: Icons.extension_rounded,
                label: tr('Pacotes e Permissões', 'Packages & Permissions',
                    'Paquetes y Permisos'),
                isSelected: currentIndex == 1,
              ),
              const SizedBox(width: 2),
              _buildStudioViewTab(
                index: 2,
                icon: Icons.local_fire_department_rounded,
                label: 'Firebase',
                isSelected: currentIndex == 2,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildStudioViewTab({
    required int index,
    required IconData icon,
    required String label,
    required bool isSelected,
  }) {
    return InkWell(
      key: ValueKey('studio_view_tab_$index'),
      onTap: () {
        _tabController.animateTo(index);
        setState(() {});
      },
      borderRadius: BorderRadius.circular(6),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.primary.withValues(alpha: 0.18)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: isSelected
                ? AppColors.primary.withValues(alpha: 0.4)
                : Colors.transparent,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 11,
              color: isSelected ? AppColors.primary : AppColors.textMuted,
            ),
            const SizedBox(width: 2),
            Text(
              label,
              style: TextStyle(
                fontSize: 9,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                color: isSelected ? AppColors.textPrimary : AppColors.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLiveDeviceScreenBar({
    required LiveDeviceScreenSnapshot liveScreen,
    required String? deviceName,
    required RouteNode? matchedNode,
    required String? selectedNodeId,
    required StudioNotifier studioNotifier,
  }) {
    final isAlreadySelected =
        matchedNode != null && matchedNode.id == selectedNodeId;
    final screenLabel = matchedNode?.title ?? liveScreen.displayLabel;
    final locationLabel = matchedNode?.filePath.isNotEmpty == true
        ? matchedNode!.filePath
        : (liveScreen.filePath ?? liveScreen.routeName ?? '');

    void jumpToNode({required bool openCodeTab}) {
      if (matchedNode == null) return;
      if (_tabController.index != 0) {
        _tabController.animateTo(0);
      }
      studioNotifier.selectNode(matchedNode.id);
      setState(() {
        _inspectorTabIndex = openCodeTab ? 1 : 0;
      });
    }

    return Container(
      key: const ValueKey('live_device_screen_banner'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.success.withValues(alpha: 0.08),
        border: Border(
          bottom: BorderSide(
            color: AppColors.success.withValues(alpha: 0.28),
          ),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: const BoxDecoration(
              color: AppColors.success,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 8),
          const Icon(
            Icons.smartphone_rounded,
            size: 14,
            color: AppColors.success,
          ),
          const SizedBox(width: 6),
          Text(
            tr(
                'No celular${deviceName != null && deviceName.isNotEmpty ? " ($deviceName)" : ""}:',
                'On phone${deviceName != null && deviceName.isNotEmpty ? " ($deviceName)" : ""}:',
                'En el móvil${deviceName != null && deviceName.isNotEmpty ? " ($deviceName)" : ""}:'),
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 11,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              screenLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (locationLabel.isNotEmpty) ...[
            const SizedBox(width: 8),
            Flexible(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: AppColors.borderSubtle),
                ),
                child: Text(
                  locationLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    color: AppColors.secondary,
                    fontSize: 10,
                  ),
                ),
              ),
            ),
          ],
          const Spacer(),
          if (matchedNode != null && !isAlreadySelected) ...[
            OutlinedButton.icon(
              key: const ValueKey('jump_to_live_device_screen_button'),
              style: OutlinedButton.styleFrom(
                side: BorderSide(
                  color: AppColors.success.withValues(alpha: 0.55),
                ),
                backgroundColor: AppColors.success.withValues(alpha: 0.12),
                foregroundColor: AppColors.success,
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              onPressed: () => jumpToNode(openCodeTab: false),
              icon: const Icon(Icons.my_location_rounded, size: 12),
              label: Text(
                tr('Ir para tela', 'Go to screen', 'Ir a la pantalla'),
                style: const TextStyle(
                    fontSize: 10.5, fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(width: 6),
            OutlinedButton.icon(
              key: const ValueKey('open_live_device_code_button'),
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: AppColors.border),
                backgroundColor: AppColors.surface,
                foregroundColor: AppColors.textPrimary,
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              onPressed: () => jumpToNode(openCodeTab: true),
              icon: const Icon(
                Icons.code_rounded,
                size: 12,
                color: AppColors.secondary,
              ),
              label: Text(
                tr('Ver código', 'View code', 'Ver código'),
                style: const TextStyle(
                    fontSize: 10.5, fontWeight: FontWeight.w600),
              ),
            ),
          ] else if (isAlreadySelected) ...[
            Container(
              key: const ValueKey('live_device_matching_selection_badge'),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: AppColors.success.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: AppColors.success.withValues(alpha: 0.4),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.check_circle_outline_rounded,
                    size: 12,
                    color: AppColors.success,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    tr(
                        'Você está vendo esta tela',
                        'You are viewing this screen',
                        'Estás viendo esta pantalla'),
                    style: const TextStyle(
                      color: AppColors.success,
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ] else ...[
            Text(
              tr(
                  'Sugestão ao vivo (tela não mapeada no diagrama)',
                  'Live suggestion (screen not mapped in the diagram)',
                  'Sugerencia en vivo (pantalla no mapeada en el diagrama)'),
              style: const TextStyle(
                color: AppColors.textMuted,
                fontSize: 10,
              ),
            ),
          ],
          const SizedBox(width: 6),
          Tooltip(
            message: tr(
                'Atualizar tela detectada no aparelho',
                'Refresh screen detected on device',
                'Actualizar pantalla detectada en el dispositivo'),
            child: InkWell(
              key: const ValueKey('refresh_live_device_screen_button'),
              onTap: () => ref
                  .read(androidDebugProvider.notifier)
                  .refreshLiveDeviceScreen(),
              borderRadius: BorderRadius.circular(4),
              child: const Padding(
                padding: EdgeInsets.all(4),
                child: Icon(
                  Icons.refresh_rounded,
                  size: 13,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFlowchartTab(
    BuildContext context,
    StudioState studio,
    StudioNotifier notifier,
    RouteNode? selectedNode, {
    String? liveDeviceNodeId,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isViewingCode = _inspectorTabIndex == 1;

        final double sidebarWidth;
        if (selectedNode == null) {
          sidebarWidth = 0.0;
        } else if (_isDiagramCollapsed) {
          sidebarWidth = constraints.maxWidth;
        } else {
          final maxInspectorWidth = constraints.maxWidth >= 300.0
              ? (constraints.maxWidth - 280.0)
                  .clamp(300.0, constraints.maxWidth)
              : constraints.maxWidth;
          final double defaultSidebarWidth = isViewingCode ? 500.0 : 440.0;
          sidebarWidth = defaultSidebarWidth.clamp(
            constraints.maxWidth >= 280.0 ? 280.0 : constraints.maxWidth,
            maxInspectorWidth,
          );
        }

        final canvasWidth = selectedNode != null
            ? (_isDiagramCollapsed
                ? 0.0
                : (constraints.maxWidth - sidebarWidth)
                    .clamp(0.0, constraints.maxWidth))
            : constraints.maxWidth.clamp(0.0, constraints.maxWidth);
        final isNarrowCanvas = canvasWidth < 480;
        final safeCanvasWidth =
            canvasWidth.isFinite && canvasWidth > 0 ? canvasWidth : 1200.0;
        final safeCanvasHeight =
            constraints.maxHeight.isFinite && constraints.maxHeight > 0
                ? constraints.maxHeight
                : 800.0;
        _lastCanvasViewportSize = Size(safeCanvasWidth, safeCanvasHeight);

        final showCanvas = !_isDiagramCollapsed || selectedNode == null;

        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Flowchart Canvas Area (Isolated with RepaintBoundary)
            if (showCanvas)
              Expanded(
                child: RepaintBoundary(
                  child: Stack(
                    children: [
                      // Viewport-only batched infinite dot-grid (1 GPU drawRawPoints call,
                      // repaints ONLY when panning/zooming — zero cost on node drag/select).
                      Positioned.fill(
                        child: IgnorePointer(
                          child: RepaintBoundary(
                            child: CustomPaint(
                              painter: ViewportDotGridPainter(
                                transformationController:
                                    _transformationController,
                              ),
                            ),
                          ),
                        ),
                      ),

                      // Zoomable & Pannable Canvas (RepaintBoundary isolates the viewport)
                      RepaintBoundary(
                        child: ValueListenableBuilder<bool>(
                          valueListenable: _isDraggingNodeNotifier,
                          child: SizedBox(
                            width: 10000,
                            height: 6000,
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                // Curved Arrow Connections (listens directly to _dragOverrideNotifier)
                                Positioned.fill(
                                  child: IgnorePointer(
                                    child: CustomPaint(
                                      painter: RouteConnectorPainter(
                                        nodes: studio.nodes,
                                        selectedNodeId: studio.selectedNodeId,
                                        dragOverride: _dragOverrideNotifier,
                                      ),
                                    ),
                                  ),
                                ),

                                // Interactive Node Cards (each isolated in its own RepaintBoundary
                                // and GPU-translated during drag with zero layout/rebuild churn).
                                ...studio.nodes.map((node) {
                                  final cachedCard = RepaintBoundary(
                                    key: ValueKey(
                                        'node_card_boundary_${node.id}'),
                                    child: RouteNodeCard(
                                      key: ValueKey('node_card_${node.id}'),
                                      node: node,
                                      isSelected:
                                          node.id == studio.selectedNodeId,
                                      isLiveOnDevice:
                                          node.id == liveDeviceNodeId,
                                      onTap: () => notifier.selectNode(node.id),
                                      onToggleCollapse: () =>
                                          notifier.toggleNodeCollapse(node.id),
                                      onDragStart: () => _onNodeDragStart(node),
                                      onDragUpdate: (delta) =>
                                          _onNodeDragUpdate(node.id, delta),
                                      onDragEnd: () => _onNodeDragEnd(node.id),
                                    ),
                                  );
                                  return Positioned(
                                    key: ValueKey('node_pos_${node.id}'),
                                    left: node.position.dx,
                                    top: node.position.dy,
                                    child: ValueListenableBuilder<
                                        NodeDragOverride?>(
                                      valueListenable: _dragOverrideNotifier,
                                      child: cachedCard,
                                      builder: (context, override, child) {
                                        final isDragged = override != null &&
                                            override.nodeId == node.id;
                                        final offset = isDragged
                                            ? override.position - node.position
                                            : Offset.zero;
                                        // Keep Transform.translate mounted continuously so
                                        // starting/ending a drag never changes widget depth
                                        // and unmounts RouteNodeCard's GestureDetector.
                                        return Transform.translate(
                                          offset: offset,
                                          child: child,
                                        );
                                      },
                                    ),
                                  );
                                }),
                              ],
                            ),
                          ),
                          builder: (context, isDraggingNode, canvasChild) {
                            return InteractiveViewer(
                              transformationController:
                                  _transformationController,
                              panEnabled: !isDraggingNode,
                              trackpadScrollCausesScale: true,
                              minScale: 0.1,
                              maxScale: 2.5,
                              boundaryMargin: const EdgeInsets.all(5000),
                              constrained: false,
                              child: canvasChild!,
                            );
                          },
                        ),
                      ),

                      // Floating Canvas Controls & AI Generator Trigger
                      Positioned(
                        top: 16,
                        left: 16,
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: AppColors.surface.withValues(alpha: 0.92),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Row(
                            children: [
                              IconButton(
                                tooltip:
                                    tr('Aumentar Zoom', 'Zoom In', 'Acercar'),
                                icon: const Icon(Icons.add_rounded, size: 16),
                                color: AppColors.textPrimary,
                                onPressed: _zoomIn,
                              ),
                              ValueListenableBuilder<Matrix4>(
                                valueListenable: _transformationController,
                                builder: (context, matrix, _) {
                                  final pct = (matrix
                                              .getMaxScaleOnAxis()
                                              .clamp(0.1, 2.5) *
                                          100)
                                      .round();
                                  return Tooltip(
                                    message: tr(
                                        'Resetar zoom para 100%',
                                        'Reset zoom to 100%',
                                        'Restablecer zoom al 100%'),
                                    child: InkWell(
                                      key: const ValueKey(
                                        'canvas_zoom_percent_button',
                                      ),
                                      onTap: _resetZoom,
                                      borderRadius: BorderRadius.circular(5),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 4,
                                          vertical: 4,
                                        ),
                                        child: Text(
                                          '$pct%',
                                          style: const TextStyle(
                                            fontFamily: 'monospace',
                                            color: AppColors.textSecondary,
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                              IconButton(
                                tooltip:
                                    tr('Diminuir Zoom', 'Zoom Out', 'Alejar'),
                                icon:
                                    const Icon(Icons.remove_rounded, size: 16),
                                color: AppColors.textPrimary,
                                onPressed: _zoomOut,
                              ),
                              IconButton(
                                key: const ValueKey('fit_view_button'),
                                tooltip: tr('Centralizar/Ajustar à Tela',
                                    'Center/Fit View', 'Centrar/Ajustar Vista'),
                                icon: const Icon(
                                    Icons.center_focus_strong_rounded,
                                    size: 16),
                                color: AppColors.textPrimary,
                                onPressed: () => _fitView(studio.nodes),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                width: 1,
                                height: 20,
                                color: AppColors.border,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                tr(
                                    '${studio.nodes.length} Rotas Mapeadas',
                                    '${studio.nodes.length} Routes Mapped',
                                    '${studio.nodes.length} Rutas Mapeadas'),
                                style: const TextStyle(
                                  color: AppColors.textSecondary,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                width: 1,
                                height: 20,
                                color: AppColors.border,
                              ),
                              const SizedBox(width: 8),
                              IconButton(
                                key: const ValueKey(
                                    'canvas_collapse_diagram_button'),
                                tooltip: tr('Recolher Diagrama',
                                    'Collapse Diagram', 'Contraer Diagrama'),
                                icon: const Icon(Icons.arrow_left_rounded,
                                    size: 16),
                                color: AppColors.textPrimary,
                                onPressed: () {
                                  setState(() {
                                    _isDiagramCollapsed = true;
                                    if (studio.selectedNodeId == null &&
                                        studio.nodes.isNotEmpty) {
                                      notifier
                                          .selectNode(studio.nodes.first.id);
                                      _inspectorTabIndex = 1;
                                    }
                                  });
                                },
                              ),
                            ],
                          ),
                        ),
                      ),

                      // Action Button: AI Screen Gen (Repositions dynamically when canvas is narrow)
                      Positioned(
                        top: isNarrowCanvas ? 72 : 16,
                        right: isNarrowCanvas ? null : 16,
                        left: isNarrowCanvas ? 16 : null,
                        child: Row(
                          children: [
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.secondary,
                                foregroundColor: AppColors.background,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 10,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                              onPressed: () => AiScreenGeneratorDialog.show(
                                context,
                                widget.project,
                              ),
                              icon: const Icon(Icons.auto_awesome_rounded,
                                  size: 15),
                              label: Text(
                                tr(
                                    'Gerar Tela com IA',
                                    'Generate Screen with AI',
                                    'Generar Pantalla con IA'),
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

            // Node Inspector Sidebar (When a node is selected)
            if (selectedNode != null)
              _isDiagramCollapsed
                  ? Expanded(
                      child: Container(
                        decoration: const BoxDecoration(
                          color: AppColors.backgroundSecondary,
                        ),
                        child: RepaintBoundary(
                          child: _buildNodeInspector(selectedNode, notifier),
                        ),
                      ),
                    )
                  : Container(
                      width: sidebarWidth,
                      decoration: const BoxDecoration(
                        color: AppColors.backgroundSecondary,
                        border: Border(
                          left: BorderSide(color: AppColors.borderSubtle),
                        ),
                      ),
                      child: RepaintBoundary(
                        child: _buildNodeInspector(selectedNode, notifier),
                      ),
                    ),
          ],
        );
      },
    );
  }

  Future<void> _showFullscreenCodeModal(BuildContext context, RouteNode node) {
    return AppStudioScreen.showFullscreenCodeModal(
      context,
      projectPath: widget.project.path,
      node: node,
    );
  }

  Widget _buildNodeInspector(RouteNode node, StudioNotifier notifier) {
    if (_lastSelectedNodeId != node.id) {
      _lastSelectedNodeId = node.id;
      _currentCode = null;
    }
    return RepaintBoundary(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Icon(node.icon, color: AppColors.primary, size: 16),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    node.title,
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                if (_isDiagramCollapsed) ...[
                  OutlinedButton.icon(
                    key: const ValueKey('inspector_show_diagram_button'),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: AppColors.primary),
                      backgroundColor:
                          AppColors.primary.withValues(alpha: 0.12),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    onPressed: () =>
                        setState(() => _isDiagramCollapsed = false),
                    icon: const Icon(Icons.arrow_right_rounded,
                        size: 14, color: AppColors.primary),
                    label: Text(
                      tr('▶ Mostrar Diagrama', '▶ Show Diagram',
                          '▶ Mostrar Diagrama'),
                      style: const TextStyle(
                        color: AppColors.primary,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                IconButton(
                  icon: const Icon(Icons.close_rounded, size: 16),
                  color: AppColors.textMuted,
                  onPressed: () => notifier.selectNode(null),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Segmented Switcher: [⚙️ Details] vs [💻 Code]
            _buildInspectorSwitcher(),
            const SizedBox(height: 14),

            // Inspector Tab Body
            Expanded(
              child: _buildInspectorBody(node, notifier),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInspectorBody(RouteNode node, StudioNotifier notifier) {
    switch (_inspectorTabIndex) {
      case 0:
        return _buildRouteDetailsContent(node, notifier);
      case 1:
      default:
        return _buildDartCodeContent(node);
    }
  }

  Widget _buildInspectorSwitcher() {
    final strings = ref.watch(appStringsProvider);
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.borderSubtle),
      ),
      child: Row(
        children: [
          Expanded(
            child: _buildSegmentButton(
              title: '⚙️ ${strings.routeDetailsTab}',
              isSelected: _inspectorTabIndex == 0,
              onTap: () => setState(() => _inspectorTabIndex = 0),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _buildSegmentButton(
              title: '💻 ${strings.viewCodeTab}',
              isSelected: _inspectorTabIndex == 1,
              onTap: () => setState(() => _inspectorTabIndex = 1),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSegmentButton({
    required String title,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.primary.withValues(alpha: 0.2)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: isSelected
                ? AppColors.primary.withValues(alpha: 0.5)
                : Colors.transparent,
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          title,
          style: TextStyle(
            color: isSelected ? AppColors.textPrimary : AppColors.textMuted,
            fontSize: 11,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }

  Widget _buildRouteDetailsContent(RouteNode node, StudioNotifier notifier) {
    if (_lastSelectedNodeId != node.id) {
      _lastSelectedNodeId = node.id;
      _currentCode = null;
    }

    return SingleChildScrollView(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Route Path
          Text(
            tr('Caminho da Rota GoRouter', 'GoRouter Route Path',
                'Ruta de GoRouter'),
            style: const TextStyle(
              color: AppColors.textMuted,
              fontSize: 10,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: AppColors.borderSubtle),
            ),
            child: Text(
              node.path,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: 'monospace',
                color: AppColors.secondary,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(height: 14),

          // File Path
          Text(
            tr('Arquivo de Código-Fonte', 'Source Code File',
                'Archivo de Código Fuente'),
            style: const TextStyle(
              color: AppColors.textMuted,
              fontSize: 10,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            node.filePath,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: 'monospace',
              color: AppColors.textSecondary,
              fontSize: 11,
            ),
          ),
          const SizedBox(height: 14),

          // Protection Badge
          Row(
            children: [
              Icon(
                node.isProtected ? Icons.lock_rounded : Icons.lock_open_rounded,
                size: 14,
                color:
                    node.isProtected ? AppColors.primary : AppColors.textMuted,
              ),
              const SizedBox(width: 6),
              Text(
                node.isProtected
                    ? tr('Protegida por Auth Guard', 'Protected by Auth Guard',
                        'Protegida por Auth Guard')
                    : tr('Rota Pública', 'Public Route', 'Ruta Pública'),
                style: TextStyle(
                  color: node.isProtected
                      ? AppColors.textPrimary
                      : AppColors.textMuted,
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(color: AppColors.borderSubtle, height: 1),
          const SizedBox(height: 16),

          // Interactive "Materiais & Componentes da Tela" Panel
          ScreenMaterialsBuilder(
            node: node,
            project: widget.project,
            currentCode: _currentCode ?? '',
            onCodeChanged: _onCodeViewerChanged,
            existingRoutes: ref.read(studioProvider).nodes,
          ),

          const SizedBox(height: 20),
          const Divider(color: AppColors.borderSubtle, height: 1),
          const SizedBox(height: 16),

          // Node Actions
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: AppColors.border),
                backgroundColor: AppColors.surface,
                padding: const EdgeInsets.symmetric(vertical: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              onPressed: _openVsCode,
              icon: const Icon(Icons.code_rounded, size: 14),
              label: Text(
                tr('Abrir Arquivo no VS Code', 'Open File in VS Code',
                    'Abrir Archivo en VS Code'),
                style:
                    const TextStyle(color: AppColors.textPrimary, fontSize: 11),
              ),
            ),
          ),
          const SizedBox(height: 8),
          if (node.id != 'root')
            SizedBox(
              width: double.infinity,
              child: TextButton.icon(
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.danger,
                ),
                onPressed: () => notifier.removeNode(node.id),
                icon: const Icon(Icons.delete_outline_rounded, size: 14),
                label: Text(
                    tr('Remover Rota do Grafo', 'Remove Route from Graph',
                        'Eliminar Ruta del Grafo'),
                    style: const TextStyle(fontSize: 11)),
              ),
            ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _buildDartCodeContent(RouteNode node) {
    return Column(
      children: [
        Expanded(
          child: EmbeddedCodeViewer(
            projectPath: widget.project.path,
            node: node,
            isExpanded: false,
            onToggleExpand: () => _showFullscreenCodeModal(context, node),
            onCodeChanged: _onCodeViewerChanged,
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            key: const ValueKey('open_fullscreen_modal_button'),
            style: OutlinedButton.styleFrom(
              side: const BorderSide(color: AppColors.border),
              backgroundColor: AppColors.surface,
              padding: const EdgeInsets.symmetric(vertical: 9),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onPressed: () => _showFullscreenCodeModal(context, node),
            icon: const Icon(
              Icons.fullscreen_rounded,
              size: 15,
              color: AppColors.secondary,
            ),
            label: Text(
              tr('Abrir em Modal de Tela Cheia', 'Open in Fullscreen Modal',
                  'Abrir en Modal de Pantalla Completa'),
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
