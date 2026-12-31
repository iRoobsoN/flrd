import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../../../core/localization/app_strings.dart';
import '../../../../core/localization/language_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../studio/presentation/app_studio_screen.dart';
import '../../../studio/providers/studio_provider.dart';
import '../../providers/projects_provider.dart';
import '../../services/project_analyzer_service.dart';

/// Obsidian Glass dialog for analyzing and importing an existing Flutter project.
class ImportProjectDialog extends ConsumerStatefulWidget {
  const ImportProjectDialog({super.key});

  /// Displays the [ImportProjectDialog].
  static Future<void> show(BuildContext context) {
    return showDialog(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.65),
      builder: (_) => const ImportProjectDialog(),
    );
  }

  @override
  ConsumerState<ImportProjectDialog> createState() =>
      _ImportProjectDialogState();
}

class _ImportProjectDialogState extends ConsumerState<ImportProjectDialog> {
  final TextEditingController _pathController = TextEditingController();
  bool _isLoading = false;
  String? _errorMessage;

  @override
  void dispose() {
    _pathController.dispose();
    super.dispose();
  }

  Future<void> _pickFolder() async {
    if (kIsWeb) {
      AppToast.info(
        context,
        tr(
          'A seleção de pastas do sistema está disponível no aplicativo para computador.',
          'System folder selection is available in the Desktop app.',
          'La selección de carpetas del sistema está disponible en la aplicación de escritorio.',
        ),
      );
      return;
    }

    try {
      final selectedDirectory = await FilePicker.platform.getDirectoryPath(
        dialogTitle: tr(
          'Selecione o diretório do projeto Flutter',
          'Select the Flutter project directory',
          'Selecciona el directorio del proyecto Flutter',
        ),
      );
      if (selectedDirectory != null && selectedDirectory.isNotEmpty) {
        setState(() {
          _pathController.text = selectedDirectory.replaceAll('\\', '/');
          _errorMessage = null;
        });
      }
    } catch (_) {}
  }

  String _sanitizePath(String rawPath) {
    var cleaned = rawPath.trim();
    if ((cleaned.startsWith('"') && cleaned.endsWith('"')) ||
        (cleaned.startsWith("'") && cleaned.endsWith("'"))) {
      cleaned = cleaned.substring(1, cleaned.length - 1).trim();
    }
    return p.normalize(cleaned);
  }

  Future<void> _importProject() async {
    var path = _sanitizePath(_pathController.text);
    if (path.isEmpty) {
      setState(() {
        _errorMessage = tr(
          'Por favor, informe o caminho do projeto Flutter.',
          'Please enter the Flutter project path.',
          'Por favor, ingresa la ruta del proyecto Flutter.',
        );
      });
      return;
    }

    if (!kIsWeb) {
      if (FileSystemEntity.isFileSync(path)) {
        if (p.basename(path).toLowerCase() == 'pubspec.yaml') {
          path = p.dirname(path);
          _pathController.text = path.replaceAll('\\', '/');
        } else {
          setState(() {
            _errorMessage = tr(
              'O caminho especificado aponta para um arquivo. Selecione a pasta raiz do projeto.',
              'The specified path points to a file. Select the project root folder.',
              'La ruta especificada apunta a un archivo. Selecciona la carpeta raíz del proyecto.',
            );
          });
          return;
        }
      }

      final dir = Directory(path);
      if (!dir.existsSync()) {
        setState(() {
          _errorMessage = tr(
            'O diretório informado não foi encontrado: "$path"',
            'The specified directory was not found: "$path"',
            'No se encontró el directorio especificado: "$path"',
          );
        });
        return;
      }

      final pubspec = File(p.join(path, 'pubspec.yaml'));
      if (!pubspec.existsSync()) {
        setState(() {
          _errorMessage = tr(
            'Nenhum pubspec.yaml encontrado em "$path". Certifique-se de selecionar a raiz de um projeto Flutter válido.',
            'No pubspec.yaml found in "$path". Make sure you select the root of a valid Flutter project.',
            'No se encontró pubspec.yaml en "$path". Asegúrate de seleccionar la raíz de un proyecto Flutter válido.',
          );
        });
        return;
      }
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final result = await ProjectAnalyzerService.analyzeProject(path);

      if (!mounted) return;

      // Register the project in ProjectsNotifier
      ref.read(projectsProvider.notifier).registerProject(result.project);

      // Load extracted route nodes into StudioNotifier
      ref.read(studioProvider.notifier).setNodes(result.routeNodes);

      // Dismiss dialog
      Navigator.of(context).pop();

      // Navigate directly to AppStudioScreen
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => AppStudioScreen(project: result.project),
        ),
      );

      // Show success feedback
      AppToast.success(
        context,
        tr(
          'Projeto importado com sucesso! ${result.routeNodes.length} rotas mapeadas.',
          'Project imported successfully! ${result.routeNodes.length} routes mapped.',
          '¡Proyecto importado con éxito! ${result.routeNodes.length} rutas mapeadas.',
        ),
        duration: const Duration(seconds: 4),
      );
    } catch (e) {
      if (!mounted) return;
      final cleanMessage = e.toString().replaceFirst('Exception: ', '');
      setState(() {
        _isLoading = false;
        _errorMessage = cleanMessage;
      });

      AppToast.error(
        context,
        tr(
          'Erro ao importar projeto: $cleanMessage',
          'Error importing project: $cleanMessage',
          'Error al importar el proyecto: $cleanMessage',
        ),
        duration: const Duration(seconds: 4),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(appLanguageProvider);
    return AlertDialog(
      backgroundColor: AppColors.backgroundSecondary,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.border),
      ),
      titlePadding: const EdgeInsets.fromLTRB(24, 20, 20, 0),
      contentPadding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
      actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(
              Icons.folder_open_rounded,
              color: AppColors.primary,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr(
                    'Importar Projeto Existente',
                    'Import Existing Project',
                    'Importar Proyecto Existente',
                  ),
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  tr(
                    'Engenharia reversa de arquitetura, rotas e dependências',
                    'Reverse engineering of architecture, routes, and dependencies',
                    'Ingeniería inversa de arquitectura, rutas y dependencias',
                  ),
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(
              Icons.close_rounded,
              size: 20,
              color: AppColors.textMuted,
            ),
            splashRadius: 18,
            onPressed: _isLoading ? null : () => Navigator.of(context).pop(),
          ),
        ],
      ),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Info description box
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.surfaceCard,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppColors.borderSubtle),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.auto_awesome_rounded,
                      size: 16,
                      color: AppColors.secondary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        tr(
                          'Selecione a pasta raiz do projeto Flutter (contendo pubspec.yaml). O FLRD analisará a arquitetura e extrairá o mapa de rotas interativo no Studio.',
                          'Select the Flutter project root folder (containing pubspec.yaml). FLRD will analyze the architecture and extract the interactive route map in Studio.',
                          'Selecciona la carpeta raíz del proyecto Flutter (que contenga pubspec.yaml). FLRD analizará la arquitectura y extraerá el mapa interactivo de rutas en Studio.',
                        ),
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 11,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              Text(
                tr('Caminho do Projeto', 'Project Path', 'Ruta del Proyecto'),
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),

              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _pathController,
                      enabled: !_isLoading,
                      onSubmitted: _isLoading ? null : (_) => _importProject(),
                      onChanged: (val) {
                        if (_errorMessage != null) {
                          setState(() => _errorMessage = null);
                        }
                      },
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12,
                        color: AppColors.secondary,
                      ),
                      decoration: InputDecoration(
                        hintText: tr(
                          'C:/Projects/meu_app',
                          'C:/Projects/my_app',
                          'C:/Projects/mi_app',
                        ),
                        hintStyle: const TextStyle(color: AppColors.textMuted),
                        filled: true,
                        fillColor: AppColors.surfaceCard,
                        prefixIcon: const Icon(
                          Icons.folder_outlined,
                          size: 18,
                          color: AppColors.textMuted,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: const BorderSide(color: AppColors.border),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: const BorderSide(color: AppColors.border),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide:
                              const BorderSide(color: AppColors.primary),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 12,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    onPressed: _isLoading ? null : _pickFolder,
                    icon: const Icon(
                      Icons.drive_folder_upload_rounded,
                      size: 16,
                    ),
                    label: Text(tr('Procurar', 'Browse', 'Explorar')),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.surfaceHover,
                      foregroundColor: AppColors.textPrimary,
                      elevation: 0,
                      side: const BorderSide(color: AppColors.border),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Shortcut Chips
              Text(
                tr('Atalhos rápidos:', 'Quick shortcuts:', 'Accesos rápidos:'),
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  ActionChip(
                    label: const Text('C:/Projects'),
                    avatar: const Icon(
                      Icons.flash_on_rounded,
                      size: 14,
                      color: AppColors.secondary,
                    ),
                    backgroundColor: AppColors.surface,
                    side: const BorderSide(color: AppColors.border),
                    labelStyle: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 11,
                    ),
                    onPressed: _isLoading
                        ? null
                        : () => setState(
                              () => _pathController.text = 'C:/Projects',
                            ),
                  ),
                  ActionChip(
                    label: Text(
                      tr('Área de Trabalho', 'Desktop', 'Escritorio'),
                    ),
                    avatar: const Icon(
                      Icons.desktop_windows_rounded,
                      size: 14,
                      color: AppColors.primary,
                    ),
                    backgroundColor: AppColors.surface,
                    side: const BorderSide(color: AppColors.border),
                    labelStyle: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 11,
                    ),
                    onPressed: _isLoading
                        ? null
                        : () {
                            final desktopPath = Platform.isWindows
                                ? '${Platform.environment['USERPROFILE']?.replaceAll('\\', '/') ?? 'C:/Users/Rob'}/Desktop'
                                : '~/Desktop';
                            setState(() => _pathController.text = desktopPath);
                          },
                  ),
                  ActionChip(
                    label: Text(
                      tr('Espaço FLRD', 'FLRD Workspace', 'Espacio FLRD'),
                    ),
                    avatar: const Icon(
                      Icons.code_rounded,
                      size: 14,
                      color: AppColors.success,
                    ),
                    backgroundColor: AppColors.surface,
                    side: const BorderSide(color: AppColors.border),
                    labelStyle: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 11,
                    ),
                    onPressed: _isLoading
                        ? null
                        : () {
                            if (kIsWeb) {
                              setState(
                                () => _pathController.text = 'C:/Projects/flrd',
                              );
                              return;
                            }
                            final cwd =
                                Directory.current.path.replaceAll('\\', '/');
                            final home = (Platform.environment['USERPROFILE'] ??
                                    Platform.environment['HOME'] ??
                                    '')
                                .replaceAll('\\', '/');
                            final fallback =
                                home.isNotEmpty ? '$home/Desktop' : cwd;
                            setState(
                              () => _pathController.text =
                                  File(p.join(cwd, 'pubspec.yaml')).existsSync()
                                      ? cwd
                                      : fallback,
                            );
                          },
                  ),
                ],
              ),

              if (_isLoading) ...[
                const SizedBox(height: 20),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: AppColors.primary.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Row(
                    children: [
                      const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              tr(
                                'Analisando dependências e rotas do projeto...',
                                'Analyzing project dependencies and routes...',
                                'Analizando dependencias y rutas del proyecto...',
                              ),
                              style: const TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              tr(
                                'Lendo pubspec.yaml, permissões e componentes de tela...',
                                'Reading pubspec.yaml, permissions, and screen components...',
                                'Leyendo pubspec.yaml, permisos y componentes de pantalla...',
                              ),
                              style: const TextStyle(
                                color: AppColors.textMuted,
                                fontSize: 10,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              if (_errorMessage != null && !_isLoading) ...[
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.danger.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                        color: AppColors.danger.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.error_outline_rounded,
                        size: 16,
                        color: AppColors.danger,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _errorMessage!,
                          style: const TextStyle(
                            color: AppColors.danger,
                            fontSize: 11,
                          ),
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
      actions: [
        TextButton(
          onPressed: _isLoading ? null : () => Navigator.of(context).pop(),
          child: Text(
            tr('Cancelar', 'Cancel', 'Cancelar'),
            style: const TextStyle(color: AppColors.textMuted),
          ),
        ),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          onPressed: _isLoading ? null : _importProject,
          icon: _isLoading
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.auto_awesome_rounded, size: 16),
          label: Text(
            _isLoading
                ? tr('Analisando...', 'Analyzing...', 'Analizando...')
                : tr(
                    'Analisar e Importar',
                    'Analyze and Import',
                    'Analizar e Importar',
                  ),
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
          ),
        ),
      ],
    );
  }
}
