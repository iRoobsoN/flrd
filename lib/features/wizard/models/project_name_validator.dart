import '../../../core/localization/app_strings.dart';

/// Comprehensive validator for Flutter / Dart package names and organization identifiers.
class ProjectNameValidator {
  ProjectNameValidator._();

  /// Standard Dart keywords, built-in identifiers, and contextual reserved words.
  static const Set<String> dartReservedWords = {
    // Reserved words
    'assert',
    'break',
    'case',
    'catch',
    'class',
    'const',
    'continue',
    'default',
    'do',
    'else',
    'enum',
    'extends',
    'false',
    'final',
    'finally',
    'for',
    'if',
    'in',
    'is',
    'new',
    'null',
    'rethrow',
    'return',
    'super',
    'switch',
    'this',
    'throw',
    'true',
    'try',
    'var',
    'void',
    'while',
    'with',

    // Built-in identifiers and core type names
    'abstract',
    'as',
    'bool',
    'covariant',
    'deferred',
    'double',
    'dynamic',
    'export',
    'extension',
    'external',
    'factory',
    'function',
    'get',
    'implements',
    'import',
    'int',
    'interface',
    'late',
    'library',
    'macro',
    'mixin',
    'never',
    'num',
    'object',
    'operator',
    'part',
    'record',
    'required',
    'set',
    'static',
    'string',
    'typedef',

    // Contextual keywords
    'async',
    'await',
    'yield',
    'base',
    'sealed',
    'when',
  };

  /// Reserved Flutter framework packages that cause circular or collision errors.
  static const Set<String> flutterReservedNames = {
    'flutter',
    'flutter_test',
    'sky_engine',
  };

  /// Validates a project / package name for Flutter standards.
  ///
  /// Returns `null` if valid, or a descriptive error string if invalid.
  static String? validate(String? name) {
    if (name == null || name.trim().isEmpty) {
      return tr(
        'O nome do projeto não pode ficar vazio.',
        'Project name cannot be empty.',
        'El nombre del proyecto no puede estar vacío.',
      );
    }

    final trimmed = name.trim();

    if (trimmed.contains(' ')) {
      return tr(
        'O nome do projeto não pode conter espaços em branco.',
        'Project name cannot contain whitespace.',
        'El nombre del proyecto no puede contener espacios en blanco.',
      );
    }

    if (trimmed != trimmed.toLowerCase()) {
      final suggestion =
          trimmed.toLowerCase().replaceAll(RegExp(r'[^a-z0-9_]'), '_');
      return tr(
        'O nome do projeto deve ser todo em minúsculas (ex.: "$suggestion").',
        'Project name must be all lowercase (e.g. "$suggestion").',
        'El nombre del proyecto debe estar todo en minúsculas (ej.: "$suggestion").',
      );
    }

    if (trimmed.contains('-')) {
      final suggestion = trimmed.replaceAll('-', '_');
      return tr(
        'O nome do projeto não pode conter hífens. Use sublinhados no lugar (ex.: "$suggestion").',
        'Project name cannot contain hyphens. Use underscores instead (e.g. "$suggestion").',
        'El nombre del proyecto no puede contener guiones. Usa guiones bajos en su lugar (ej.: "$suggestion").',
      );
    }

    final firstChar = trimmed[0];
    if (RegExp(r'[0-9]').hasMatch(firstChar)) {
      return tr(
        'O nome do projeto não pode começar com um dígito.',
        'Project name cannot start with a digit.',
        'El nombre del proyecto no puede comenzar con un dígito.',
      );
    }

    if (firstChar == '_') {
      return tr(
        'O nome do projeto deve começar com uma letra minúscula, não com sublinhado.',
        'Project name must start with a lowercase letter, not an underscore.',
        'El nombre del proyecto debe comenzar con una letra minúscula, no con un guion bajo.',
      );
    }

    if (!RegExp(r'^[a-z][a-z0-9_]*$').hasMatch(trimmed)) {
      return tr(
        'O nome do projeto contém caracteres inválidos. Use apenas letras minúsculas, dígitos e sublinhados.',
        'Project name contains invalid characters. Use only lowercase letters, digits, and underscores.',
        'El nombre del proyecto contiene caracteres inválidos. Usa solo letras minúsculas, dígitos y guiones bajos.',
      );
    }

    if (dartReservedWords.contains(trimmed)) {
      return tr(
        '"$trimmed" é uma palavra reservada do Dart e não pode ser usada como nome de pacote.',
        '"$trimmed" is a Dart reserved keyword and cannot be used as a package name.',
        '"$trimmed" es una palabra reservada de Dart y no puede usarse como nombre de paquete.',
      );
    }

    if (flutterReservedNames.contains(trimmed)) {
      return tr(
        '"$trimmed" é reservado pelo framework Flutter e não pode ser usado como nome de pacote.',
        '"$trimmed" is reserved by the Flutter framework and cannot be used as a package name.',
        '"$trimmed" está reservado por el framework Flutter y no puede usarse como nombre de paquete.',
      );
    }

    return null;
  }
}

/// Validator for Reverse-Domain Organization / Bundle Identifiers (e.g. `com.example`, `dev.company`).
class OrgIdValidator {
  OrgIdValidator._();

  /// Validates reverse-domain organization identifier.
  ///
  /// Returns `null` if valid, or a descriptive error string if invalid.
  static String? validate(String? orgId) {
    if (orgId == null || orgId.trim().isEmpty) {
      return tr(
        'O ID da organização não pode ficar vazio.',
        'Organization ID cannot be empty.',
        'El ID de la organización no puede estar vacío.',
      );
    }

    final trimmed = orgId.trim();

    if (trimmed.contains(' ')) {
      return tr(
        'O ID da organização não pode conter espaços em branco.',
        'Organization ID cannot contain whitespace.',
        'El ID de la organización no puede contener espacios en blanco.',
      );
    }

    final segments = trimmed.split('.');
    if (segments.length < 2) {
      return tr(
        'O ID da organização deve ter pelo menos dois segmentos (ex.: "com.example").',
        'Organization ID must have at least two segments (e.g. "com.example").',
        'El ID de la organización debe tener al menos dos segmentos (ej.: "com.example").',
      );
    }

    for (final segment in segments) {
      if (segment.isEmpty) {
        return tr(
          'O ID da organização não pode conter segmentos vazios (ex.: "..").',
          'Organization ID cannot contain empty segments (e.g. "..").',
          'El ID de la organización no puede contener segmentos vacíos (ej.: "..").',
        );
      }

      if (RegExp(r'^[0-9]').hasMatch(segment)) {
        return tr(
          'O segmento "$segment" no ID da organização não pode começar com um dígito.',
          'Segment "$segment" in Organization ID cannot start with a digit.',
          'El segmento "$segment" en el ID de la organización no puede comenzar con un dígito.',
        );
      }

      if (!RegExp(r'^[a-zA-Z][a-zA-Z0-9_]*$').hasMatch(segment)) {
        return tr(
          'O segmento "$segment" no ID da organização contém caracteres inválidos.',
          'Segment "$segment" in Organization ID contains invalid characters.',
          'El segmento "$segment" en el ID de la organización contiene caracteres inválidos.',
        );
      }

      if (ProjectNameValidator.dartReservedWords
          .contains(segment.toLowerCase())) {
        return tr(
          'O segmento "$segment" no ID da organização não pode ser uma palavra reservada do Dart.',
          'Segment "$segment" in Organization ID cannot be a Dart reserved keyword.',
          'El segmento "$segment" en el ID de la organización no puede ser una palabra reservada de Dart.',
        );
      }
    }

    return null;
  }
}
