import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/localization/app_strings.dart';
import '../../wizard/models/project_config.dart';
import '../models/route_node.dart';

const _studioSentinel = Object();

class StudioState {
  final List<RouteNode> nodes;
  final String? selectedNodeId;
  final double zoomScale;

  const StudioState({
    required this.nodes,
    this.selectedNodeId,
    this.zoomScale = 1.0,
  });

  RouteNode? get selectedNode {
    if (selectedNodeId == null) return null;
    try {
      return nodes.firstWhere((n) => n.id == selectedNodeId);
    } catch (_) {
      return null;
    }
  }

  StudioState copyWith({
    List<RouteNode>? nodes,
    Object? selectedNodeId = _studioSentinel,
    double? zoomScale,
  }) {
    return StudioState(
      nodes: nodes ?? this.nodes,
      selectedNodeId: identical(selectedNodeId, _studioSentinel)
          ? this.selectedNodeId
          : selectedNodeId as String?,
      zoomScale: zoomScale ?? this.zoomScale,
    );
  }
}

class StudioNotifier extends StateNotifier<StudioState> {
  StudioNotifier()
      : super(
          StudioState(
            nodes: [
              RouteNode(
                id: 'root',
                path: '/',
                title: tr(
                  'Splash e AuthGuard',
                  'Splash & AuthGuard',
                  'Splash y AuthGuard',
                ),
                subtitle: tr(
                  'Redirecionamento automático via GoRouter',
                  'Automatic redirection via GoRouter',
                  'Redirección automática vía GoRouter',
                ),
                icon: Icons.alt_route_rounded,
                isProtected: false,
                position: const Offset(50, 220),
                filePath: 'lib/core/router/app_router.dart',
              ),
              RouteNode(
                id: 'login',
                path: '/auth/login',
                title: 'LoginScreen',
                subtitle: tr(
                  'Autenticação Supabase / BLoC',
                  'Supabase / BLoC Authentication',
                  'Autenticación Supabase / BLoC',
                ),
                icon: Icons.lock_outline_rounded,
                isProtected: false,
                position: const Offset(380, 80),
                filePath: 'lib/features/auth/presentation/login_screen.dart',
                parentRouteId: 'root',
              ),
              RouteNode(
                id: 'register',
                path: '/auth/register',
                title: 'RegisterScreen',
                subtitle: tr(
                  'Cadastro e onboarding de novos usuários',
                  'New user onboarding & sign-up',
                  'Registro e incorporación de nuevos usuarios',
                ),
                icon: Icons.person_add_alt_1_rounded,
                isProtected: false,
                position: const Offset(710, 80),
                filePath: 'lib/features/auth/presentation/register_screen.dart',
                parentRouteId: 'login',
              ),
              RouteNode(
                id: 'dashboard',
                path: '/dashboard',
                title: 'DashboardScreen',
                subtitle: tr(
                  'Navegação principal, métricas e estatísticas',
                  'Shell navigation, metrics & stats',
                  'Navegación principal, métricas y estadísticas',
                ),
                icon: Icons.space_dashboard_rounded,
                isProtected: true,
                position: const Offset(380, 360),
                filePath:
                    'lib/features/dashboard/presentation/dashboard_screen.dart',
                parentRouteId: 'root',
              ),
              RouteNode(
                id: 'explore',
                path: '/explore',
                title: 'ExploreScreen',
                subtitle: tr(
                  'Catálogo de projetos e feed da comunidade',
                  'Project catalog & community feed',
                  'Catálogo de proyectos y feed de la comunidad',
                ),
                icon: Icons.explore_rounded,
                isProtected: true,
                position: const Offset(710, 270),
                filePath:
                    'lib/features/explore/presentation/explore_screen.dart',
                parentRouteId: 'dashboard',
              ),
              RouteNode(
                id: 'profile',
                path: '/profile',
                title: 'ProfileScreen',
                subtitle: tr(
                  'Conta do usuário e permissões do dispositivo',
                  'User account & device permissions',
                  'Cuenta de usuario y permisos del dispositivo',
                ),
                icon: Icons.account_circle_rounded,
                isProtected: true,
                requiredPermissions: const [DevicePermission.camera],
                position: const Offset(710, 450),
                filePath:
                    'lib/features/profile/presentation/profile_screen.dart',
                parentRouteId: 'dashboard',
              ),
            ],
          ),
        );

  void selectNode(String? id) {
    state = state.copyWith(selectedNodeId: id);
  }

  void setNodes(List<RouteNode> nodes) {
    state = state.copyWith(
      nodes: nodes,
      selectedNodeId: nodes.isNotEmpty ? nodes.first.id : null,
    );
  }

  void addRouteNode({
    required String path,
    required String title,
    required String subtitle,
    required IconData icon,
    bool isProtected = true,
    bool isAIGenerated = false,
    List<DevicePermission> requiredPermissions = const [],
    required Offset position,
    required String filePath,
    String? parentRouteId,
    bool isCollapsed = false,
  }) {
    final newNode = RouteNode(
      id: title.toLowerCase().replaceAll(' ', '_'),
      path: path,
      title: title,
      subtitle: subtitle,
      icon: icon,
      isProtected: isProtected,
      isAIGenerated: isAIGenerated,
      requiredPermissions: requiredPermissions,
      position: position,
      filePath: filePath,
      parentRouteId: parentRouteId,
      isCollapsed: isCollapsed,
    );

    state = state.copyWith(
      nodes: [...state.nodes, newNode],
      selectedNodeId: newNode.id,
    );
  }

  void toggleNodeCollapse(String id) {
    state = state.copyWith(
      nodes: state.nodes.map((node) {
        if (node.id == id) {
          return node.copyWith(isCollapsed: !node.isCollapsed);
        }
        return node;
      }).toList(),
    );
  }

  void setAllNodesCollapsed(bool collapsed) {
    state = state.copyWith(
      nodes: state.nodes.map((node) {
        return node.copyWith(isCollapsed: collapsed);
      }).toList(),
    );
  }

  void updateNodePosition(String id, Offset newPosition) {
    state = state.copyWith(
      nodes: state.nodes.map((node) {
        if (node.id == id) {
          return node.copyWith(position: newPosition);
        }
        return node;
      }).toList(),
    );
  }

  void removeNode(String id) {
    state = state.copyWith(
      nodes: state.nodes.where((n) => n.id != id).toList(),
      selectedNodeId: state.selectedNodeId == id ? null : state.selectedNodeId,
    );
  }
}

final studioProvider =
    StateNotifierProvider<StudioNotifier, StudioState>((ref) {
  return StudioNotifier();
});
