import 'dart:math' as math;
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/localization/language_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../ai/providers/ai_settings_provider.dart';
import '../../models/connected_device.dart';
import '../../models/flutter_run_mode.dart';
import '../../models/terminal_session.dart';
import '../../providers/android_debug_provider.dart';
import '../../providers/terminal_provider.dart';
import '../../services/diagnostic_code_fix_service.dart';
import '../../services/error_explainer_service.dart';
import '../../services/warning_hunter_service.dart';
import 'warning_hunter_card.dart';
import 'error_explainer_card.dart';
import '../../services/live_log_capture_service.dart';
import '../../services/native_crash_service.dart';
import 'live_log_summary_card.dart';
import '../../services/terminal_shell_service.dart';
import 'android_connection_troubleshooter_dialog.dart';

/// Compact toolbar controls rendered inside [AppStudioScreen] to detect
/// connected Android devices, launch real-time debug sessions, trigger
/// manual Hot Reload / Hot Restart, toggle the console panel, and stop runs.
class AndroidDebugToolbarControls extends ConsumerWidget {
  const AndroidDebugToolbarControls({
    super.key,
    required this.projectPath,
    this.isConsoleOpen = false,
    this.onToggleConsole,
  });

  final String projectPath;
  final bool isConsoleOpen;
  final VoidCallback? onToggleConsole;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(appLanguageProvider);
    final state = ref.watch(androidDebugProvider);
    final notifier = ref.read(androidDebugProvider.notifier);
    final shellCount = ref.watch(
      terminalProvider.select((s) => s.interactiveShellCount),
    );

    if (state.isActiveSession) {
      return _ActiveSessionControls(
        state: state,
        notifier: notifier,
        isConsoleOpen: isConsoleOpen,
        shellCount: shellCount,
        onToggleConsole: onToggleConsole,
      );
    }

    if (state.devices.isEmpty) {
      final isScanning = state.status == DeviceRunStatus.scanning;
      final diagnostic = state.lastDiagnostic;
      final hasDetectedIssue = diagnostic != null &&
          diagnostic.hasActionableIssue &&
          diagnostic.issueType != AndroidConnectionIssueType.noDeviceConnected;

      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _ToolbarActionPill(
            key: const ValueKey('android_scan_devices_button'),
            icon: isScanning ? Icons.sync_rounded : Icons.usb_rounded,
            label: isScanning
                ? tr('Buscando...', 'Searching...', 'Buscando...')
                : 'Android USB',
            tooltip: hasDetectedIssue
                ? tr(
                    '${diagnostic.title} (clique para diagnosticar e resolver)',
                    '${diagnostic.title} (click to diagnose and fix)',
                    '${diagnostic.title} (haz clic para diagnosticar y resolver)')
                : tr(
                    'Detectar aparelhos Android conectados via USB/ADB',
                    'Detect Android devices connected via USB/ADB',
                    'Detectar dispositivos Android conectados por USB/ADB'),
            accentColor: isScanning
                ? AppColors.secondary
                : hasDetectedIssue
                    ? AppColors.warning
                    : AppColors.textSecondary,
            textColor: isScanning
                ? AppColors.secondary
                : hasDetectedIssue
                    ? AppColors.warning
                    : AppColors.textPrimary,
            backgroundColor: hasDetectedIssue && !isScanning
                ? AppColors.warning.withValues(alpha: 0.12)
                : null,
            borderColor: isScanning
                ? AppColors.secondary.withValues(alpha: 0.5)
                : hasDetectedIssue
                    ? AppColors.warning.withValues(alpha: 0.5)
                    : null,
            onPressed: isScanning
                ? null
                : () async {
                    await notifier.scanDevices();
                    if (!context.mounted) return;
                    final updated = ref.read(androidDebugProvider);
                    if (updated.devices.isNotEmpty) {
                      AppToast.success(
                        context,
                        tr(
                            '${updated.devices.first.name} conectado e pronto!',
                            '${updated.devices.first.name} connected and ready!',
                            '¡${updated.devices.first.name} conectado y listo!'),
                      );
                    } else {
                      await AndroidConnectionTroubleshooterDialog.show(context);
                    }
                  },
          ),
          if (diagnostic != null && diagnostic.hasActionableIssue) ...[
            const SizedBox(width: 4),
            _ToolbarIconButton(
              key: const ValueKey('android_troubleshoot_button'),
              icon: hasDetectedIssue
                  ? Icons.warning_amber_rounded
                  : Icons.help_outline_rounded,
              tooltip: tr(
                  'Assistente de Conexão Android: ${diagnostic.title}',
                  'Android Connection Assistant: ${diagnostic.title}',
                  'Asistente de Conexión Android: ${diagnostic.title}'),
              color: hasDetectedIssue
                  ? AppColors.warning
                  : AppColors.textSecondary,
              backgroundColor: hasDetectedIssue
                  ? AppColors.warning.withValues(alpha: 0.12)
                  : null,
              borderColor: hasDetectedIssue
                  ? AppColors.warning.withValues(alpha: 0.45)
                  : null,
              onPressed: () =>
                  AndroidConnectionTroubleshooterDialog.show(context),
            ),
          ],
          const SizedBox(width: 4),
          _ConsoleToggleButton(
            isConsoleOpen: isConsoleOpen,
            hasError: state.status == DeviceRunStatus.error,
            shellCount: shellCount,
            onToggleConsole: onToggleConsole,
          ),
        ],
      );
    }

    final selected = state.selectedDevice ?? state.devices.first;
    final isScanning = state.status == DeviceRunStatus.scanning;
    final hasError = state.status == DeviceRunStatus.error;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _DeviceSelectorMenu(
          devices: state.devices,
          selected: selected,
          onSelected: notifier.selectDevice,
        ),
        const SizedBox(width: 4),
        _ToolbarIconButton(
          key: const ValueKey('android_refresh_devices_button'),
          icon: Icons.refresh_rounded,
          tooltip: tr(
              'Atualizar aparelhos Android conectados',
              'Refresh connected Android devices',
              'Actualizar dispositivos Android conectados'),
          color: isScanning ? AppColors.secondary : AppColors.textSecondary,
          onPressed: isScanning ? null : notifier.scanDevices,
        ),
        const SizedBox(width: 4),
        _RunModeSelector(
          mode: state.runMode,
          onSelected: notifier.selectRunMode,
        ),
        const SizedBox(width: 4),
        _ToolbarActionPill(
          key: const ValueKey('android_launch_button'),
          icon: Icons.play_arrow_rounded,
          label: '▶ ${selected.name}',
          tooltip: tr(
            'Lançar (${state.runMode.label}) no ${selected.displayLabel}',
            'Launch (${state.runMode.label}) on ${selected.displayLabel}',
            'Lanzar (${state.runMode.label}) en ${selected.displayLabel}',
          ),
          accentColor: AppColors.success,
          textColor: AppColors.success,
          backgroundColor: AppColors.success.withValues(alpha: 0.14),
          borderColor: AppColors.success.withValues(alpha: 0.55),
          maxLabelWidth: 115,
          onPressed: () => notifier.launchProject(projectPath),
        ),
        const SizedBox(width: 4),
        _LogcatToggleButton(
          state: state,
          notifier: notifier,
          projectPath: projectPath,
          onToggleConsole: onToggleConsole,
          isConsoleOpen: isConsoleOpen,
        ),
        if (hasError) ...[
          const SizedBox(width: 4),
          Tooltip(
            message: state.errorMessage ??
                tr('Erro ao executar no Android', 'Error running on Android',
                    'Error al ejecutar en Android'),
            child: InkWell(
              key: const ValueKey('android_error_badge'),
              onTap: onToggleConsole ?? notifier.dismissError,
              borderRadius: BorderRadius.circular(6),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.danger.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: AppColors.danger.withValues(alpha: 0.45),
                  ),
                ),
                child: const Icon(
                  Icons.error_outline_rounded,
                  size: 12,
                  color: AppColors.danger,
                ),
              ),
            ),
          ),
        ],
        const SizedBox(width: 4),
        _ToolbarIconButton(
          key: const ValueKey('android_screenshot_button'),
          icon: Icons.camera_alt_rounded,
          tooltip: tr(
              'Capturar tela do aparelho conectado',
              'Capture connected device screen',
              'Capturar pantalla del dispositivo conectado'),
          color: AppColors.primary,
          onPressed: () async {
            final res = await notifier.captureDeviceScreenshot(
              projectPath: state.projectPath,
            );
            if (!context.mounted) return;
            if (res.filePath == null) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    res.errorMessage ??
                        tr(
                            'Não foi possível capturar a tela.',
                            'Could not capture the screen.',
                            'No se pudo capturar la pantalla.'),
                  ),
                ),
              );
              return;
            }
            await showDialog<void>(
              context: context,
              builder: (ctx) => AlertDialog(
                backgroundColor: AppColors.surface,
                title: Text(
                  tr('Captura do Aparelho', 'Device Screenshot',
                      'Captura del Dispositivo'),
                  style: const TextStyle(
                      color: AppColors.textPrimary, fontSize: 15),
                ),
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: 360,
                        maxHeight: 520,
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.file(
                          File(res.filePath!),
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SelectableText(
                      res.filePath!,
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: Text(tr('Fechar', 'Close', 'Cerrar')),
                  ),
                ],
              ),
            );
          },
        ),
        const SizedBox(width: 4),
        _ConsoleToggleButton(
          isConsoleOpen: isConsoleOpen,
          hasError: hasError,
          shellCount: shellCount,
          onToggleConsole: onToggleConsole,
        ),
      ],
    );
  }
}

class _ActiveSessionControls extends StatelessWidget {
  const _ActiveSessionControls({
    required this.state,
    required this.notifier,
    required this.isConsoleOpen,
    required this.shellCount,
    required this.onToggleConsole,
  });

  final AndroidDebugState state;
  final AndroidDebugNotifier notifier;
  final bool isConsoleOpen;
  final int shellCount;
  final VoidCallback? onToggleConsole;

  @override
  Widget build(BuildContext context) {
    final deviceName = state.selectedDevice?.name ?? 'Android';
    final statusColor = switch (state.status) {
      DeviceRunStatus.launching => AppColors.warning,
      DeviceRunStatus.reloading => AppColors.secondary,
      _ => AppColors.success,
    };
    final modeLabel = state.runMode.label;
    final statusLabel = switch (state.status) {
      DeviceRunStatus.launching => tr(
          'Lançando $modeLabel • $deviceName',
          'Launching $modeLabel • $deviceName',
          'Lanzando $modeLabel • $deviceName',
        ),
      DeviceRunStatus.reloading => tr(
          'Reload... • $deviceName',
          'Reloading... • $deviceName',
          'Recargando... • $deviceName',
        ),
      _ => state.runMode == FlutterRunMode.debug
          ? tr('Ao Vivo • $deviceName', 'Live • $deviceName',
              'En Vivo • $deviceName')
          : tr(
              '$modeLabel • $deviceName',
              '$modeLabel • $deviceName',
              '$modeLabel • $deviceName',
            ),
    };
    final canTriggerReload = state.supportsHotReload &&
        state.activeAppId != null &&
        state.status == DeviceRunStatus.running;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          key: const ValueKey('android_running_badge'),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: statusColor.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: statusColor.withValues(alpha: 0.5)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: statusColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 5),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 135),
                child: Text(
                  statusLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: statusColor,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 4),
        _ToolbarIconButton(
          key: const ValueKey('android_hot_reload_button'),
          icon: Icons.bolt_rounded,
          tooltip: state.supportsHotReload
              ? tr(
                  'Hot Reload no aparelho conectado',
                  'Hot Reload on the connected device',
                  'Hot Reload en el dispositivo conectado')
              : tr(
                  'Hot Reload só existe no modo Debug (atual: ${state.runMode.label})',
                  'Hot Reload is only available in Debug mode (current: ${state.runMode.label})',
                  'Hot Reload solo está disponible en modo Debug (actual: ${state.runMode.label})',
                ),
          color: canTriggerReload ? AppColors.warning : AppColors.textMuted,
          backgroundColor: canTriggerReload
              ? AppColors.warning.withValues(alpha: 0.12)
              : null,
          borderColor: canTriggerReload
              ? AppColors.warning.withValues(alpha: 0.45)
              : null,
          onPressed: canTriggerReload
              ? () => notifier.hotReload(reason: 'manual')
              : null,
        ),
        const SizedBox(width: 4),
        _ToolbarIconButton(
          key: const ValueKey('android_hot_restart_button'),
          icon: Icons.restart_alt_rounded,
          tooltip: state.supportsHotReload
              ? tr(
                  'Hot Restart (reinicia estado do app)',
                  'Hot Restart (resets app state)',
                  'Hot Restart (reinicia el estado de la app)')
              : tr(
                  'Hot Restart só existe no modo Debug (atual: ${state.runMode.label})',
                  'Hot Restart is only available in Debug mode (current: ${state.runMode.label})',
                  'Hot Restart solo está disponible en modo Debug (actual: ${state.runMode.label})',
                ),
          color: canTriggerReload ? AppColors.secondary : AppColors.textMuted,
          onPressed: canTriggerReload ? notifier.hotRestart : null,
        ),
        const SizedBox(width: 4),
        _ToolbarIconButton(
          key: const ValueKey('android_screenshot_button'),
          icon: Icons.camera_alt_rounded,
          tooltip: tr(
              'Capturar tela do aparelho conectado',
              'Capture connected device screen',
              'Capturar pantalla del dispositivo conectado'),
          color: AppColors.primary,
          onPressed: () async {
            final res = await notifier.captureDeviceScreenshot(
              projectPath: state.projectPath,
            );
            if (!context.mounted) return;
            if (res.filePath == null) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    res.errorMessage ??
                        tr(
                            'Não foi possível capturar a tela.',
                            'Could not capture the screen.',
                            'No se pudo capturar la pantalla.'),
                  ),
                ),
              );
              return;
            }
            await showDialog<void>(
              context: context,
              builder: (ctx) => AlertDialog(
                backgroundColor: AppColors.surface,
                title: Text(
                  tr('Captura do Aparelho', 'Device Screenshot',
                      'Captura del Dispositivo'),
                  style: const TextStyle(
                      color: AppColors.textPrimary, fontSize: 15),
                ),
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: 360,
                        maxHeight: 520,
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.file(
                          File(res.filePath!),
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SelectableText(
                      res.filePath!,
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: Text(tr('Fechar', 'Close', 'Cerrar')),
                  ),
                ],
              ),
            );
          },
        ),
        const SizedBox(width: 4),
        _ConsoleToggleButton(
          isConsoleOpen: isConsoleOpen,
          hasError: state.status == DeviceRunStatus.error,
          shellCount: shellCount,
          onToggleConsole: onToggleConsole,
        ),
        const SizedBox(width: 4),
        _LogcatToggleButton(
          state: state,
          notifier: notifier,
          projectPath: state.projectPath,
          onToggleConsole: onToggleConsole,
          isConsoleOpen: isConsoleOpen,
        ),
        const SizedBox(width: 4),
        _ToolbarIconButton(
          key: const ValueKey('android_stop_button'),
          icon: Icons.stop_rounded,
          tooltip: tr(
              'Encerrar sessão no aparelho Android',
              'End session on the Android device',
              'Finalizar sesión en el dispositivo Android'),
          color: AppColors.danger,
          backgroundColor: AppColors.danger.withValues(alpha: 0.14),
          borderColor: AppColors.danger.withValues(alpha: 0.5),
          onPressed: notifier.stopSession,
        ),
      ],
    );
  }
}

/// Debug / Profile / Release selector for the next device launch.
class _RunModeSelector extends StatelessWidget {
  const _RunModeSelector({required this.mode, required this.onSelected});

  final FlutterRunMode mode;
  final ValueChanged<FlutterRunMode> onSelected;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tr(
        'Modo de execução: ${mode.label}. ${mode.description}',
        'Run mode: ${mode.label}. ${mode.description}',
        'Modo de ejecución: ${mode.label}. ${mode.description}',
      ),
      child: PopupMenuButton<FlutterRunMode>(
        key: const ValueKey('android_run_mode_selector'),
        color: AppColors.surfaceCard,
        initialValue: mode,
        onSelected: onSelected,
        itemBuilder: (context) => FlutterRunMode.values
            .map(
              (candidate) => PopupMenuItem<FlutterRunMode>(
                key: ValueKey('android_run_mode_${candidate.name}'),
                value: candidate,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      candidate == mode
                          ? Icons.radio_button_checked_rounded
                          : Icons.radio_button_unchecked_rounded,
                      size: 14,
                      color: candidate == mode
                          ? AppColors.success
                          : AppColors.textSecondary,
                    ),
                    const SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          candidate.label,
                          style: const TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          candidate.description,
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            )
            .toList(),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                switch (mode) {
                  FlutterRunMode.debug => Icons.bug_report_rounded,
                  FlutterRunMode.profile => Icons.speed_rounded,
                  FlutterRunMode.release => Icons.rocket_launch_rounded,
                },
                size: 11,
                color: AppColors.secondary,
              ),
              const SizedBox(width: 4),
              Text(
                mode.label,
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 9.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 2),
              const Icon(
                Icons.arrow_drop_down_rounded,
                size: 12,
                color: AppColors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Starts/stops the package-filtered `adb logcat` crash capture.
class _LogcatToggleButton extends StatelessWidget {
  const _LogcatToggleButton({
    required this.state,
    required this.notifier,
    required this.projectPath,
    required this.onToggleConsole,
    required this.isConsoleOpen,
  });

  final AndroidDebugState state;
  final AndroidDebugNotifier notifier;
  final String? projectPath;
  final VoidCallback? onToggleConsole;
  final bool isConsoleOpen;

  @override
  Widget build(BuildContext context) {
    final active = state.isLogcatActive;
    return _ToolbarIconButton(
      key: const ValueKey('android_logcat_button'),
      icon: active ? Icons.article_rounded : Icons.article_outlined,
      tooltip: active
          ? tr(
              'Parar captura de logcat (${state.logcatPackageId ?? ''})',
              'Stop logcat capture (${state.logcatPackageId ?? ''})',
              'Detener captura de logcat (${state.logcatPackageId ?? ''})',
            )
          : tr(
              'Capturar logcat do app (crashes da versão instalada, sem reinstalar)',
              'Capture app logcat (crashes from the installed build, no reinstall)',
              'Capturar logcat de la app (fallos de la versión instalada, sin reinstalar)',
            ),
      color: active ? AppColors.warning : AppColors.textSecondary,
      backgroundColor:
          active ? AppColors.warning.withValues(alpha: 0.14) : null,
      borderColor: active ? AppColors.warning.withValues(alpha: 0.55) : null,
      onPressed: () async {
        final started =
            await notifier.toggleLogcatCapture(projectPath: projectPath);
        if (started && !isConsoleOpen) {
          onToggleConsole?.call();
        }
      },
    );
  }
}

class _DeviceSelectorMenu extends StatelessWidget {
  const _DeviceSelectorMenu({
    required this.devices,
    required this.selected,
    required this.onSelected,
  });

  final List<ConnectedAndroidDevice> devices;
  final ConnectedAndroidDevice selected;
  final ValueChanged<ConnectedAndroidDevice> onSelected;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tr(
          'Selecionar aparelho Android (${selected.displayLabel})',
          'Select Android device (${selected.displayLabel})',
          'Seleccionar dispositivo Android (${selected.displayLabel})'),
      child: PopupMenuButton<ConnectedAndroidDevice>(
        key: const ValueKey('android_device_selector'),
        color: AppColors.surfaceCard,
        initialValue: selected,
        onSelected: onSelected,
        itemBuilder: (context) => devices
            .map(
              (device) => PopupMenuItem<ConnectedAndroidDevice>(
                value: device,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      device.isEmulator
                          ? Icons.phonelink_setup_rounded
                          : Icons.phone_android_rounded,
                      size: 14,
                      color: device.id == selected.id
                          ? AppColors.success
                          : AppColors.textSecondary,
                    ),
                    const SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          device.name,
                          style: const TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          tr(
                              '${device.id} • ${device.isEmulator ? "Emulador" : "USB Físico"} • ${device.sdk}',
                              '${device.id} • ${device.isEmulator ? "Emulator" : "Physical USB"} • ${device.sdk}',
                              '${device.id} • ${device.isEmulator ? "Emulador" : "USB Físico"} • ${device.sdk}'),
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            )
            .toList(),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                selected.isEmulator
                    ? Icons.phonelink_setup_rounded
                    : Icons.phone_android_rounded,
                size: 11,
                color: selected.isEmulator
                    ? AppColors.secondary
                    : AppColors.success,
              ),
              const SizedBox(width: 4),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 95),
                child: Text(
                  selected.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 2),
              const Icon(
                Icons.arrow_drop_down_rounded,
                size: 13,
                color: AppColors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ConsoleToggleButton extends StatelessWidget {
  const _ConsoleToggleButton({
    required this.isConsoleOpen,
    required this.hasError,
    required this.shellCount,
    required this.onToggleConsole,
  });

  final bool isConsoleOpen;
  final bool hasError;
  final int shellCount;
  final VoidCallback? onToggleConsole;

  @override
  Widget build(BuildContext context) {
    final accent = hasError
        ? AppColors.danger
        : isConsoleOpen || shellCount > 0
            ? AppColors.secondary
            : AppColors.textSecondary;
    final tooltip = isConsoleOpen
        ? tr(
            'Ocultar terminal persistente (sessões continuam ativas)',
            'Hide persistent terminal (sessions stay active)',
            'Ocultar terminal persistente (las sesiones siguen activas)')
        : tr(
            'Abrir terminal persistente / console Android',
            'Open persistent terminal / Android console',
            'Abrir terminal persistente / consola Android');

    if (shellCount > 0) {
      return _ToolbarActionPill(
        key: const ValueKey('android_logs_button'),
        icon: Icons.terminal_rounded,
        label: '$shellCount',
        tooltip: tooltip,
        accentColor: accent,
        textColor: accent,
        backgroundColor: isConsoleOpen
            ? AppColors.secondary.withValues(alpha: 0.14)
            : AppColors.surface,
        borderColor: isConsoleOpen
            ? AppColors.secondary.withValues(alpha: 0.55)
            : hasError
                ? AppColors.danger.withValues(alpha: 0.55)
                : null,
        onPressed: onToggleConsole,
      );
    }

    return _ToolbarIconButton(
      key: const ValueKey('android_logs_button'),
      icon: Icons.terminal_rounded,
      tooltip: tooltip,
      color: accent,
      backgroundColor: isConsoleOpen
          ? AppColors.secondary.withValues(alpha: 0.14)
          : AppColors.surface,
      borderColor: isConsoleOpen
          ? AppColors.secondary.withValues(alpha: 0.55)
          : hasError
              ? AppColors.danger.withValues(alpha: 0.55)
              : null,
      onPressed: onToggleConsole,
    );
  }
}

class _ToolbarActionPill extends StatelessWidget {
  const _ToolbarActionPill({
    super.key,
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.accentColor,
    required this.textColor,
    this.backgroundColor,
    this.borderColor,
    this.maxLabelWidth,
    this.onPressed,
  });

  final IconData icon;
  final String label;
  final String tooltip;
  final Color accentColor;
  final Color textColor;
  final Color? backgroundColor;
  final Color? borderColor;
  final double? maxLabelWidth;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final textWidget = Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: textColor,
        fontSize: 9.5,
        fontWeight: FontWeight.w600,
      ),
    );

    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: backgroundColor ?? AppColors.surface,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: borderColor ?? AppColors.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 12, color: accentColor),
              const SizedBox(width: 4),
              if (maxLabelWidth != null)
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxLabelWidth!),
                  child: textWidget,
                )
              else
                textWidget,
            ],
          ),
        ),
      ),
    );
  }
}

class _ToolbarIconButton extends StatelessWidget {
  const _ToolbarIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.color,
    this.backgroundColor,
    this.borderColor,
    this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final Color color;
  final Color? backgroundColor;
  final Color? borderColor;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          padding: const EdgeInsets.all(4.5),
          decoration: BoxDecoration(
            color: backgroundColor ?? AppColors.surface,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: borderColor ?? AppColors.border),
          ),
          child: Icon(icon, size: 13, color: color),
        ),
      ),
    );
  }
}

/// VS Code-style persistent bottom terminal & real-time Android debug console.
///
/// Stays alive across build failures, USB disconnects, and session stops, and
/// lets the user create, switch, restart, resize, and close additional shell tabs.
class AndroidDebugConsolePanel extends ConsumerStatefulWidget {
  const AndroidDebugConsolePanel({
    super.key,
    required this.onClose,
    this.projectPath,
  });

  final VoidCallback onClose;
  final String? projectPath;

  @override
  ConsumerState<AndroidDebugConsolePanel> createState() =>
      _AndroidDebugConsolePanelState();
}

class _AndroidDebugConsolePanelState
    extends ConsumerState<AndroidDebugConsolePanel> {
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _commandController = TextEditingController();
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  bool _showSearch = false;
  String _searchQuery = '';
  int _unseenLines = 0;
  final ValueNotifier<double?> _dragHeightNotifier =
      ValueNotifier<double?>(null);
  final ValueNotifier<bool> _isResizingNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<bool> _isHandleHoveredNotifier =
      ValueNotifier<bool>(false);
  late final FocusNode _commandFocusNode;
  int _historyCursor = -1;
  int _lastLineCount = 0;
  String _lastTabId = '';
  bool _isPinnedToBottom = true;
  bool _isApplyingShellPatch = false;
  Future<NativeCrashRisk?>? _nativeCrashRiskFuture;
  String _nativeCrashRiskProject = '';
  double? _dragStartGlobalY;
  double? _dragStartHeight;
  double? _savedHeightBeforeMaximize;
  DateTime? _lastHandleTapAt;

  @override
  void initState() {
    super.initState();
    _commandFocusNode = FocusNode(onKeyEvent: _handleCommandKeyEvent);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final dir = widget.projectPath;
      if (dir != null && dir.trim().isNotEmpty) {
        ref.read(terminalProvider.notifier).setProjectDirectory(dir);
      }
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _commandController.dispose();
    _searchController.dispose();
    _searchFocusNode.dispose();
    _commandFocusNode.dispose();
    _dragHeightNotifier.dispose();
    _isResizingNotifier.dispose();
    _isHandleHoveredNotifier.dispose();
    super.dispose();
  }

  void _restoreCommandFocus() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_showSearch) _commandFocusNode.requestFocus();
    });
  }

  KeyEventResult _handleCommandKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final ctrl = HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed;
    if (ctrl && event.logicalKey == LogicalKeyboardKey.keyF) {
      setState(() => _showSearch = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _searchFocusNode.requestFocus();
      });
      return KeyEventResult.handled;
    }
    if (ctrl && event.logicalKey == LogicalKeyboardKey.keyL) {
      final workspace = ref.read(terminalProvider);
      if (workspace.activeTab.isPinned) {
        ref.read(androidDebugProvider.notifier).clearLogs();
      } else {
        ref.read(terminalProvider.notifier).clearTab(workspace.activeTab.id);
      }
      return KeyEventResult.handled;
    }

    final isUp = event.logicalKey == LogicalKeyboardKey.arrowUp;
    final isDown = event.logicalKey == LogicalKeyboardKey.arrowDown;
    if (!isUp && !isDown) return KeyEventResult.ignored;

    final history = _activeCommandHistory();
    if (history.isEmpty) return KeyEventResult.ignored;

    if (isUp) {
      if (_historyCursor == -1) {
        _historyCursor = history.length - 1;
      } else if (_historyCursor > 0) {
        _historyCursor--;
      }
      _applyCommandText(history[_historyCursor]);
      return KeyEventResult.handled;
    }

    if (_historyCursor == -1) return KeyEventResult.ignored;
    if (_historyCursor < history.length - 1) {
      _historyCursor++;
      _applyCommandText(history[_historyCursor]);
    } else {
      _historyCursor = -1;
      _applyCommandText('');
    }
    return KeyEventResult.handled;
  }

  List<String> _activeCommandHistory() {
    final workspace = ref.read(terminalProvider);
    final active = workspace.activeTab;
    if (active.isInteractiveShell) return active.commandHistory;
    for (final tab in workspace.tabs) {
      if (tab.isInteractiveShell && tab.commandHistory.isNotEmpty) {
        return tab.commandHistory;
      }
    }
    return const [];
  }

  void _applyCommandText(String value) {
    _commandController.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
  }

  void _scheduleAutoScroll(int lineCount, String tabId) {
    final tabChanged = tabId != _lastTabId;
    if (!tabChanged && lineCount <= _lastLineCount) return;
    if (!tabChanged && !_isPinnedToBottom && _searchQuery.isEmpty) {
      _unseenLines += lineCount - _lastLineCount;
    }
    _lastTabId = tabId;
    _lastLineCount = lineCount;
    if (tabChanged) {
      _isPinnedToBottom = true;
      _unseenLines = 0;
    }
    if (!_isPinnedToBottom) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
    });
  }

  bool _handleTerminalScrollNotification(ScrollNotification notification) {
    if (notification is ScrollUpdateNotification) {
      final distanceFromBottom =
          notification.metrics.maxScrollExtent - notification.metrics.pixels;
      _isPinnedToBottom = distanceFromBottom <= 28.0;
      if (_isPinnedToBottom) _unseenLines = 0;
    } else if (notification is ScrollEndNotification) {
      final distanceFromBottom =
          notification.metrics.maxScrollExtent - notification.metrics.pixels;
      if (distanceFromBottom <= 20.0) {
        _isPinnedToBottom = true;
      }
    }
    return false;
  }

  double _computeMaxResponsiveHeight(double viewportHeight) {
    // Allow expanding up to ~78% of the window (VS Code style) while keeping
    // the titlebar and studio header comfortably visible.
    final byRatio = viewportHeight * 0.78;
    final byMargin = math.max(
      TerminalWorkspaceState.minPanelHeight,
      viewportHeight - 132.0,
    );
    return math.min(byRatio, byMargin).clamp(
          TerminalWorkspaceState.minPanelHeight,
          TerminalWorkspaceState.maxPanelHeight,
        );
  }

  void _toggleMaximizePanel(
    TerminalNotifier terminalNotifier,
    double currentEffectiveHeight,
    double maxResponsiveHeight,
  ) {
    final expandedTarget = (maxResponsiveHeight * 0.88)
        .clamp(
          TerminalWorkspaceState.minPanelHeight,
          maxResponsiveHeight,
        )
        .toDouble();
    final isCurrentlyExpanded =
        currentEffectiveHeight >= (expandedTarget - 16.0);
    if (isCurrentlyExpanded) {
      final restoreTarget = (_savedHeightBeforeMaximize ??
              TerminalWorkspaceState.defaultPanelHeight)
          .clamp(
            TerminalWorkspaceState.minPanelHeight,
            math.max(
              TerminalWorkspaceState.minPanelHeight,
              expandedTarget - 40.0,
            ),
          )
          .toDouble();
      _dragHeightNotifier.value = null;
      terminalNotifier.setPanelHeight(
        restoreTarget,
        maxHeight: maxResponsiveHeight,
      );
    } else {
      _savedHeightBeforeMaximize = currentEffectiveHeight;
      _dragHeightNotifier.value = null;
      terminalNotifier.setPanelHeight(
        expandedTarget,
        maxHeight: maxResponsiveHeight,
      );
    }
  }

  String _effectiveWorkingDirectory(TerminalWorkspaceState workspace) {
    final fromWidget = (widget.projectPath ?? '').trim();
    if (fromWidget.isNotEmpty) return fromWidget;
    final fromDebug = (ref.read(androidDebugProvider).projectPath ?? '').trim();
    if (fromDebug.isNotEmpty) return fromDebug;
    return workspace.activeTab.workingDirectory;
  }

  Future<void> _runInInteractiveShell(String cmd) async {
    final trimmed = cmd.trim();
    if (trimmed.isEmpty) return;

    final workspace = ref.read(terminalProvider);
    final terminalNotifier = ref.read(terminalProvider.notifier);

    String? targetShellId;
    for (final tab in workspace.tabs) {
      if (tab.isInteractiveShell) {
        targetShellId = tab.id;
        break;
      }
    }
    targetShellId ??= await terminalNotifier.createShellTerminal(
      workingDirectory: _effectiveWorkingDirectory(workspace),
      activate: true,
    );
    terminalNotifier.selectTab(targetShellId);
    await terminalNotifier.sendCommand(targetShellId, trimmed);
  }

  Future<void> _submitCommand(String raw) async {
    final cmd = raw.trim();
    if (cmd.isEmpty) return;

    _commandController.clear();
    _historyCursor = -1;
    _isPinnedToBottom = true;
    _unseenLines = 0;
    _restoreCommandFocus();

    final debugState = ref.read(androidDebugProvider);
    final debugNotifier = ref.read(androidDebugProvider.notifier);
    final workspace = ref.read(terminalProvider);
    final terminalNotifier = ref.read(terminalProvider.notifier);
    final activeTab = workspace.activeTab;

    if (activeTab.isPinned) {
      final lower = cmd.toLowerCase();
      if (debugState.isRunningOrReloading) {
        if (cmd == 'r') {
          await debugNotifier.hotReload(reason: 'terminal');
          return;
        }
        if (cmd == 'R') {
          await debugNotifier.hotRestart();
          return;
        }
        if (lower == 'q' || lower == 'quit') {
          await debugNotifier.stopSession();
          return;
        }
      }
      if (lower == 'cls' || lower == 'clear') {
        debugNotifier.clearLogs();
        return;
      }

      // Route shell commands typed in Debug Android into an active/new shell tab
      // so the terminal stays immediately interactive without dead ends.
      await _runInInteractiveShell(cmd);
      return;
    }

    await terminalNotifier.sendCommand(activeTab.id, cmd);
  }

  Widget _buildSearchBar() {
    return Focus(
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent &&
            event.logicalKey == LogicalKeyboardKey.escape) {
          setState(() {
            _showSearch = false;
            _searchQuery = '';
          });
          _searchController.clear();
          _restoreCommandFocus();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Container(
        height: 30,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: const BoxDecoration(
          color: AppColors.surface,
          border: Border(bottom: BorderSide(color: AppColors.borderSubtle)),
        ),
        child: Row(
          children: [
            const Icon(Icons.search_rounded,
                size: 13, color: AppColors.textMuted),
            const SizedBox(width: 6),
            Expanded(
              child: TextField(
                key: const ValueKey('terminal_search_input'),
                controller: _searchController,
                focusNode: _searchFocusNode,
                onChanged: (v) => setState(() => _searchQuery = v.trim()),
                onSubmitted: (_) => _restoreCommandFocus(),
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 11.5,
                  fontFamily: 'monospace',
                ),
                decoration: InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 5),
                  hintText: tr(
                      'Filtrar linhas do log... (Esc fecha)',
                      'Filter log lines... (Esc closes)',
                      'Filtrar líneas del registro... (Esc cierra)'),
                  hintStyle: const TextStyle(
                      color: AppColors.textMuted, fontSize: 10.5),
                ),
              ),
            ),
            if (_searchQuery.isNotEmpty)
              TextButton(
                onPressed: () {
                  _searchController.clear();
                  setState(() => _searchQuery = '');
                },
                child: Text(tr('Limpar', 'Clear', 'Limpiar'),
                    style: const TextStyle(fontSize: 10.5)),
              ),
            IconButton(
              onPressed: () {
                setState(() {
                  _showSearch = false;
                  _searchQuery = '';
                });
                _searchController.clear();
                _restoreCommandFocus();
              },
              icon: const Icon(Icons.close_rounded, size: 13),
              color: AppColors.textSecondary,
              tooltip: tr('Fechar busca', 'Close search', 'Cerrar búsqueda'),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
            ),
          ],
        ),
      ),
    );
  }

  /// Confirma com o usuário e aplica keep rules no proguard do projeto.
  /// Nunca escreve silenciosamente.
  Future<void> _confirmAndApplyKeepRules(
    BuildContext context,
    List<String> rules,
  ) async {
    final projectPath = (widget.projectPath ?? '').trim();
    if (projectPath.isEmpty || rules.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          tr('Aplicar correção?', 'Apply fix?', '¿Aplicar solución?'),
          style: const TextStyle(fontSize: 15),
        ),
        content: SizedBox(
          width: 520,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr(
                  'O FLRD vai adicionar estas linhas em '
                      'android/app/proguard-rules.pro (cria o arquivo se não '
                      'existir, sem duplicar o que já estiver lá):',
                  'FLRD will add these lines to '
                      'android/app/proguard-rules.pro (creating the file if '
                      'needed, without duplicating existing rules):',
                  'FLRD agregará estas líneas en '
                      'android/app/proguard-rules.pro (crea el archivo si no '
                      'existe, sin duplicar reglas existentes):',
                ),
                style: const TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  rules.join('\n'),
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(tr('Cancelar', 'Cancel', 'Cancelar')),
          ),
          FilledButton(
            key: const ValueKey('confirm_apply_keep_rules_button'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(
              tr('Aplicar correção', 'Apply fix', 'Aplicar solución'),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      final result = await applyKeepRulesToProject(
        projectPath: projectPath,
        rules: rules,
      );
      // Reavalia o risco preventivo depois da correção.
      _nativeCrashRiskFuture = null;
      if (mounted) setState(() {});
      if (!context.mounted) return;
      AppToast.success(
        context,
        result.changed
            ? tr(
                'Correção aplicada em android/app/proguard-rules.pro. '
                    'Gere um novo release e teste abrindo o app.',
                'Fix applied to android/app/proguard-rules.pro. '
                    'Build a new release and test by opening the app.',
                'Solución aplicada en android/app/proguard-rules.pro. '
                    'Genera un nuevo release y prueba abriendo la app.',
              )
            : tr(
                'As keep rules já estavam no proguard-rules.pro.',
                'The keep rules were already in proguard-rules.pro.',
                'Las keep rules ya estaban en proguard-rules.pro.',
              ),
      );
    } catch (e) {
      if (!context.mounted) return;
      AppToast.error(
        context,
        tr(
          'Não consegui escrever o proguard-rules.pro: $e',
          'Could not write proguard-rules.pro: $e',
          'No se pudo escribir proguard-rules.pro: $e',
        ),
      );
    }
  }

  /// Diagnóstico preventivo (cacheado por projeto): AdMob + minify sem
  /// keep rule do WorkManager = crash de release anunciado.
  Future<NativeCrashRisk?> _nativeCrashRisk() {
    final projectPath = (widget.projectPath ?? '').trim();
    if (_nativeCrashRiskFuture == null ||
        _nativeCrashRiskProject != projectPath) {
      _nativeCrashRiskProject = projectPath;
      _nativeCrashRiskFuture = checkProjectNativeCrashRisk(projectPath);
    }
    return _nativeCrashRiskFuture!;
  }

  Widget _buildNativeCrashRiskBanner(BuildContext context) {
    return FutureBuilder<NativeCrashRisk?>(
      future: _nativeCrashRisk(),
      builder: (context, snapshot) {
        final risk = snapshot.data;
        if (risk == null) return const SizedBox.shrink();
        return Container(
          key: const ValueKey('native_crash_risk_banner'),
          margin: const EdgeInsets.fromLTRB(8, 6, 8, 2),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: AppColors.warning.withValues(alpha: 0.10),
            border:
                Border.all(color: AppColors.warning.withValues(alpha: 0.45)),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.warning_amber_rounded,
                  size: 15, color: AppColors.warning),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  tr(
                    'Risco de crash em release: este projeto usa '
                        'google_mobile_ads com minify ligado, mas faltam as '
                        'keep rules do WorkManager. Sem elas, o app pode '
                        'fechar ao abrir na Play Store (em debug funciona).',
                    'Release crash risk: this project uses '
                        'google_mobile_ads with minify on, but the WorkManager '
                        'keep rules are missing. Without them, the app may '
                        'close on launch from the Play Store (debug works).',
                    'Riesgo de fallo en release: este proyecto usa '
                        'google_mobile_ads con minify activo, pero faltan las '
                        'keep rules de WorkManager. Sin ellas, la app puede '
                        'cerrarse al abrir desde Play Store (en debug funciona).',
                  ),
                  style: const TextStyle(fontSize: 11, height: 1.35),
                ),
              ),
              const SizedBox(width: 6),
              FilledButton.tonal(
                key: const ValueKey('native_crash_risk_apply_button'),
                onPressed: () =>
                    _confirmAndApplyKeepRules(context, risk.missingRules),
                child: Text(
                  tr('Aplicar correção', 'Apply fix', 'Aplicar solución'),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _showExplainDialog(
    BuildContext context,
    TerminalTabSession activeTab,
    AndroidDebugState debugState,
  ) async {
    final lines = activeTab.isPinned
        ? debugState.logs.map((e) => e.message).toList(growable: false)
        : activeTab.lines.map((l) => l.text).toList(growable: false);
    final recent = lines.skip(math.max(0, lines.length - 300)).toList();
    final explanation = const ErrorExplainerService().explain(recent);
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(tr('Explicar erro', 'Explain error', 'Explicar error'),
            style: const TextStyle(fontSize: 15)),
        content: SizedBox(
          width: 560,
          child: explanation == null
              ? Text(
                  tr(
                      'Nenhum padrão de erro conhecido nas últimas linhas do log. '
                          'Se houve falha, copie a saída e cole aqui no chat que eu analiso.',
                      'No known error pattern in the last log lines. '
                          'If something failed, copy the output and paste it here in the chat and I will analyze it.',
                      'No hay ningún patrón de error conocido en las últimas líneas del registro. '
                          'Si ocurrió un fallo, copia la salida y pégala aquí en el chat para analizarla.'),
                  style: const TextStyle(fontSize: 12),
                )
              : ErrorExplainerCard(
                  explanation: explanation,
                  onApplyFix: explanation.hasAutoFix
                      ? () => _confirmAndApplyKeepRules(
                          dialogContext, explanation.keepRules)
                      : null,
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(tr('Fechar', 'Close', 'Cerrar')),
          ),
        ],
      ),
    );
    _restoreCommandFocus();
  }

  Color _severityColor(String text, Color fallback) {
    final t = text.toLowerCase();
    if (t.contains('warning') || t.contains('warn:') || t.contains('⚠')) {
      return AppColors.warning;
    }
    if (t.contains('✓') || t.contains('built ') || t.contains('success')) {
      return AppColors.success;
    }
    return fallback;
  }

  Future<void> _copyActiveOutput(
    BuildContext context,
    TerminalTabSession activeTab,
    AndroidDebugState debugState,
  ) async {
    final buffer = StringBuffer();
    if (activeTab.isPinned) {
      for (final entry in debugState.logs) {
        buffer.writeln('[${entry.formattedTime}] ${entry.message}');
      }
    } else {
      for (final line in activeTab.lines) {
        buffer.writeln('[${line.formattedTime}] ${line.text}');
      }
    }
    final text = buffer.toString().trimRight();
    if (text.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: text));
    if (!context.mounted) return;
    AppToast.success(
      context,
      tr(
        'Saída do terminal "${activeTab.title}" copiada.',
        'Terminal "${activeTab.title}" output copied.',
        'Salida de la terminal "${activeTab.title}" copiada.',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(appLanguageProvider);
    final debugState = ref.watch(androidDebugProvider);
    final debugNotifier = ref.read(androidDebugProvider.notifier);
    final workspace = ref.watch(terminalProvider);
    final terminalNotifier = ref.read(terminalProvider.notifier);
    final shellService = ref.read(terminalShellServiceProvider);

    final activeTab = workspace.activeTab;
    final lineCount =
        activeTab.isPinned ? debugState.logs.length : activeTab.lines.length;
    _scheduleAutoScroll(lineCount, activeTab.id);

    final viewportHeight = MediaQuery.sizeOf(context).height;
    final maxResponsiveHeight = _computeMaxResponsiveHeight(viewportHeight);
    final baseHeight = workspace.panelHeight.clamp(
      TerminalWorkspaceState.minPanelHeight,
      maxResponsiveHeight,
    );
    final hasDiagnostic =
        (activeTab.isPinned && debugState.buildDiagnostic != null) ||
            (!activeTab.isPinned && activeTab.diagnostic != null);

    Widget buildPanelBody(double activeHeight) {
      final isExpanded = activeHeight >=
              ((maxResponsiveHeight * 0.88) - 16.0) &&
          maxResponsiveHeight > TerminalWorkspaceState.defaultPanelHeight + 40;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildResizeHandle(
            terminalNotifier: terminalNotifier,
            currentEffectiveHeight: activeHeight,
            maxResponsiveHeight: maxResponsiveHeight,
          ),
          _buildTabStripHeader(
            context: context,
            workspace: workspace,
            activeTab: activeTab,
            debugState: debugState,
            debugNotifier: debugNotifier,
            terminalNotifier: terminalNotifier,
            shellService: shellService,
            isExpanded: isExpanded,
            onToggleMaximize: () => _toggleMaximizePanel(
              terminalNotifier,
              _dragHeightNotifier.value ?? baseHeight,
              maxResponsiveHeight,
            ),
          ),
          if (_showSearch) _buildSearchBar(),
          if (activeTab.isPinned && debugState.buildDiagnostic != null)
            _buildDiagnosticAssistantCard(
              context: context,
              diagnostic: debugState.buildDiagnostic!,
              effectiveHeight: activeHeight,
              isApplyingBuildFix: debugState.isApplyingBuildFix,
              isScanningOrLaunching:
                  debugState.status == DeviceRunStatus.scanning ||
                      debugState.status == DeviceRunStatus.launching,
              fallbackLogLines: debugState.logs
                  .skip(math.max(0, debugState.logs.length - 40))
                  .map((entry) => entry.message)
                  .toList(growable: false),
              onDismiss: debugNotifier.dismissBuildDiagnostic,
              onGenerateAiDiagnosis: (apiKey) =>
                  debugNotifier.generateAiDiagnosisForCurrentDiagnostic(
                projectPath: widget.projectPath,
                apiKey: apiKey,
              ),
              onApplyPatches: (selectedPatches, relaunchAfterApply) =>
                  debugNotifier.applyDiagnosticPatches(
                projectPath: widget.projectPath,
                selectedPatches: selectedPatches,
                relaunchAfterApply: relaunchAfterApply,
              ),
              onRevertPatches: () => debugNotifier.revertLastDiagnosticPatches(
                projectPath: widget.projectPath,
              ),
              onApplyJdkFix: () =>
                  debugNotifier.applyCompatibleJdkAndRelaunch(),
              onApplyCmakeFix: () => debugNotifier.applyCmakeFixAndRelaunch(),
              onRescanAndRelaunch: () => debugNotifier.rescanAndRelaunch(
                projectPath: widget.projectPath,
              ),
              showRelaunchAfterPatchOption: true,
            )
          else if (activeTab.isPinned && debugState.errorMessage != null)
            _buildErrorBanner(
              debugState.errorMessage!,
              debugNotifier,
              logLines: debugState.logs
                  .skip(math.max(0, debugState.logs.length - 120))
                  .map((entry) => entry.message)
                  .toList(growable: false),
            ),
          // Captura ao vivo: resumão de warnings/erros enquanto o app roda.
          // Com diagnóstico/banner visível ele duplicaria a informação e
          // estouraria a altura fixa do painel.
          if (activeTab.isPinned &&
              debugState.buildDiagnostic == null &&
              debugState.errorMessage == null)
            Builder(builder: (context) {
              final capture = LiveLogCaptureService();
              for (final entry in debugState.logs) {
                capture.ingest(entry.message);
              }
              for (final issue in capture.summary) {
                capture.enrich(issue);
              }
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildNativeCrashRiskBanner(context),
                  LiveLogSummaryCard(
                    issues: capture.summary,
                    onExplain: (issue) {
                      final explanation = issue.explanation;
                      if (explanation == null) return;
                      showDialog<void>(
                        context: context,
                        builder: (dialogContext) => AlertDialog(
                          title: Text(
                              tr('Explicar erro', 'Explain error',
                                  'Explicar error'),
                              style: const TextStyle(fontSize: 15)),
                          content: SizedBox(
                            width: 560,
                            child: ErrorExplainerCard(
                              explanation: explanation,
                              onApplyFix: explanation.hasAutoFix
                                  ? () => _confirmAndApplyKeepRules(
                                      dialogContext, explanation.keepRules)
                                  : null,
                            ),
                          ),
                          actions: [
                            TextButton(
                              onPressed: () =>
                                  Navigator.of(dialogContext).pop(),
                              child: Text(tr('Fechar', 'Close', 'Cerrar')),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ],
              );
            }),
          if (!activeTab.isPinned &&
              activeTab.status == TerminalProcessStatus.exited &&
              activeTab.diagnostic == null)
            _buildShellExplainerOrBanner(activeTab, terminalNotifier),
          if (!activeTab.isPinned && activeTab.diagnostic != null)
            _buildDiagnosticAssistantCard(
              context: context,
              diagnostic: activeTab.diagnostic!,
              effectiveHeight: activeHeight,
              isApplyingBuildFix: _isApplyingShellPatch,
              isScanningOrLaunching: false,
              fallbackLogLines: activeTab.lines
                  .skip(math.max(0, activeTab.lines.length - 40))
                  .map((line) => line.text)
                  .toList(growable: false),
              onDismiss: () =>
                  terminalNotifier.dismissTabDiagnostic(activeTab.id),
              onGenerateAiDiagnosis: (apiKey) =>
                  terminalNotifier.generateAiDiagnosisForTab(
                activeTab.id,
                apiKey: apiKey,
              ),
              onApplyPatches: (selectedPatches, _) async {
                setState(() => _isApplyingShellPatch = true);
                try {
                  return await terminalNotifier.applyPatchesForTab(
                    activeTab.id,
                    selectedPatches: selectedPatches,
                  );
                } finally {
                  if (mounted) {
                    setState(() => _isApplyingShellPatch = false);
                  }
                }
              },
              onRevertPatches: () async {
                setState(() => _isApplyingShellPatch = true);
                try {
                  return await terminalNotifier.revertPatchesForTab(
                    activeTab.id,
                  );
                } finally {
                  if (mounted) {
                    setState(() => _isApplyingShellPatch = false);
                  }
                }
              },
              showRelaunchAfterPatchOption: false,
            ),
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: RepaintBoundary(
                    child: NotificationListener<ScrollNotification>(
                      onNotification: _handleTerminalScrollNotification,
                      child: SelectionArea(
                        child: activeTab.isPinned
                            ? _buildAndroidDebugLogList(
                                debugState,
                                workspace,
                                terminalNotifier,
                              )
                            : _buildShellLineList(activeTab),
                      ),
                    ),
                  ),
                ),
                if (!_isPinnedToBottom)
                  Positioned(
                    right: 12,
                    bottom: 8,
                    child: FilledButton.tonalIcon(
                      key: const ValueKey('terminal_scroll_bottom_button'),
                      onPressed: () {
                        setState(() {
                          _isPinnedToBottom = true;
                          _unseenLines = 0;
                        });
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (mounted && _scrollController.hasClients) {
                            _scrollController.jumpTo(
                              _scrollController.position.maxScrollExtent,
                            );
                          }
                        });
                        _restoreCommandFocus();
                      },
                      icon: const Icon(Icons.arrow_downward_rounded, size: 13),
                      label: Text(
                        _unseenLines > 0
                            ? tr(
                                '$_unseenLines nova(s) linha(s)',
                                '$_unseenLines new line(s)',
                                '$_unseenLines línea(s) nueva(s)')
                            : tr('Ir pro fim', 'Go to end', 'Ir al final'),
                        style: const TextStyle(fontSize: 10.5),
                      ),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        minimumSize: const Size(0, 26),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          _buildCommandInputBar(
            workspace: workspace,
            activeTab: activeTab,
            debugState: debugState,
          ),
        ],
      );
    }

    // Cache the heavy inner subtree during drag when no diagnostic card needs
    // live height clamping, so resizing tracks the cursor at 60/120 FPS with
    // zero tab/list/input widget rebuilds.
    final staticBody = hasDiagnostic ? null : buildPanelBody(baseHeight);

    return ValueListenableBuilder<double?>(
      valueListenable: _dragHeightNotifier,
      child: staticBody,
      builder: (context, dragHeight, cachedBody) {
        final effectiveHeight = (dragHeight ?? baseHeight).clamp(
          TerminalWorkspaceState.minPanelHeight,
          maxResponsiveHeight,
        );
        return Container(
          key: const ValueKey('android_debug_console_panel'),
          height: effectiveHeight,
          decoration: const BoxDecoration(
            color: AppColors.backgroundSecondary,
            border: Border(top: BorderSide(color: AppColors.border)),
          ),
          child: cachedBody ?? buildPanelBody(effectiveHeight),
        );
      },
    );
  }

  Widget _buildResizeHandle({
    required TerminalNotifier terminalNotifier,
    required double currentEffectiveHeight,
    required double maxResponsiveHeight,
  }) {
    void commitDragHeight() {
      final finalHeight = _dragHeightNotifier.value;
      _dragStartGlobalY = null;
      _dragStartHeight = null;
      _isResizingNotifier.value = false;
      if (finalHeight != null) {
        final clamped = finalHeight.clamp(
          TerminalWorkspaceState.minPanelHeight,
          maxResponsiveHeight,
        );
        terminalNotifier.setPanelHeight(
          clamped,
          maxHeight: maxResponsiveHeight,
        );
        _dragHeightNotifier.value = null;
      }
    }

    return MouseRegion(
      cursor: SystemMouseCursors.resizeRow,
      onEnter: (_) => _isHandleHoveredNotifier.value = true,
      onExit: (_) => _isHandleHoveredNotifier.value = false,
      child: GestureDetector(
        key: const ValueKey('terminal_resize_handle'),
        behavior: HitTestBehavior.opaque,
        dragStartBehavior: DragStartBehavior.down,
        onTap: () {
          final now = DateTime.now();
          if (_lastHandleTapAt != null &&
              now.difference(_lastHandleTapAt!) <
                  const Duration(milliseconds: 350)) {
            _lastHandleTapAt = null;
            final liveHeight = (_dragHeightNotifier.value ??
                    ref.read(terminalProvider).panelHeight)
                .clamp(
              TerminalWorkspaceState.minPanelHeight,
              maxResponsiveHeight,
            );
            _toggleMaximizePanel(
              terminalNotifier,
              liveHeight,
              maxResponsiveHeight,
            );
          } else {
            _lastHandleTapAt = now;
          }
        },
        onVerticalDragStart: (details) {
          // Anchor drag to absolute pointer Y + latest visible height so 1:1
          // tracking never loses deltas, ignores stale closures, and never
          // develops dead zones at top/bottom bounds.
          _lastHandleTapAt = null;
          _dragStartGlobalY = details.globalPosition.dy;
          final live = (_dragHeightNotifier.value ??
                  ref.read(terminalProvider).panelHeight)
              .clamp(
            TerminalWorkspaceState.minPanelHeight,
            maxResponsiveHeight,
          );
          _dragStartHeight = live;
          _dragHeightNotifier.value = live;
          _isResizingNotifier.value = true;
        },
        onVerticalDragUpdate: (details) {
          final startY = _dragStartGlobalY;
          final startH = _dragStartHeight;
          if (startY == null || startH == null) return;
          final rawNext = startH + (startY - details.globalPosition.dy);
          final clamped = rawNext.clamp(
            TerminalWorkspaceState.minPanelHeight,
            maxResponsiveHeight,
          );
          // Re-anchor immediately when hitting top/bottom edge so reversing
          // mouse direction starts resizing on the very first pixel (0 dead zone).
          if (rawNext != clamped) {
            _dragStartGlobalY = details.globalPosition.dy;
            _dragStartHeight = clamped;
          }
          _dragHeightNotifier.value = clamped;
        },
        onVerticalDragEnd: (_) => commitDragHeight(),
        onVerticalDragCancel: commitDragHeight,
        child: ListenableBuilder(
          listenable: Listenable.merge([
            _isResizingNotifier,
            _isHandleHoveredNotifier,
          ]),
          builder: (context, _) {
            final isResizing = _isResizingNotifier.value;
            final isHovered = _isHandleHoveredNotifier.value;
            final isActive = isResizing || isHovered;
            return Container(
              height: 10,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: isResizing
                    ? AppColors.primary.withValues(alpha: 0.16)
                    : isHovered
                        ? AppColors.primary.withValues(alpha: 0.08)
                        : AppColors.surface,
                border: Border(
                  top: BorderSide(
                    color: isActive ? AppColors.primary : Colors.transparent,
                    width: isResizing ? 1.5 : 1.0,
                  ),
                ),
              ),
              child: Container(
                width: isActive ? 54 : 36,
                height: isActive ? 3 : 2,
                decoration: BoxDecoration(
                  color: isActive ? AppColors.primary : AppColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildTabStripHeader({
    required BuildContext context,
    required TerminalWorkspaceState workspace,
    required TerminalTabSession activeTab,
    required AndroidDebugState debugState,
    required AndroidDebugNotifier debugNotifier,
    required TerminalNotifier terminalNotifier,
    required TerminalShellService shellService,
    required bool isExpanded,
    required VoidCallback onToggleMaximize,
  }) {
    final availableProfiles = shellService.availableProfiles();

    return Container(
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.borderSubtle)),
      ),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final tab in workspace.tabs) ...[
                    _TerminalTabChip(
                      tab: tab,
                      isSelected: tab.id == activeTab.id,
                      debugStatus: tab.isPinned ? debugState.status : null,
                      onTap: () {
                        terminalNotifier.selectTab(tab.id);
                        _restoreCommandFocus();
                      },
                      onClose: tab.isPinned
                          ? null
                          : () => terminalNotifier.closeTab(tab.id),
                    ),
                    const SizedBox(width: 4),
                  ],
                  Tooltip(
                    message: tr(
                        'Criar novo terminal interativo',
                        'Create new interactive terminal',
                        'Crear nueva terminal interactiva'),
                    child: InkWell(
                      key: const ValueKey('terminal_add_tab_button'),
                      onTap: () => terminalNotifier.createShellTerminal(
                        workingDirectory: _effectiveWorkingDirectory(workspace),
                      ),
                      borderRadius: BorderRadius.circular(5),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceCard,
                          borderRadius: BorderRadius.circular(5),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.add_rounded,
                              size: 14,
                              color: AppColors.textPrimary,
                            ),
                            const SizedBox(width: 2),
                            Text(
                              tr('Novo Terminal', 'New Terminal',
                                  'Nueva Terminal'),
                              style: const TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (availableProfiles.length > 1) ...[
                    const SizedBox(width: 2),
                    PopupMenuButton<TerminalShellProfile>(
                      key: const ValueKey('terminal_shell_menu_button'),
                      tooltip: tr(
                          'Escolher tipo de terminal (PowerShell / CMD)',
                          'Choose terminal type (PowerShell / CMD)',
                          'Elegir tipo de terminal (PowerShell / CMD)'),
                      padding: EdgeInsets.zero,
                      color: AppColors.surfaceCard,
                      onSelected: (profile) =>
                          terminalNotifier.createShellTerminal(
                        workingDirectory: _effectiveWorkingDirectory(workspace),
                        profile: profile,
                      ),
                      itemBuilder: (context) => [
                        for (final profile in availableProfiles)
                          PopupMenuItem(
                            value: profile,
                            height: 32,
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.terminal_rounded,
                                  size: 13,
                                  color: AppColors.secondary,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  tr(
                                      'Novo ${profile.label}',
                                      'New ${profile.label}',
                                      'Nuevo ${profile.label}'),
                                  style: const TextStyle(
                                    color: AppColors.textPrimary,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 3,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceCard,
                          borderRadius: BorderRadius.circular(5),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: const Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 14,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(width: 6),
          if (activeTab.isPinned && debugState.selectedDevice != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: AppColors.surfaceCard,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: AppColors.border),
              ),
              child: Text(
                debugState.selectedDevice!.displayLabel,
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 10,
                ),
              ),
            ),
            const SizedBox(width: 6),
          ],
          if (activeTab.isPinned && debugState.progressMessage != null) ...[
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 180),
              child: Text(
                debugState.progressMessage!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.warning,
                  fontSize: 10,
                ),
              ),
            ),
            const SizedBox(width: 6),
          ],
          if (activeTab.isPinned && debugState.vmServiceUri != null) ...[
            _UriCopyChip(
              label: 'VM Service',
              uri: debugState.vmServiceUri!,
            ),
            const SizedBox(width: 4),
          ],
          if (activeTab.isPinned && debugState.devToolsUri != null) ...[
            _UriCopyChip(
              label: 'DevTools',
              uri: debugState.devToolsUri!,
            ),
            const SizedBox(width: 4),
          ],
          if (activeTab.isInteractiveShell)
            IconButton(
              key: const ValueKey('terminal_restart_button'),
              onPressed: () =>
                  terminalNotifier.restartShellTerminal(activeTab.id),
              icon: const Icon(Icons.restart_alt_rounded, size: 15),
              color: AppColors.textSecondary,
              tooltip: tr(
                  'Reiniciar sessão deste terminal',
                  'Restart this terminal session',
                  'Reiniciar sesión de esta terminal'),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
            ),
          IconButton(
            key: const ValueKey('terminal_search_button'),
            onPressed: () {
              setState(() => _showSearch = !_showSearch);
              if (_showSearch) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) _searchFocusNode.requestFocus();
                });
              } else {
                _restoreCommandFocus();
              }
            },
            icon: const Icon(Icons.search_rounded, size: 14),
            color: _showSearch ? AppColors.primary : AppColors.textSecondary,
            tooltip: tr('Buscar no log (Ctrl+F)', 'Search the log (Ctrl+F)',
                'Buscar en el registro (Ctrl+F)'),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
          ),
          IconButton(
            key: const ValueKey('terminal_hunt_warnings_button'),
            onPressed: () => _runInInteractiveShell('flutter analyze'),
            icon: const Icon(Icons.pest_control_rounded, size: 14),
            color: AppColors.warning,
            tooltip: tr(
                'Caçar warnings (roda flutter analyze)',
                'Hunt warnings (runs flutter analyze)',
                'Buscar advertencias (ejecuta flutter analyze)'),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
          ),
          IconButton(
            key: const ValueKey('terminal_explain_error_button'),
            onPressed: () => _showExplainDialog(context, activeTab, debugState),
            icon: const Icon(Icons.lightbulb_outline_rounded, size: 14),
            color: AppColors.secondary,
            tooltip: tr(
                'Explicar erro do log atual',
                'Explain error in the current log',
                'Explicar error del registro actual'),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
          ),
          IconButton(
            key: const ValueKey('terminal_copy_output_button'),
            onPressed: () => _copyActiveOutput(context, activeTab, debugState),
            icon: const Icon(Icons.content_copy_rounded, size: 13.5),
            color: AppColors.textSecondary,
            tooltip: tr(
                'Copiar saída do terminal atual',
                'Copy current terminal output',
                'Copiar salida de la terminal actual'),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
          ),
          IconButton(
            key: const ValueKey('android_clear_logs_button'),
            onPressed: () {
              if (activeTab.isPinned) {
                debugNotifier.clearLogs();
              } else {
                terminalNotifier.clearTab(activeTab.id);
              }
            },
            icon: const Icon(Icons.delete_sweep_rounded, size: 15),
            color: AppColors.textSecondary,
            tooltip: tr(
                'Limpar saída deste terminal',
                'Clear this terminal output',
                'Limpiar salida de esta terminal'),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
          ),
          IconButton(
            key: const ValueKey('terminal_toggle_maximize_button'),
            onPressed: onToggleMaximize,
            icon: Icon(
              isExpanded
                  ? Icons.close_fullscreen_rounded
                  : Icons.open_in_full_rounded,
              size: 13.5,
            ),
            color: isExpanded ? AppColors.primary : AppColors.textSecondary,
            tooltip: isExpanded
                ? tr(
                    'Restaurar altura do terminal (ou duplo clique na borda)',
                    'Restore terminal height (or double-click the edge)',
                    'Restaurar altura de la terminal (o doble clic en el borde)')
                : tr(
                    'Expandir terminal (ou duplo clique na borda)',
                    'Expand terminal (or double-click the edge)',
                    'Expandir terminal (o doble clic en el borde)'),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
          ),
          IconButton(
            key: const ValueKey('android_close_console_button'),
            onPressed: widget.onClose,
            icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 17),
            color: AppColors.textSecondary,
            tooltip: tr(
                'Minimizar painel (terminais continuam ativos)',
                'Minimize panel (terminals stay active)',
                'Minimizar panel (las terminales siguen activas)'),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
          ),
        ],
      ),
    );
  }

  String _buildAiDiagnosticReport(
    AndroidBuildDiagnostic diagnostic,
    List<String> fallbackLogLines,
  ) {
    final buffer = StringBuffer();
    buffer.writeln(tr(
        '=== Relatório de Diagnóstico Android do FLRD ===',
        '=== FLRD Android Diagnostic Report ===',
        '=== Informe de Diagnóstico Android de FLRD ==='));
    buffer.writeln(tr('Título: ${diagnostic.title}',
        'Title: ${diagnostic.title}', 'Título: ${diagnostic.title}'));
    buffer.writeln(tr(
        'Tipo: ${diagnostic.issueType.name}',
        'Type: ${diagnostic.issueType.name}',
        'Tipo: ${diagnostic.issueType.name}'));
    buffer.writeln(
      tr(
        'Runtime crash: ${diagnostic.isRuntimeCrash ? "sim" : "não"}',
        'Runtime crash: ${diagnostic.isRuntimeCrash ? "yes" : "no"}',
        'Fallo en ejecución: ${diagnostic.isRuntimeCrash ? "sí" : "no"}',
      ),
    );
    if (diagnostic.affectedLocation != null &&
        diagnostic.affectedLocation!.trim().isNotEmpty) {
      buffer.writeln(tr(
          'Local afetado: ${diagnostic.affectedLocation}',
          'Affected location: ${diagnostic.affectedLocation}',
          'Ubicación afectada: ${diagnostic.affectedLocation}'));
    }
    if (diagnostic.crashSummary != null &&
        diagnostic.crashSummary!.trim().isNotEmpty) {
      buffer.writeln(tr(
          'Resumo do erro: ${diagnostic.crashSummary}',
          'Error summary: ${diagnostic.crashSummary}',
          'Resumen del error: ${diagnostic.crashSummary}'));
    }
    buffer.writeln();
    buffer.writeln(tr('Explicação:', 'Explanation:', 'Explicación:'));
    buffer.writeln(diagnostic.explanation);
    if (diagnostic.steps.isNotEmpty) {
      buffer.writeln();
      buffer.writeln(tr(
          'Passos recomendados:', 'Recommended steps:', 'Pasos recomendados:'));
      for (final step in diagnostic.steps) {
        buffer.writeln('- $step');
      }
    }
    final logLines = diagnostic.relevantLogLines.isNotEmpty
        ? diagnostic.relevantLogLines
        : fallbackLogLines;
    if (logLines.isNotEmpty) {
      buffer.writeln();
      buffer.writeln(
          tr('Logs relevantes:', 'Relevant logs:', 'Registros relevantes:'));
      for (final line in logLines) {
        buffer.writeln(line);
      }
    }
    if (diagnostic.aiFixSuggestion != null &&
        diagnostic.aiFixSuggestion!.trim().isNotEmpty) {
      buffer.writeln();
      buffer.writeln(tr('Solução sugerida pela IA:', 'AI-suggested solution:',
          'Solución sugerida por la IA:'));
      buffer.writeln(diagnostic.aiFixSuggestion);
    }
    if (diagnostic.suggestedPatches.isNotEmpty) {
      buffer.writeln();
      buffer.writeln(tr('Correções sugeridas nos arquivos:',
          'Suggested file fixes:', 'Correcciones sugeridas en los archivos:'));
      for (final patch in diagnostic.suggestedPatches) {
        buffer.writeln('- ${patch.relativePath}: ${patch.description}');
      }
    }
    return buffer.toString().trimRight();
  }

  Widget _buildDiagnosticAssistantCard({
    required BuildContext context,
    required AndroidBuildDiagnostic diagnostic,
    required double effectiveHeight,
    required bool isApplyingBuildFix,
    required bool isScanningOrLaunching,
    required List<String> fallbackLogLines,
    required VoidCallback onDismiss,
    required Future<String?> Function(String? apiKey) onGenerateAiDiagnosis,
    required Future<AppPatchApplyResult> Function(
      List<DiagnosticFilePatch> selectedPatches,
      bool relaunchAfterApply,
    )? onApplyPatches,
    required Future<bool> Function()? onRevertPatches,
    Future<bool> Function()? onApplyJdkFix,
    Future<bool> Function()? onApplyCmakeFix,
    Future<bool> Function()? onRescanAndRelaunch,
    bool showRelaunchAfterPatchOption = true,
  }) {
    final hasAiFix = diagnostic.aiFixSuggestion != null &&
        diagnostic.aiFixSuggestion!.trim().isNotEmpty;
    final desiredCap =
        hasAiFix ? 245.0 : (diagnostic.hasSuggestedPatches ? 220.0 : 175.0);
    final maxCardHeight =
        math.max(36.0, math.min(desiredCap, (effectiveHeight - 86.0) * 0.65));
    final accentColor =
        diagnostic.isRuntimeCrash ? AppColors.danger : AppColors.warning;

    return Container(
      key: const ValueKey('android_build_diagnostic_card'),
      decoration: BoxDecoration(
        color: accentColor.withValues(alpha: 0.08),
        border: Border(
          bottom: BorderSide(
            color: accentColor.withValues(alpha: 0.35),
          ),
        ),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxCardHeight),
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Icon(
                      diagnostic.isRuntimeCrash
                          ? Icons.bug_report_rounded
                          : Icons.auto_fix_high_rounded,
                      size: 14,
                      color: accentColor,
                    ),
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      diagnostic.title,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (diagnostic.isRuntimeCrash) ...[
                    const SizedBox(width: 6),
                    Container(
                      key: const ValueKey('android_runtime_crash_badge'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.danger.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(
                          color: AppColors.danger.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Text(
                        tr('Crash em Runtime', 'Runtime Crash',
                            'Fallo en Tiempo de Ejecución'),
                        style: const TextStyle(
                          color: AppColors.danger,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                  if (diagnostic.detectedJavaVersion != null ||
                      diagnostic.gradleVersion != null) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(
                          color: AppColors.warning.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Text(
                        [
                          if (diagnostic.detectedJavaVersion != null)
                            'Java ${diagnostic.detectedJavaVersion}',
                          if (diagnostic.gradleVersion != null)
                            'Gradle ${diagnostic.gradleVersion}',
                        ].join(' · '),
                        style: const TextStyle(
                          color: AppColors.warning,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(width: 6),
                  InkWell(
                    key: const ValueKey('android_build_diagnostic_close'),
                    onTap: onDismiss,
                    borderRadius: BorderRadius.circular(4),
                    child: const Padding(
                      padding: EdgeInsets.all(2),
                      child: Icon(
                        Icons.close_rounded,
                        size: 14,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
              if (diagnostic.affectedLocation != null &&
                  diagnostic.affectedLocation!.trim().isNotEmpty) ...[
                const SizedBox(height: 4),
                Container(
                  key: const ValueKey('android_diagnostic_location_badge'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.surface.withValues(alpha: 0.9),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(
                      color: accentColor.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.my_location_rounded,
                        size: 11,
                        color: accentColor,
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          tr(
                              'Onde: ${diagnostic.affectedLocation!}',
                              'Where: ${diagnostic.affectedLocation!}',
                              'Dónde: ${diagnostic.affectedLocation!}'),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.textPrimary,
                            fontFamily: 'monospace',
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (diagnostic.appliedFixSummary != null &&
                  diagnostic.appliedFixSummary!.trim().isNotEmpty) ...[
                const SizedBox(height: 4),
                Container(
                  key: const ValueKey('android_applied_fix_badge'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.success.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(
                      color: AppColors.success.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.check_circle_rounded,
                        size: 11,
                        color: AppColors.success,
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          diagnostic.appliedFixSummary!,
                          style: const TextStyle(
                            color: AppColors.success,
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (diagnostic.crashSummary != null &&
                  diagnostic.crashSummary!.trim().isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  diagnostic.crashSummary!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: accentColor,
                    fontFamily: 'monospace',
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const SizedBox(height: 5),
              Text(
                diagnostic.explanation,
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 11,
                  height: 1.35,
                ),
              ),
              if (diagnostic.steps.isNotEmpty) ...[
                const SizedBox(height: 4),
                for (final step in diagnostic.steps)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '• ',
                          style: TextStyle(
                            color: accentColor,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Expanded(
                          child: Text(
                            step,
                            style: const TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 10.5,
                              height: 1.3,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
              const SizedBox(height: 7),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (diagnostic.hasSuggestedPatches && onApplyPatches != null)
                    ElevatedButton.icon(
                      key: const ValueKey('android_apply_patches_button'),
                      onPressed: isApplyingBuildFix
                          ? null
                          : () => _showPatchPreviewAndApplyDialog(
                                context: context,
                                diagnostic: diagnostic,
                                onApplyPatches: onApplyPatches,
                                showRelaunchAfterPatchOption:
                                    showRelaunchAfterPatchOption,
                              ),
                      icon: Icon(
                        isApplyingBuildFix
                            ? Icons.hourglass_top_rounded
                            : Icons.build_circle_rounded,
                        size: 13,
                      ),
                      label: Text(
                        isApplyingBuildFix
                            ? tr('Aplicando Correções...', 'Applying Fixes...',
                                'Aplicando Correcciones...')
                            : tr(
                                'Ver & Aplicar Correções (${diagnostic.suggestedPatches.length})',
                                'View & Apply Fixes (${diagnostic.suggestedPatches.length})',
                                'Ver y Aplicar Correcciones (${diagnostic.suggestedPatches.length})'),
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.success,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        minimumSize: const Size(0, 28),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                  if (diagnostic.canRevertAppliedPatches &&
                      onRevertPatches != null)
                    OutlinedButton.icon(
                      key: const ValueKey('android_revert_patches_button'),
                      onPressed: isApplyingBuildFix
                          ? null
                          : () async {
                              final ok = await onRevertPatches();
                              if (!context.mounted) return;
                              if (ok) {
                                AppToast.success(
                                  context,
                                  tr(
                                      'Backup restaurado! Arquivos originais recuperados.',
                                      'Backup restored! Original files recovered.',
                                      '¡Respaldo restaurado! Archivos originales recuperados.'),
                                );
                              } else {
                                AppToast.error(
                                  context,
                                  tr(
                                      'Não foi possível restaurar o backup anterior.',
                                      'Could not restore the previous backup.',
                                      'No se pudo restaurar el respaldo anterior.'),
                                );
                              }
                            },
                      icon: const Icon(Icons.undo_rounded, size: 13),
                      label: Text(
                        tr('Reverter Backup', 'Revert Backup',
                            'Revertir Respaldo'),
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.warning,
                        side: BorderSide(
                          color: AppColors.warning.withValues(alpha: 0.5),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 6,
                        ),
                        minimumSize: const Size(0, 28),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                  if (diagnostic.canAutoApplyJdk && onApplyJdkFix != null)
                    ElevatedButton.icon(
                      key: const ValueKey('android_fix_jdk_button'),
                      onPressed: isApplyingBuildFix
                          ? null
                          : () async {
                              final ok = await onApplyJdkFix();
                              if (!context.mounted) return;
                              if (ok) {
                                AppToast.success(
                                  context,
                                  tr(
                                      'JDK ${diagnostic.compatibleJdk!.version} configurado no Flutter! Relançando app...',
                                      'JDK ${diagnostic.compatibleJdk!.version} configured in Flutter! Relaunching app...',
                                      '¡JDK ${diagnostic.compatibleJdk!.version} configurado en Flutter! Relanzando la app...'),
                                );
                              } else {
                                AppToast.error(
                                  context,
                                  tr(
                                      'Não foi possível aplicar --jdk-dir automaticamente.',
                                      'Could not apply --jdk-dir automatically.',
                                      'No se pudo aplicar --jdk-dir automáticamente.'),
                                );
                              }
                            },
                      icon: Icon(
                        isApplyingBuildFix
                            ? Icons.hourglass_top_rounded
                            : Icons.flash_on_rounded,
                        size: 13,
                      ),
                      label: Text(
                        isApplyingBuildFix
                            ? tr(
                                'Configurando JDK ${diagnostic.compatibleJdk!.majorVersion}...',
                                'Configuring JDK ${diagnostic.compatibleJdk!.majorVersion}...',
                                'Configurando JDK ${diagnostic.compatibleJdk!.majorVersion}...')
                            : tr(
                                'Aplicar JDK ${diagnostic.compatibleJdk!.majorVersion} no Flutter e Rodar',
                                'Apply JDK ${diagnostic.compatibleJdk!.majorVersion} in Flutter and Run',
                                'Aplicar JDK ${diagnostic.compatibleJdk!.majorVersion} en Flutter y Ejecutar'),
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.success,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        minimumSize: const Size(0, 28),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                  if (diagnostic.canAutoFixCmake && onApplyCmakeFix != null)
                    ElevatedButton.icon(
                      key: diagnostic.canFixCmakeHostToolchain
                          ? const ValueKey('android_fix_cmake_host_button')
                          : (diagnostic.issueType ==
                                  AndroidBuildIssueType
                                      .cmakeMsvcEnvironmentMissing
                              ? const ValueKey(
                                  'android_fix_cmake_msvc_env_button')
                              : const ValueKey(
                                  'android_fix_cmake_ninja_button')),
                      onPressed: isApplyingBuildFix
                          ? null
                          : () async {
                              final ok = await onApplyCmakeFix();
                              if (!context.mounted) return;
                              if (ok) {
                                AppToast.success(
                                  context,
                                  diagnostic.canFixCmakeHostToolchain
                                      ? tr(
                                          'CMake ajustado para MSVC/glslc e cache .cxx limpo! Relançando app...',
                                          'CMake adjusted for MSVC/glslc and .cxx cache cleared! Relaunching app...',
                                          '¡CMake ajustado para MSVC/glslc y caché .cxx limpiada! Relanzando la app...')
                                      : (diagnostic.issueType ==
                                              AndroidBuildIssueType
                                                  .cmakeMsvcEnvironmentMissing
                                          ? tr(
                                              'Gradle Daemon reiniciado com Windows SDK e cache .cxx limpo! Relançando...',
                                              'Gradle Daemon restarted with Windows SDK and .cxx cache cleared! Relaunching...',
                                              '¡Gradle Daemon reiniciado con Windows SDK y caché .cxx limpiada! Relanzando...')
                                          : tr(
                                              'Cache .cxx limpo! Relançando com Ninja e ambiente atualizados...',
                                              '.cxx cache cleared! Relaunching with updated Ninja and environment...',
                                              '¡Caché .cxx limpiada! Relanzando con Ninja y entorno actualizados...')),
                                );
                              } else {
                                AppToast.error(
                                  context,
                                  tr(
                                      'Não foi possível aplicar o ajuste CMake/.cxx automaticamente.',
                                      'Could not apply the CMake/.cxx adjustment automatically.',
                                      'No se pudo aplicar el ajuste de CMake/.cxx automáticamente.'),
                                );
                              }
                            },
                      icon: Icon(
                        isApplyingBuildFix
                            ? Icons.hourglass_top_rounded
                            : Icons.auto_fix_high_rounded,
                        size: 13,
                      ),
                      label: Text(
                        isApplyingBuildFix
                            ? tr(
                                'Aplicando ajuste CMake...',
                                'Applying CMake adjustment...',
                                'Aplicando ajuste de CMake...')
                            : (diagnostic.canFixCmakeHostToolchain
                                ? tr(
                                    'Aplicar Fix Host MSVC/Vulkan no CMake e Rodar',
                                    'Apply MSVC/Vulkan Host Fix in CMake and Run',
                                    'Aplicar corrección Host MSVC/Vulkan en CMake y Ejecutar',
                                  )
                                : (diagnostic.issueType ==
                                        AndroidBuildIssueType
                                            .cmakeMsvcEnvironmentMissing
                                    ? tr(
                                        'Reiniciar Gradle Daemon, Limpar .cxx e Rodar',
                                        'Restart Gradle Daemon, Clear .cxx and Run',
                                        'Reiniciar Gradle Daemon, Limpiar .cxx y Ejecutar')
                                    : tr(
                                        'Limpar Cache .cxx e Rodar com Ninja',
                                        'Clear .cxx Cache and Run with Ninja',
                                        'Limpiar Caché .cxx y Ejecutar con Ninja'))),
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.success,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        minimumSize: const Size(0, 28),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                  if (diagnostic.suggestedTerminalCommand != null) ...[
                    OutlinedButton.icon(
                      key: const ValueKey('android_run_fix_in_terminal_button'),
                      onPressed: () => _runInInteractiveShell(
                        diagnostic.suggestedTerminalCommand!,
                      ),
                      icon: const Icon(Icons.terminal_rounded, size: 13),
                      label: Text(
                        tr('Executar no Terminal', 'Run in Terminal',
                            'Ejecutar en la Terminal'),
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.secondary,
                        side: BorderSide(
                          color: AppColors.secondary.withValues(alpha: 0.45),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        minimumSize: const Size(0, 28),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                    OutlinedButton.icon(
                      key: const ValueKey('android_copy_fix_command_button'),
                      onPressed: () async {
                        await Clipboard.setData(
                          ClipboardData(
                            text: diagnostic.suggestedTerminalCommand!,
                          ),
                        );
                        if (!context.mounted) return;
                        AppToast.success(
                          context,
                          tr(
                              'Comando copiado: ${diagnostic.suggestedTerminalCommand}',
                              'Command copied: ${diagnostic.suggestedTerminalCommand}',
                              'Comando copiado: ${diagnostic.suggestedTerminalCommand}'),
                        );
                      },
                      icon: const Icon(Icons.copy_rounded, size: 12),
                      label: Text(
                        tr('Copiar Comando', 'Copy Command', 'Copiar Comando'),
                        style: const TextStyle(fontSize: 10.5),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.textPrimary,
                        side: const BorderSide(color: AppColors.border),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 6,
                        ),
                        minimumSize: const Size(0, 28),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                  ],
                  if (diagnostic.canRescanAndRelaunch &&
                      onRescanAndRelaunch != null)
                    ElevatedButton.icon(
                      key: const ValueKey('android_rescan_and_run_button'),
                      onPressed: (isScanningOrLaunching || isApplyingBuildFix)
                          ? null
                          : () async {
                              final ok = await onRescanAndRelaunch();
                              if (!context.mounted) return;
                              if (ok) {
                                AppToast.success(
                                  context,
                                  tr(
                                      'Dispositivo re-detectado! Relançando app...',
                                      'Device re-detected! Relaunching app...',
                                      '¡Dispositivo detectado de nuevo! Relanzando la app...'),
                                );
                              } else {
                                AppToast.error(
                                  context,
                                  tr(
                                      'Nenhum dispositivo Android detectado no ADB.',
                                      'No Android device detected in ADB.',
                                      'No se detectó ningún dispositivo Android en ADB.'),
                                );
                              }
                            },
                      icon: Icon(
                        isScanningOrLaunching
                            ? Icons.hourglass_top_rounded
                            : Icons.usb_rounded,
                        size: 13,
                      ),
                      label: Text(
                        isScanningOrLaunching
                            ? tr('Escaneando ADB...', 'Scanning ADB...',
                                'Escaneando ADB...')
                            : tr('Re-detectar & Rodar', 'Re-detect & Run',
                                'Redetectar y Ejecutar'),
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        minimumSize: const Size(0, 28),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                  ElevatedButton.icon(
                    key: const ValueKey('android_ai_diagnose_button'),
                    onPressed: diagnostic.isGeneratingAiFix
                        ? null
                        : () async {
                            final apiKey = ref.read(aiSettingsProvider).apiKey;
                            final suggestion = await onGenerateAiDiagnosis(
                              apiKey,
                            );
                            if (!context.mounted) return;
                            if (suggestion != null &&
                                suggestion.trim().isNotEmpty) {
                              AppToast.success(
                                context,
                                tr(
                                    'Diagnóstico e sugestão de correção gerados!',
                                    'Diagnosis and fix suggestion generated!',
                                    '¡Diagnóstico y sugerencia de corrección generados!'),
                              );
                            }
                          },
                    icon: Icon(
                      diagnostic.isGeneratingAiFix
                          ? Icons.hourglass_top_rounded
                          : Icons.auto_awesome_rounded,
                      size: 13,
                    ),
                    label: Text(
                      diagnostic.isGeneratingAiFix
                          ? tr('Analisando com IA...', 'Analyzing with AI...',
                              'Analizando con IA...')
                          : tr(
                              'Gerar Solução com IA',
                              'Generate Solution with AI',
                              'Generar Solución con IA'),
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.secondary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      minimumSize: const Size(0, 28),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                  OutlinedButton.icon(
                    key: const ValueKey('android_copy_ai_report_button'),
                    onPressed: () async {
                      final report = _buildAiDiagnosticReport(
                          diagnostic, fallbackLogLines);
                      await Clipboard.setData(ClipboardData(text: report));
                      if (!context.mounted) return;
                      AppToast.success(
                        context,
                        tr(
                            'Relatório completo copiado para colar na IA.',
                            'Full report copied to paste into the AI.',
                            'Informe completo copiado para pegarlo en la IA.'),
                      );
                    },
                    icon: const Icon(Icons.assignment_rounded, size: 12),
                    label: Text(
                      tr('Copiar Relatório p/ IA', 'Copy Report for AI',
                          'Copiar Informe para IA'),
                      style: const TextStyle(fontSize: 10.5),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.textPrimary,
                      side: const BorderSide(color: AppColors.border),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 6,
                      ),
                      minimumSize: const Size(0, 28),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                  if (diagnostic.externalHelpUrl != null)
                    OutlinedButton.icon(
                      key: const ValueKey('android_open_fix_help_url_button'),
                      onPressed: () async {
                        final uri = Uri.tryParse(diagnostic.externalHelpUrl!);
                        if (uri == null) return;
                        try {
                          await launchUrl(
                            uri,
                            mode: LaunchMode.externalApplication,
                          );
                        } catch (_) {}
                      },
                      icon: const Icon(Icons.open_in_new_rounded, size: 12),
                      label: Text(
                        tr('Baixar / Guia', 'Download / Guide',
                            'Descargar / Guía'),
                        style: const TextStyle(fontSize: 10.5),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.textSecondary,
                        side: const BorderSide(color: AppColors.border),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 6,
                        ),
                        minimumSize: const Size(0, 28),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                ],
              ),
              if (diagnostic.aiFixError != null &&
                  diagnostic.aiFixError!.trim().isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  tr(
                      'Falha na análise com IA: ${diagnostic.aiFixError!}',
                      'AI analysis failed: ${diagnostic.aiFixError!}',
                      'Error en el análisis con IA: ${diagnostic.aiFixError!}'),
                  style: const TextStyle(
                    color: AppColors.danger,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
              if (hasAiFix) ...[
                const SizedBox(height: 8),
                Container(
                  key: const ValueKey('android_ai_fix_box'),
                  width: double.infinity,
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: AppColors.surface.withValues(alpha: 0.95),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: AppColors.secondary.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.auto_awesome_rounded,
                            size: 12,
                            color: AppColors.secondary,
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              tr(
                                  'Análise & Solução Sugerida (IA)',
                                  'AI Analysis & Suggested Solution',
                                  'Análisis y Solución Sugerida (IA)'),
                              style: const TextStyle(
                                color: AppColors.secondary,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          InkWell(
                            key: const ValueKey('android_copy_ai_fix_button'),
                            onTap: () async {
                              await Clipboard.setData(
                                ClipboardData(
                                    text: diagnostic.aiFixSuggestion!),
                              );
                              if (!context.mounted) return;
                              AppToast.success(
                                context,
                                tr(
                                    'Solução da IA copiada!',
                                    'AI solution copied!',
                                    '¡Solución de la IA copiada!'),
                              );
                            },
                            borderRadius: BorderRadius.circular(4),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 2,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.copy_rounded,
                                    size: 11,
                                    color: AppColors.textSecondary,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    tr('Copiar Solução', 'Copy Solution',
                                        'Copiar Solución'),
                                    style: const TextStyle(
                                      color: AppColors.textSecondary,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      SelectableText(
                        diagnostic.aiFixSuggestion!,
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 10.8,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showPatchPreviewAndApplyDialog({
    required BuildContext context,
    required AndroidBuildDiagnostic diagnostic,
    required Future<AppPatchApplyResult> Function(
      List<DiagnosticFilePatch> selectedPatches,
      bool relaunchAfterApply,
    ) onApplyPatches,
    required bool showRelaunchAfterPatchOption,
  }) async {
    final patches = diagnostic.suggestedPatches;
    if (patches.isEmpty) return;

    final selectedFlags = List<bool>.filled(patches.length, true);
    var isSubmitting = false;

    Future<void> handleApply({
      required BuildContext dialogContext,
      required StateSetter setDialogState,
      required bool relaunch,
    }) async {
      final chosen = <DiagnosticFilePatch>[
        for (var i = 0; i < patches.length; i++)
          if (selectedFlags[i]) patches[i],
      ];
      if (chosen.isEmpty) return;
      setDialogState(() => isSubmitting = true);
      final result = await onApplyPatches(chosen, relaunch);
      if (dialogContext.mounted) {
        Navigator.of(dialogContext).pop();
      }
      if (!context.mounted) return;
      if (result.isSuccess) {
        final cxxInfo = result.clearedCxxCache
            ? tr(' + cache .cxx limpo', ' + .cxx cache cleared',
                ' + caché .cxx limpiada')
            : '';
        AppToast.success(
          context,
          tr(
              '${result.appliedCount} correção(ões) aplicada(s)$cxxInfo!',
              '${result.appliedCount} fix(es) applied$cxxInfo!',
              '¡${result.appliedCount} corrección(es) aplicada(s)$cxxInfo!'),
        );
      } else {
        AppToast.error(
          context,
          result.errorMessage ??
              tr(
                  'Nenhum patch pôde ser aplicado.',
                  'No patch could be applied.',
                  'No se pudo aplicar ningún parche.'),
        );
      }
    }

    await showDialog<void>(
      context: context,
      barrierDismissible: !isSubmitting,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            final selectedCount = selectedFlags.where((v) => v).length;
            return Dialog(
              key: const ValueKey('android_patch_preview_dialog'),
              backgroundColor: AppColors.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: const BorderSide(color: AppColors.borderHover),
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: 680,
                  maxHeight: 540,
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.auto_fix_high_rounded,
                            size: 18,
                            color: AppColors.success,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              tr(
                                'Preview & Aplicação Segura de Correções',
                                'Preview & Safe Application of Fixes',
                                'Vista Previa y Aplicación Segura de Soluciones',
                              ),
                              style: const TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: isSubmitting
                                ? null
                                : () => Navigator.of(dialogContext).pop(),
                            icon: const Icon(Icons.close_rounded, size: 18),
                            color: AppColors.textSecondary,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 28,
                              minHeight: 28,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppColors.backgroundSecondary,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Text(
                          tr(
                              'Antes de editar qualquer arquivo, o FLRD cria backup automático em .flrd/backups/patch_<timestamp>/ e limpa android/app/.cxx quando houver alteração C++/CMake.',
                              'Before editing any file, FLRD creates an automatic backup in .flrd/backups/patch_<timestamp>/ and clears android/app/.cxx when there are C++/CMake changes.',
                              'Antes de editar cualquier archivo, FLRD crea una copia de seguridad automática en .flrd/backups/patch_<timestamp>/ y limpia android/app/.cxx cuando hay cambios en C++/CMake.'),
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 11,
                            height: 1.35,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Expanded(
                        child: ListView.separated(
                          itemCount: patches.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 10),
                          itemBuilder: (_, i) {
                            final patch = patches[i];
                            return Material(
                              color: AppColors.surfaceCard,
                              clipBehavior: Clip.antiAlias,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                                side: BorderSide(
                                  color: selectedFlags[i]
                                      ? AppColors.success
                                          .withValues(alpha: 0.45)
                                      : AppColors.border,
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  CheckboxListTile(
                                    key: ValueKey('patch_preview_checkbox_$i'),
                                    dense: true,
                                    controlAffinity:
                                        ListTileControlAffinity.leading,
                                    activeColor: AppColors.success,
                                    value: selectedFlags[i],
                                    onChanged: isSubmitting
                                        ? null
                                        : (v) => setDialogState(
                                              () =>
                                                  selectedFlags[i] = v ?? false,
                                            ),
                                    title: Text(
                                      patch.relativePath,
                                      style: const TextStyle(
                                        color: AppColors.secondary,
                                        fontFamily: 'monospace',
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    subtitle: Text(
                                      patch.description,
                                      style: const TextStyle(
                                        color: AppColors.textSecondary,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ),
                                  if (patch.searchText.isNotEmpty)
                                    _PatchDiffSection(
                                      prefix: '-',
                                      code: patch.searchText,
                                      accentColor: AppColors.danger,
                                    ),
                                  _PatchDiffSection(
                                    prefix: '+',
                                    code: patch.replaceText,
                                    accentColor: AppColors.success,
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        alignment: WrapAlignment.end,
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          TextButton(
                            onPressed: isSubmitting
                                ? null
                                : () => Navigator.of(dialogContext).pop(),
                            child: Text(
                              tr('Cancelar', 'Cancel', 'Cancelar'),
                              style: const TextStyle(
                                  color: AppColors.textSecondary),
                            ),
                          ),
                          OutlinedButton.icon(
                            key: const ValueKey('confirm_apply_patches_button'),
                            onPressed: (isSubmitting || selectedCount == 0)
                                ? null
                                : () => handleApply(
                                      dialogContext: dialogContext,
                                      setDialogState: setDialogState,
                                      relaunch: false,
                                    ),
                            icon: Icon(
                              isSubmitting
                                  ? Icons.hourglass_top_rounded
                                  : Icons.check_rounded,
                              size: 14,
                            ),
                            label: Text(
                              isSubmitting
                                  ? tr('Aplicando...', 'Applying...',
                                      'Aplicando...')
                                  : tr(
                                      'Aplicar Correções ($selectedCount)',
                                      'Apply Fixes ($selectedCount)',
                                      'Aplicar Correcciones ($selectedCount)'),
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.textPrimary,
                              side: const BorderSide(color: AppColors.border),
                            ),
                          ),
                          if (showRelaunchAfterPatchOption)
                            ElevatedButton.icon(
                              key: const ValueKey(
                                'confirm_apply_and_run_patches_button',
                              ),
                              onPressed: (isSubmitting || selectedCount == 0)
                                  ? null
                                  : () => handleApply(
                                        dialogContext: dialogContext,
                                        setDialogState: setDialogState,
                                        relaunch: true,
                                      ),
                              icon: const Icon(
                                Icons.play_arrow_rounded,
                                size: 15,
                              ),
                              label: Text(tr(
                                  'Aplicar e Rodar no Celular',
                                  'Apply and Run on Phone',
                                  'Aplicar y Ejecutar en el Teléfono')),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.success,
                                foregroundColor: Colors.white,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildErrorBanner(
    String errorMessage,
    AndroidDebugNotifier notifier, {
    List<String> logLines = const [],
  }) {
    // Explicador de erros: se o log casa com um padrão conhecido, mostra o
    // card com tipo, onde está, causa provável e como corrigir (pt-BR).
    final explanation = const ErrorExplainerService().explain(
      logLines.isEmpty ? [errorMessage] : logLines,
    );
    if (explanation != null) {
      return ErrorExplainerCard(
        explanation: explanation,
        onDismiss: notifier.dismissError,
        onApplyFix: explanation.hasAutoFix
            ? () => _confirmAndApplyKeepRules(context, explanation.keepRules)
            : null,
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      color: AppColors.danger.withValues(alpha: 0.14),
      child: Row(
        children: [
          const Icon(
            Icons.warning_amber_rounded,
            size: 14,
            color: AppColors.danger,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              errorMessage,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.danger,
                fontSize: 11,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          InkWell(
            onTap: notifier.dismissError,
            child: const Icon(
              Icons.close_rounded,
              size: 13,
              color: AppColors.danger,
            ),
          ),
        ],
      ),
    );
  }

  /// Shell encerrado sem diagnóstico de IA: tenta o explicador local de
  /// erros sobre as últimas linhas; se nada casar, banner simples.
  Widget _buildShellExplainerOrBanner(
    TerminalTabSession tab,
    TerminalNotifier terminalNotifier,
  ) {
    final recentLines = tab.lines
        .skip(math.max(0, tab.lines.length - 300))
        .map((line) => line.text)
        .toList(growable: false);
    // Caçadora de warnings: se a saída tem warnings do analyze/log,
    // mostra o card com diff revisável antes do banner genérico.
    const hunter = WarningHunterService();
    if (hunter.parse(recentLines).isNotEmpty) {
      final projectPath = (widget.projectPath ?? '').trim().isNotEmpty
          ? widget.projectPath!.trim()
          : tab.workingDirectory;
      return FutureBuilder<WarningHuntResult>(
        future: hunter.hunt(projectPath: projectPath, logLines: recentLines),
        builder: (context, snapshot) {
          final result = snapshot.data;
          if (result == null || result.warnings.isEmpty) {
            return _buildExitedShellBanner(tab, terminalNotifier);
          }
          return WarningHunterCard(
            result: result,
            onApplyFixes: (fixes) =>
                hunter.applyFixes(projectPath: projectPath, fixes: fixes),
            onReanalyze: () => _runInInteractiveShell('flutter analyze'),
          );
        },
      );
    }
    final explanation = const ErrorExplainerService().explain(recentLines);
    if (explanation != null) {
      return ErrorExplainerCard(
        explanation: explanation,
        onApplyFix: explanation.hasAutoFix
            ? () => _confirmAndApplyKeepRules(context, explanation.keepRules)
            : null,
      );
    }
    return _buildExitedShellBanner(tab, terminalNotifier);
  }

  Widget _buildExitedShellBanner(
    TerminalTabSession tab,
    TerminalNotifier terminalNotifier,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      color: AppColors.warning.withValues(alpha: 0.12),
      child: Row(
        children: [
          const Icon(
            Icons.info_outline_rounded,
            size: 13,
            color: AppColors.warning,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              tr(
                  'Shell encerrado (código ${tab.exitCode ?? 0}). O terminal permanece aberto — envie um comando ou reinicie.',
                  'Shell exited (code ${tab.exitCode ?? 0}). The terminal stays open — send a command or restart.',
                  'Shell finalizado (código ${tab.exitCode ?? 0}). La terminal permanece abierta — envía un comando o reinicia.'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.warning,
                fontSize: 10.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          TextButton(
            onPressed: () => terminalNotifier.restartShellTerminal(tab.id),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              minimumSize: const Size(0, 22),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(
              tr('Reiniciar', 'Restart', 'Reiniciar'),
              style: const TextStyle(
                color: AppColors.secondary,
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAndroidDebugLogList(
    AndroidDebugState state,
    TerminalWorkspaceState workspace,
    TerminalNotifier terminalNotifier,
  ) {
    if (state.logs.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 6,
            children: [
              Text(
                tr(
                    'Terminal persistente pronto — execute no Android ou rode comandos abaixo.',
                    'Persistent terminal ready — run on Android or run commands below.',
                    'Terminal persistente lista — ejecuta en Android o corre comandos abajo.'),
                style:
                    const TextStyle(color: AppColors.textMuted, fontSize: 11),
              ),
              OutlinedButton.icon(
                onPressed: () => terminalNotifier.createShellTerminal(
                  workingDirectory: _effectiveWorkingDirectory(workspace),
                ),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: AppColors.border),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  minimumSize: const Size(0, 26),
                ),
                icon: const Icon(
                  Icons.terminal_rounded,
                  size: 12,
                  color: AppColors.secondary,
                ),
                label: Text(
                  tr('Abrir Terminal Shell', 'Open Shell Terminal',
                      'Abrir Terminal Shell'),
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 10.5,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final visibleLogs = _searchQuery.isEmpty
        ? state.logs
        : state.logs
            .where((e) =>
                e.message.toLowerCase().contains(_searchQuery.toLowerCase()))
            .toList(growable: false);
    if (visibleLogs.isEmpty) {
      return Center(
        child: Text(
          tr(
              'Nenhuma linha com "$_searchQuery".',
              'No lines matching "$_searchQuery".',
              'No hay líneas que coincidan con "$_searchQuery".'),
          style: const TextStyle(color: AppColors.textMuted, fontSize: 11),
        ),
      );
    }
    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      itemCount: visibleLogs.length,
      itemBuilder: (context, index) {
        final entry = visibleLogs[index];
        final isHeader = entry.isResolution &&
            (entry.message.startsWith('🔧') || entry.message.startsWith('══'));
        final msgColor = entry.isResolution
            ? (isHeader ? AppColors.success : const Color(0xFF6EE7B7))
            : entry.isError
                ? AppColors.danger
                : entry.isSystem
                    ? AppColors.secondary
                    : AppColors.textPrimary;

        return _TerminalOutputRow(
          timestamp: entry.formattedTime,
          text: entry.message,
          color: entry.isError
              ? msgColor
              : _severityColor(entry.message, msgColor),
          isBold: isHeader,
          isResolution: entry.isResolution,
        );
      },
    );
  }

  Widget _buildShellLineList(TerminalTabSession tab) {
    if (tab.lines.isEmpty) {
      return Center(
        child: Text(
          tr(
              'Terminal interativo pronto. Digite um comando abaixo.',
              'Interactive terminal ready. Type a command below.',
              'Terminal interactiva lista. Escribe un comando abajo.'),
          style: const TextStyle(color: AppColors.textMuted, fontSize: 11),
        ),
      );
    }

    final visibleLines = _searchQuery.isEmpty
        ? tab.lines
        : tab.lines
            .where((l) =>
                l.text.toLowerCase().contains(_searchQuery.toLowerCase()))
            .toList(growable: false);
    if (visibleLines.isEmpty) {
      return Center(
        child: Text(
          tr(
              'Nenhuma linha com "$_searchQuery".',
              'No lines matching "$_searchQuery".',
              'No hay líneas que coincidan con "$_searchQuery".'),
          style: const TextStyle(color: AppColors.textMuted, fontSize: 11),
        ),
      );
    }
    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      itemCount: visibleLines.length,
      itemBuilder: (context, index) {
        final line = visibleLines[index];
        final isHeader = line.isResolution &&
            (line.text.startsWith('🔧') || line.text.startsWith('══'));
        final color = line.isResolution
            ? (isHeader ? AppColors.success : const Color(0xFF6EE7B7))
            : line.isError
                ? AppColors.danger
                : line.isCommandEcho
                    ? AppColors.secondary
                    : line.isSystem
                        ? AppColors.textSecondary
                        : AppColors.textPrimary;

        return _TerminalOutputRow(
          timestamp: line.formattedTime,
          text: line.text,
          color: line.isError ? color : _severityColor(line.text, color),
          isBold: line.isCommandEcho || isHeader,
          isResolution: line.isResolution,
        );
      },
    );
  }

  Widget _buildCommandInputBar({
    required TerminalWorkspaceState workspace,
    required TerminalTabSession activeTab,
    required AndroidDebugState debugState,
  }) {
    final workDir = _effectiveWorkingDirectory(workspace);
    final dirLabel = activeTab.isPinned
        ? (debugState.isRunningOrReloading ? 'debug' : 'android')
        : (workDir.isNotEmpty ? p.basename(workDir) : 'shell');

    final hint = activeTab.isPinned
        ? (debugState.isRunningOrReloading
            ? tr(
                'r = Hot Reload · R = Hot Restart · q = Parar · ou comando CLI...',
                'r = Hot Reload · R = Hot Restart · q = Stop · or CLI command...',
                'r = Hot Reload · R = Hot Restart · q = Detener · o comando CLI...')
            : tr(
                'Digite um comando CLI (ex: flutter devices, adb devices, flutter doctor)...',
                'Type a CLI command (e.g. flutter devices, adb devices, flutter doctor)...',
                'Escribe un comando CLI (ej.: flutter devices, adb devices, flutter doctor)...'))
        : tr(
            'Digite um comando (${activeTab.profile.label}) — Enter para executar, ↑/↓ histórico',
            'Type a command (${activeTab.profile.label}) — Enter to run, ↑/↓ history',
            'Escribe un comando (${activeTab.profile.label}) — Enter para ejecutar, ↑/↓ historial');

    return Container(
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.borderSubtle)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              '$dirLabel >',
              style: const TextStyle(
                color: AppColors.secondary,
                fontSize: 10.5,
                fontFamily: 'monospace',
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              key: const ValueKey('terminal_command_input'),
              controller: _commandController,
              focusNode: _commandFocusNode,
              autofocus: true,
              onSubmitted: _submitCommand,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 11.5,
                fontFamily: 'monospace',
              ),
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 6),
                hintText: hint,
                hintStyle: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 10.5,
                ),
              ),
            ),
          ),
          IconButton(
            key: const ValueKey('terminal_send_command_button'),
            onPressed: () => _submitCommand(_commandController.text),
            icon: const Icon(Icons.keyboard_return_rounded, size: 14),
            color: AppColors.secondary,
            tooltip: tr('Executar comando', 'Run command', 'Ejecutar comando'),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
          ),
        ],
      ),
    );
  }
}

class _TerminalTabChip extends StatelessWidget {
  const _TerminalTabChip({
    required this.tab,
    required this.isSelected,
    this.debugStatus,
    required this.onTap,
    this.onClose,
  });

  final TerminalTabSession tab;
  final bool isSelected;
  final DeviceRunStatus? debugStatus;
  final VoidCallback onTap;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final Color statusColor;
    if (tab.isPinned) {
      statusColor = switch (debugStatus) {
        DeviceRunStatus.running => AppColors.success,
        DeviceRunStatus.launching => AppColors.warning,
        DeviceRunStatus.reloading => AppColors.secondary,
        DeviceRunStatus.error => AppColors.danger,
        _ => AppColors.textMuted,
      };
    } else {
      statusColor = switch (tab.status) {
        TerminalProcessStatus.running => tab.diagnostic != null
            ? (tab.diagnostic!.isRuntimeCrash
                ? AppColors.danger
                : AppColors.warning)
            : AppColors.success,
        TerminalProcessStatus.starting => AppColors.warning,
        TerminalProcessStatus.exited =>
          (tab.exitCode ?? 0) != 0 ? AppColors.danger : AppColors.textMuted,
        TerminalProcessStatus.idle => AppColors.textMuted,
      };
    }

    return Tooltip(
      message: tab.workingDirectory.isNotEmpty
          ? '${tab.title} • ${tab.workingDirectory}'
          : tab.title,
      child: InkWell(
        key: ValueKey('terminal_tab_${tab.id}'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(5),
        child: Container(
          padding: EdgeInsets.only(
            left: 8,
            right: onClose != null ? 4 : 8,
            top: 4,
            bottom: 4,
          ),
          decoration: BoxDecoration(
            color: isSelected
                ? AppColors.backgroundSecondary
                : AppColors.surfaceCard.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(5),
            border: Border.all(
              color: isSelected
                  ? AppColors.primary.withValues(alpha: 0.65)
                  : AppColors.borderSubtle,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: statusColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 5),
              Icon(
                tab.isPinned
                    ? Icons.phone_android_rounded
                    : Icons.terminal_rounded,
                size: 11.5,
                color: isSelected
                    ? AppColors.textPrimary
                    : AppColors.textSecondary,
              ),
              const SizedBox(width: 4),
              Text(
                tab.title,
                style: TextStyle(
                  color: isSelected
                      ? AppColors.textPrimary
                      : AppColors.textSecondary,
                  fontSize: 10.5,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
              if (onClose != null) ...[
                const SizedBox(width: 4),
                InkWell(
                  key: ValueKey('terminal_close_tab_${tab.id}'),
                  onTap: onClose,
                  borderRadius: BorderRadius.circular(3),
                  child: const Padding(
                    padding: EdgeInsets.all(2),
                    child: Icon(
                      Icons.close_rounded,
                      size: 11.5,
                      color: AppColors.textMuted,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _TerminalOutputRow extends StatelessWidget {
  const _TerminalOutputRow({
    required this.timestamp,
    required this.text,
    required this.color,
    this.isBold = false,
    this.isResolution = false,
  });

  final String timestamp;
  final String text;
  final Color color;
  final bool isBold;
  final bool isResolution;

  @override
  Widget build(BuildContext context) {
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '[$timestamp] ',
          style: TextStyle(
            color: isResolution
                ? AppColors.success.withValues(alpha: 0.72)
                : AppColors.textMuted,
            fontSize: 11,
            fontFamily: 'monospace',
          ),
        ),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontFamily: 'monospace',
              fontWeight: isBold ? FontWeight.w600 : FontWeight.w400,
              height: 1.32,
            ),
          ),
        ),
      ],
    );

    if (!isResolution) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 1),
        child: row,
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
      decoration: BoxDecoration(
        color: AppColors.success.withValues(alpha: 0.08),
        border: Border(
          left: BorderSide(
            color: AppColors.success.withValues(alpha: 0.7),
            width: 2,
          ),
        ),
      ),
      child: row,
    );
  }
}

class _PatchDiffSection extends StatelessWidget {
  const _PatchDiffSection({
    required this.prefix,
    required this.code,
    required this.accentColor,
  });

  final String prefix;
  final String code;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    final preview = code.split('\n').map((line) => '$prefix $line').join('\n');

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: accentColor.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: accentColor.withValues(alpha: 0.3)),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 110),
        child: SingleChildScrollView(
          child: SelectableText(
            preview,
            style: TextStyle(
              color: accentColor == AppColors.success
                  ? const Color(0xFF6EE7B7)
                  : const Color(0xFFFCA5A5),
              fontFamily: 'monospace',
              fontSize: 10.5,
              height: 1.35,
            ),
          ),
        ),
      ),
    );
  }
}

class _UriCopyChip extends StatelessWidget {
  const _UriCopyChip({
    required this.label,
    required this.uri,
  });

  final String label;
  final String uri;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tr(
          '$label: $uri (clique para copiar)',
          '$label: $uri (click to copy)',
          '$label: $uri (haz clic para copiar)'),
      child: InkWell(
        onTap: () async {
          await Clipboard.setData(ClipboardData(text: uri));
          if (!context.mounted) return;
          AppToast.success(
              context,
              tr('$label copiado: $uri', '$label copied: $uri',
                  '$label copiado: $uri'));
        },
        borderRadius: BorderRadius.circular(4),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(4),
            border: Border.all(
              color: AppColors.primary.withValues(alpha: 0.4),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.link_rounded,
                size: 11,
                color: AppColors.secondary,
              ),
              const SizedBox(width: 4),
              Text(
                label,
                style: const TextStyle(
                  color: AppColors.secondary,
                  fontSize: 9.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
