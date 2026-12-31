import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import '../../../../core/localization/app_strings.dart';
import '../../../../core/localization/language_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../models/project_name_validator.dart';
import '../controllers/wizard_controller.dart';

class ProjectInfoTab extends ConsumerStatefulWidget {
  const ProjectInfoTab({super.key});

  @override
  ConsumerState<ProjectInfoTab> createState() => _ProjectInfoTabState();
}

class _ProjectInfoTabState extends ConsumerState<ProjectInfoTab> {
  late TextEditingController _nameController;
  late TextEditingController _orgController;
  late TextEditingController _pathController;
  bool _nameTouched = false;
  bool _orgTouched = false;
  bool _pathTouched = false;

  @override
  void initState() {
    super.initState();
    final config = ref.read(wizardProvider).config;
    _nameController = TextEditingController(text: config.projectName);
    _orgController = TextEditingController(text: config.orgId);

    final initialPath = config.outputPath.isNotEmpty
        ? config.outputPath
        : (kIsWeb ? 'C:/Projects' : '');
    _pathController = TextEditingController(text: initialPath);

    if (config.outputPath.isEmpty && initialPath.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ref
            .read(wizardProvider.notifier)
            .updateConfig((c) => c.copyWith(outputPath: initialPath));
      });
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _orgController.dispose();
    _pathController.dispose();
    super.dispose();
  }

  List<({String label, String path, IconData icon, Color color})>
      _suggestedFolders() {
    final shortcuts =
        <({String label, String path, IconData icon, Color color})>[
      (
        label: 'C:/Projects',
        path: 'C:/Projects',
        icon: Icons.flash_on_rounded,
        color: AppColors.secondary,
      ),
    ];

    if (!kIsWeb) {
      final home = Platform.environment['USERPROFILE'] ??
          Platform.environment['HOME'] ??
          '';
      if (home.isNotEmpty) {
        final desktop = p.join(home, 'Desktop').replaceAll('\\', '/');
        final docs = p.join(home, 'Documents').replaceAll('\\', '/');
        shortcuts.add((
          label: tr('Área de Trabalho', 'Desktop', 'Escritorio'),
          path: desktop,
          icon: Icons.desktop_windows_rounded,
          color: AppColors.primary,
        ));
        shortcuts.add((
          label: tr('Documentos', 'Documents', 'Documentos'),
          path: docs,
          icon: Icons.folder_special_rounded,
          color: AppColors.success,
        ));
      }
    }
    return shortcuts;
  }

  void _applyOutputPath(String path) {
    final cleaned = path.trim();
    setState(() {
      _pathController.text = cleaned;
    });
    ref
        .read(wizardProvider.notifier)
        .updateConfig((c) => c.copyWith(outputPath: cleaned));
  }

  Future<void> _pickFolder() async {
    if (kIsWeb) {
      if (mounted) {
        AppToast.info(
          context,
          tr(
            'No navegador, use os atalhos abaixo ou digite um caminho (ex.: C:/Projects).',
            'In the browser, use the shortcuts below or type a path (e.g. C:/Projects).',
            'En el navegador, usa los accesos directos de abajo o escribe una ruta (ej.: C:/Projects).',
          ),
          duration: const Duration(seconds: 4),
        );
      }
      return;
    }

    try {
      final result = await FilePicker.platform.getDirectoryPath(
        dialogTitle: tr(
          'Selecione a pasta onde criar o projeto',
          'Select the folder where the project will be created',
          'Selecciona la carpeta donde se creará el proyecto',
        ),
      );
      if (result != null && result.trim().isNotEmpty) {
        _applyOutputPath(result);
      }
    } catch (_) {
      // Gracefully ignored on platforms without directory picker
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(appLanguageProvider);
    final notifier = ref.read(wizardProvider.notifier);
    final trimmedPath = _pathController.text.trim();
    final trimmedName = _nameController.text.trim();
    final pathError = (_pathTouched && trimmedPath.isEmpty)
        ? tr(
            'Escolha ou digite uma pasta de destino.',
            'Choose or type a destination folder.',
            'Elige o escribe una carpeta de destino.',
          )
        : null;
    final orgIsExample = _orgController.text.trim() == 'com.example';
    final previewFullPath = trimmedPath.isNotEmpty
        ? p
            .join(
              trimmedPath,
              trimmedName.isEmpty
                  ? tr('meu_app', 'my_app', 'mi_app')
                  : trimmedName,
            )
            .replaceAll('\\', '/')
        : null;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr(
              'Etapa 1 • Identidade do Projeto',
              'Step 1 • Project Identity',
              'Paso 1 • Identidad del Proyecto',
            ),
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            tr(
              'Defina o nome interno do pacote, o identificador da empresa e onde a pasta do projeto será criada no seu computador.',
              'Set the internal package name, the company identifier and where the project folder will be created on your computer.',
              'Define el nombre interno del paquete, el identificador de la empresa y dónde se creará la carpeta del proyecto en tu computadora.',
            ),
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 28),

          // Project Name Input
          _FormField(
            fieldKey: const ValueKey('wizard_project_name_input'),
            label: tr(
              'NOME DO PROJETO (SNAKE_CASE)',
              'PROJECT NAME (SNAKE_CASE)',
              'NOMBRE DEL PROYECTO (SNAKE_CASE)',
            ),
            hint: tr(
              'ex.: meu_app_delivery',
              'e.g. my_delivery_app',
              'ej.: mi_app_delivery',
            ),
            helperText: tr(
              'Use letras minúsculas, números e underline (padrão oficial Dart/Flutter).',
              'Use lowercase letters, numbers and underscores (official Dart/Flutter standard).',
              'Usa letras minúsculas, números y guiones bajos (estándar oficial de Dart/Flutter).',
            ),
            errorText: _nameTouched
                ? ProjectNameValidator.validate(_nameController.text)
                : null,
            controller: _nameController,
            onChanged: (val) {
              setState(() => _nameTouched = true);
              notifier.updateConfig((c) => c.copyWith(projectName: val.trim()));
            },
          ),
          const SizedBox(height: 22),

          // Organization / Bundle ID Input
          _FormField(
            fieldKey: const ValueKey('wizard_org_id_input'),
            label: tr(
              'ORGANIZAÇÃO / APPLICATION ID (DOMÍNIO REVERSO)',
              'ORGANIZATION / APPLICATION ID (REVERSE DOMAIN)',
              'ORGANIZACIÓN / APPLICATION ID (DOMINIO INVERSO)',
            ),
            hint: tr(
              'ex.: com.suaempresa, dev.seuapp',
              'e.g. com.yourcompany, dev.yourapp',
              'ej.: com.tuempresa, dev.tuapp',
            ),
            helperText: orgIsExample
                ? tr(
                    '⚠ com.example é só um exemplo: troque pelo seu domínio antes de publicar nas lojas.',
                    '⚠ com.example is just a placeholder: use your own domain before publishing to the stores.',
                    '⚠ com.example es solo un ejemplo: cámbialo por tu dominio antes de publicar en las tiendas.',
                  )
                : tr(
                    'Identificador único usado na Play Store (Android) e App Store (iOS).',
                    'Unique identifier used on the Play Store (Android) and App Store (iOS).',
                    'Identificador único usado en Play Store (Android) y App Store (iOS).',
                  ),
            errorText: _orgTouched
                ? OrgIdValidator.validate(_orgController.text)
                : null,
            controller: _orgController,
            onChanged: (val) {
              setState(() => _orgTouched = true);
              notifier.updateConfig((c) => c.copyWith(orgId: val.trim()));
            },
          ),
          const SizedBox(height: 22),

          // Output Directory Selector
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr(
                  'PASTA DE DESTINO (OBRIGATÓRIO)',
                  'DESTINATION FOLDER (REQUIRED)',
                  'CARPETA DE DESTINO (OBLIGATORIO)',
                ),
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const ValueKey('wizard_output_path_input'),
                      controller: _pathController,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 13,
                      ),
                      decoration: InputDecoration(
                        hintText: 'C:/Projects',
                        prefixIcon: const Icon(
                          Icons.folder_open_rounded,
                          size: 18,
                          color: AppColors.textMuted,
                        ),
                        errorText: pathError,
                      ),
                      onChanged: (val) {
                        setState(() => _pathTouched = true);
                        notifier.updateConfig(
                          (c) => c.copyWith(outputPath: val.trim()),
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton.icon(
                    onPressed: _pickFolder,
                    icon:
                        const Icon(Icons.drive_folder_upload_rounded, size: 16),
                    label: Text(tr(
                        'Escolher Pasta', 'Choose Folder', 'Elegir Carpeta')),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.surfaceHover,
                      foregroundColor: AppColors.textPrimary,
                      elevation: 0,
                      side: const BorderSide(color: AppColors.border),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 15,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                previewFullPath != null
                    ? tr(
                        'Será criado em: $previewFullPath',
                        'Will be created at: $previewFullPath',
                        'Se creará en: $previewFullPath',
                      )
                    : tr(
                        'Uma subpasta com o nome do projeto será criada dentro dessa pasta.',
                        'A subfolder with the project name will be created inside this folder.',
                        'Se creará una subcarpeta con el nombre del proyecto dentro de esta carpeta.',
                      ),
                style: TextStyle(
                  color: previewFullPath != null
                      ? AppColors.secondary
                      : AppColors.textMuted,
                  fontSize: 11.5,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: _suggestedFolders()
                    .map(
                      (s) => ActionChip(
                        label: Text(s.label),
                        avatar: Icon(s.icon, size: 14, color: s.color),
                        backgroundColor: AppColors.surface,
                        side: const BorderSide(color: AppColors.border),
                        labelStyle: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 11,
                        ),
                        onPressed: () => _applyOutputPath(s.path),
                      ),
                    )
                    .toList(),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FormField extends StatelessWidget {
  final Key? fieldKey;
  final String label;
  final String hint;
  final String helperText;
  final String? errorText;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  const _FormField({
    this.fieldKey,
    required this.label,
    required this.hint,
    required this.helperText,
    this.errorText,
    required this.controller,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: AppColors.textMuted,
            fontSize: 11,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          key: fieldKey,
          controller: controller,
          style: const TextStyle(color: AppColors.textPrimary, fontSize: 13),
          decoration: InputDecoration(
            hintText: hint,
            errorText: errorText,
          ),
          onChanged: onChanged,
        ),
        if (errorText == null) ...[
          const SizedBox(height: 6),
          Text(
            helperText,
            style: const TextStyle(color: AppColors.textMuted, fontSize: 11),
          ),
        ],
      ],
    );
  }
}
