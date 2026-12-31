import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:xml/xml.dart';

import '../../../core/localization/app_strings.dart';
import '../../wizard/models/project_config.dart';

/// Descriptor for a common native permission across Android & iOS.
@immutable
class NativePermissionDescriptor {
  final String id;
  final String name;
  final String description;
  final String androidTag;
  final String? iosKey;
  final String? iosDefaultReason;
  final IconData icon;
  final DevicePermission? presetMapping;

  const NativePermissionDescriptor({
    required this.id,
    required this.name,
    required this.description,
    required this.androidTag,
    this.iosKey,
    this.iosDefaultReason,
    required this.icon,
    this.presetMapping,
  });
}

/// Snapshot of real permissions currently declared inside `AndroidManifest.xml`
/// and `ios/Runner/Info.plist`.
@immutable
class ProjectPermissionsSnapshot {
  final bool hasAndroidManifest;
  final bool hasIosPlist;
  final List<String> androidPermissions;
  final Map<String, String> iosUsageDescriptions;
  final String? errorMessage;

  const ProjectPermissionsSnapshot({
    required this.hasAndroidManifest,
    required this.hasIosPlist,
    this.androidPermissions = const [],
    this.iosUsageDescriptions = const {},
    this.errorMessage,
  });

  bool hasPermission(NativePermissionDescriptor descriptor) {
    final hasAndroid = androidPermissions.contains(descriptor.androidTag);
    final hasIos = descriptor.iosKey != null &&
        iosUsageDescriptions.containsKey(descriptor.iosKey);
    return hasAndroid || (!hasAndroidManifest && hasIos);
  }
}

/// Reads and mutates native permissions safely inside `AndroidManifest.xml`
/// and `ios/Runner/Info.plist` using XML AST parsing (`package:xml`).
class NativePermissionsService {
  NativePermissionsService._();

  static List<NativePermissionDescriptor> get commonPermissions => [
        NativePermissionDescriptor(
          id: 'camera',
          name: DevicePermission.camera.localizedName,
          description: tr(
            'Acesso à câmera para fotos, vídeo e leitor QR.',
            'Camera access for photos, video, and QR scanning.',
            'Acceso a la cámara para fotos, video y lector QR.',
          ),
          androidTag: DevicePermission.camera.androidTag,
          iosKey: DevicePermission.camera.iosKey,
          iosDefaultReason: tr(
            'Este app precisa acessar a câmera para escanear documentos ou tirar fotos.',
            DevicePermission.camera.iosDefaultReason,
            'Esta app necesita acceso a la cámara para escanear documentos o tomar fotos.',
          ),
          icon: DevicePermission.camera.icon,
          presetMapping: DevicePermission.camera,
        ),
        NativePermissionDescriptor(
          id: 'photo_library',
          name: DevicePermission.photoLibrary.localizedName,
          description: tr(
            'Selecionar fotos e imagens da galeria (Android 13+).',
            'Select photos and images from the gallery (Android 13+).',
            'Seleccionar fotos e imágenes de la galería (Android 13+).',
          ),
          androidTag: DevicePermission.photoLibrary.androidTag,
          iosKey: DevicePermission.photoLibrary.iosKey,
          iosDefaultReason: tr(
            'Este app precisa acessar sua galeria de fotos para enviar imagens ou mídia.',
            DevicePermission.photoLibrary.iosDefaultReason,
            'Esta app necesita acceso a tu galería de fotos para subir imágenes o archivos multimedia.',
          ),
          icon: DevicePermission.photoLibrary.icon,
          presetMapping: DevicePermission.photoLibrary,
        ),
        NativePermissionDescriptor(
          id: 'location',
          name: DevicePermission.location.localizedName,
          description: tr(
            'Acesso à localização GPS precisa em primeiro plano.',
            'Precise foreground GPS location access.',
            'Acceso a la ubicación GPS precisa en primer plano.',
          ),
          androidTag: DevicePermission.location.androidTag,
          iosKey: DevicePermission.location.iosKey,
          iosDefaultReason: tr(
            'Este app precisa acessar sua localização para oferecer recursos locais personalizados.',
            DevicePermission.location.iosDefaultReason,
            'Esta app necesita acceso a tu ubicación para ofrecer funciones locales personalizadas.',
          ),
          icon: DevicePermission.location.icon,
          presetMapping: DevicePermission.location,
        ),
        NativePermissionDescriptor(
          id: 'notifications',
          name: DevicePermission.notifications.localizedName,
          description: tr(
            'Enviar notificações push e alertas (Android 13+).',
            'Send push notifications and alerts (Android 13+).',
            'Enviar notificaciones push y alertas (Android 13+).',
          ),
          androidTag: DevicePermission.notifications.androidTag,
          iosKey: DevicePermission.notifications.iosKey,
          iosDefaultReason: tr(
            'Precisamos de permissão para enviar atualizações importantes e lembretes.',
            DevicePermission.notifications.iosDefaultReason,
            'Necesitamos permiso para enviarte actualizaciones importantes y recordatorios.',
          ),
          icon: DevicePermission.notifications.icon,
          presetMapping: DevicePermission.notifications,
        ),
        NativePermissionDescriptor(
          id: 'biometrics',
          name: DevicePermission.biometrics.localizedName,
          description: tr(
            'Autenticação biométrica via digital ou Face ID.',
            'Biometric authentication via fingerprint or Face ID.',
            'Autenticación biométrica mediante huella digital o Face ID.',
          ),
          androidTag: DevicePermission.biometrics.androidTag,
          iosKey: DevicePermission.biometrics.iosKey,
          iosDefaultReason: tr(
            'Usamos Face ID / Touch ID para autenticar você com segurança sem digitar senha.',
            DevicePermission.biometrics.iosDefaultReason,
            'Usamos Face ID / Touch ID para autenticarte de forma segura sin escribir tu contraseña.',
          ),
          icon: DevicePermission.biometrics.icon,
          presetMapping: DevicePermission.biometrics,
        ),
        NativePermissionDescriptor(
          id: 'internet',
          name: tr('Internet (Rede)', 'Internet (Network)', 'Internet (Red)'),
          description: tr(
            'Acesso à internet para APIs REST, pub.dev e WebSockets.',
            'Internet access for REST APIs, pub.dev, and WebSockets.',
            'Acceso a internet para APIs REST, pub.dev y WebSockets.',
          ),
          androidTag: 'android.permission.INTERNET',
          icon: Icons.public_rounded,
        ),
        NativePermissionDescriptor(
          id: 'microphone',
          name: tr(
              'Microfone / Áudio', 'Microphone / Audio', 'Micrófono / Audio'),
          description: tr(
            'Captura de áudio, gravação de voz ou chamadas.',
            'Audio capture, voice recording, or calls.',
            'Captura de audio, grabación de voz o llamadas.',
          ),
          androidTag: 'android.permission.RECORD_AUDIO',
          iosKey: 'NSMicrophoneUsageDescription',
          iosDefaultReason: tr(
            'Este app precisa acessar o microfone para gravar áudio.',
            'This app needs microphone access to record audio.',
            'Esta app necesita acceso al micrófono para grabar audio.',
          ),
          icon: Icons.mic_rounded,
        ),
        NativePermissionDescriptor(
          id: 'bluetooth',
          name: tr(
            'Bluetooth (Android 12+)',
            'Bluetooth (Android 12+)',
            'Bluetooth (Android 12+)',
          ),
          description: tr(
            'Conexão com dispositivos BLE, impressoras e acessórios.',
            'Connect to BLE devices, printers, and accessories.',
            'Conexión con dispositivos BLE, impresoras y accesorios.',
          ),
          androidTag: 'android.permission.BLUETOOTH_CONNECT',
          iosKey: 'NSBluetoothAlwaysUsageDescription',
          iosDefaultReason: tr(
            'Este app usa Bluetooth para conectar dispositivos próximos.',
            'This app uses Bluetooth to connect to nearby devices.',
            'Esta app usa Bluetooth para conectarse con dispositivos cercanos.',
          ),
          icon: Icons.bluetooth_rounded,
        ),
        NativePermissionDescriptor(
          id: 'media_video',
          name:
              tr('Vídeos da Galeria', 'Gallery Videos', 'Videos de la Galería'),
          description: tr(
            'Leitura de arquivos de vídeo do aparelho (Android 13+).',
            'Read video files from the device (Android 13+).',
            'Lectura de archivos de video del dispositivo (Android 13+).',
          ),
          androidTag: 'android.permission.READ_MEDIA_VIDEO',
          icon: Icons.video_library_rounded,
        ),
        NativePermissionDescriptor(
          id: 'foreground_service',
          name: tr(
            'Serviço em Segundo Plano',
            'Foreground Service',
            'Servicio en Primer Plano',
          ),
          description: tr(
            'Execução contínua de geração/processamento sem pausa do OS.',
            'Continuous task execution and processing without OS interruption.',
            'Ejecución continua de tareas y procesamiento sin pausa del sistema operativo.',
          ),
          androidTag: 'android.permission.FOREGROUND_SERVICE',
          icon: Icons.settings_applications_rounded,
        ),
      ];

  static String normalizeAndroidTag(String raw) {
    final cleaned = raw.trim();
    if (cleaned.isEmpty) return '';
    if (cleaned.contains('.')) return cleaned;
    return 'android.permission.${cleaned.toUpperCase()}';
  }

  static File _androidManifestFile(String projectRoot) => File(
        p.join(
          p.normalize(projectRoot.isEmpty ? '.' : projectRoot),
          'android',
          'app',
          'src',
          'main',
          'AndroidManifest.xml',
        ),
      );

  static File _iosPlistFile(String projectRoot) => File(
        p.join(
          p.normalize(projectRoot.isEmpty ? '.' : projectRoot),
          'ios',
          'Runner',
          'Info.plist',
        ),
      );

  /// Reads all real Android & iOS permissions currently present on disk.
  static ProjectPermissionsSnapshot readPermissions(String projectRoot) {
    if (kIsWeb || projectRoot.trim().isEmpty) {
      return ProjectPermissionsSnapshot(
        hasAndroidManifest: false,
        hasIosPlist: false,
        errorMessage: tr(
          'Projeto local indisponível.',
          'Local project unavailable.',
          'Proyecto local no disponible.',
        ),
      );
    }

    final manifestFile = _androidManifestFile(projectRoot);
    final plistFile = _iosPlistFile(projectRoot);

    final hasAndroid = manifestFile.existsSync();
    final hasIos = plistFile.existsSync();

    final androidTags = <String>[];
    String? errorMsg;

    if (hasAndroid) {
      try {
        final content = manifestFile.readAsStringSync();
        final doc = XmlDocument.parse(content);
        for (final el in doc.findAllElements('uses-permission')) {
          final name =
              el.getAttribute('android:name') ?? el.getAttribute('name') ?? '';
          if (name.isNotEmpty && !androidTags.contains(name)) {
            androidTags.add(name);
          }
        }
      } catch (e) {
        errorMsg = tr(
          'Falha ao ler AndroidManifest.xml: $e',
          'Failed to read AndroidManifest.xml: $e',
          'Error al leer AndroidManifest.xml: $e',
        );
      }
    }

    final iosMap = <String, String>{};
    if (hasIos) {
      try {
        final content = plistFile.readAsStringSync();
        final doc = XmlDocument.parse(content);
        final dictNode = doc.findAllElements('dict').firstOrNull;
        if (dictNode != null) {
          final elements = dictNode.childElements.toList();
          for (var i = 0; i + 1 < elements.length; i++) {
            final curr = elements[i];
            final next = elements[i + 1];
            if (curr.name.local == 'key' && next.name.local == 'string') {
              final keyName = curr.innerText.trim();
              if (keyName.startsWith('NS') &&
                  keyName.endsWith('UsageDescription')) {
                iosMap[keyName] = next.innerText.trim();
              }
            }
          }
        }
      } catch (e) {
        errorMsg = errorMsg ??
            tr(
              'Falha ao ler Info.plist: $e',
              'Failed to read Info.plist: $e',
              'Error al leer Info.plist: $e',
            );
      }
    }

    return ProjectPermissionsSnapshot(
      hasAndroidManifest: hasAndroid,
      hasIosPlist: hasIos,
      androidPermissions: androidTags,
      iosUsageDescriptions: iosMap,
      errorMessage: errorMsg,
    );
  }

  /// Adds or removes a known [NativePermissionDescriptor] across Android & iOS.
  static Future<bool> setKnownPermissionEnabled({
    required String projectRoot,
    required NativePermissionDescriptor descriptor,
    required bool enabled,
  }) async {
    var touchedAny = false;

    final manifestFile = _androidManifestFile(projectRoot);
    if (manifestFile.existsSync()) {
      final ok = enabled
          ? await addAndroidPermission(
              projectRoot: projectRoot,
              permissionTag: descriptor.androidTag,
            )
          : await removeAndroidPermission(
              projectRoot: projectRoot,
              permissionTag: descriptor.androidTag,
            );
      if (ok) touchedAny = true;
    }

    final plistFile = _iosPlistFile(projectRoot);
    if (descriptor.iosKey != null && plistFile.existsSync()) {
      final ok = enabled
          ? await setIosPermission(
              projectRoot: projectRoot,
              iosKey: descriptor.iosKey!,
              reason: descriptor.iosDefaultReason ??
                  tr(
                    'Necessário para o recurso ${descriptor.name}.',
                    'Required for ${descriptor.name} functionality.',
                    'Necesario para la funcionalidad de ${descriptor.name}.',
                  ),
            )
          : await removeIosPermission(
              projectRoot: projectRoot,
              iosKey: descriptor.iosKey!,
            );
      if (ok) touchedAny = true;
    }

    return touchedAny;
  }

  /// Injects a `<uses-permission android:name="..."/>` element if absent.
  static Future<bool> addAndroidPermission({
    required String projectRoot,
    required String permissionTag,
  }) async {
    final normalizedTag = normalizeAndroidTag(permissionTag);
    if (normalizedTag.isEmpty) return false;

    final file = _androidManifestFile(projectRoot);
    if (!file.existsSync()) return false;

    try {
      final content = file.readAsStringSync();
      final isCrlf = content.contains('\r\n');
      final document = XmlDocument.parse(content);
      final manifestNode = document.findAllElements('manifest').firstOrNull;
      if (manifestNode == null) return false;

      final existing = document
          .findAllElements('uses-permission')
          .map((el) =>
              el.getAttribute('android:name') ?? el.getAttribute('name'))
          .whereType<String>()
          .toSet();

      if (!existing.contains(normalizedTag)) {
        final newElement = XmlElement(
          XmlName('uses-permission'),
          [XmlAttribute(XmlName('android:name'), normalizedTag)],
        );
        // Insert before <application> if present so manifest ordering stays tidy.
        final appIdx = manifestNode.children.indexWhere(
          (n) => n is XmlElement && n.name.local == 'application',
        );
        if (appIdx >= 0) {
          manifestNode.children.insert(appIdx, newElement);
        } else {
          manifestNode.children.add(newElement);
        }
        var updated = document.toXmlString(pretty: true, indent: '    ');
        if (isCrlf) updated = updated.replaceAll('\n', '\r\n');
        file.writeAsStringSync(updated);
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Removes `<uses-permission android:name="..."/>` from `AndroidManifest.xml`.
  static Future<bool> removeAndroidPermission({
    required String projectRoot,
    required String permissionTag,
  }) async {
    final normalizedTag = normalizeAndroidTag(permissionTag);
    if (normalizedTag.isEmpty) return false;

    final file = _androidManifestFile(projectRoot);
    if (!file.existsSync()) return false;

    try {
      final content = file.readAsStringSync();
      final isCrlf = content.contains('\r\n');
      final document = XmlDocument.parse(content);
      final manifestNode = document.findAllElements('manifest').firstOrNull;
      if (manifestNode == null) return false;

      final toRemove = manifestNode.childElements.where((el) {
        if (el.name.local != 'uses-permission') return false;
        final name = el.getAttribute('android:name') ?? el.getAttribute('name');
        return name == normalizedTag;
      }).toList();

      if (toRemove.isEmpty) return true;
      for (final node in toRemove) {
        node.remove();
      }

      var updated = document.toXmlString(pretty: true, indent: '    ');
      if (isCrlf) updated = updated.replaceAll('\n', '\r\n');
      file.writeAsStringSync(updated);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Adds or updates an `NS*UsageDescription` key/string pair inside `Info.plist`.
  static Future<bool> setIosPermission({
    required String projectRoot,
    required String iosKey,
    required String reason,
  }) async {
    final cleanKey = iosKey.trim();
    final cleanReason = reason.trim();
    if (cleanKey.isEmpty || cleanReason.isEmpty) return false;

    final file = _iosPlistFile(projectRoot);
    if (!file.existsSync()) return false;

    try {
      final content = file.readAsStringSync();
      final isCrlf = content.contains('\r\n');
      final document = XmlDocument.parse(content);
      final dictNode = document.findAllElements('dict').firstOrNull;
      if (dictNode == null) return false;

      final children = dictNode.childElements.toList();
      var updatedExisting = false;
      for (var i = 0; i + 1 < children.length; i++) {
        final k = children[i];
        final v = children[i + 1];
        if (k.name.local == 'key' &&
            k.innerText.trim() == cleanKey &&
            v.name.local == 'string') {
          v.innerText = cleanReason;
          updatedExisting = true;
          break;
        }
      }

      if (!updatedExisting) {
        dictNode.children.add(
          XmlElement(XmlName('key'), [], [XmlText(cleanKey)]),
        );
        dictNode.children.add(
          XmlElement(XmlName('string'), [], [XmlText(cleanReason)]),
        );
      }

      var updated = document.toXmlString(pretty: true, indent: '\t');
      if (isCrlf) updated = updated.replaceAll('\n', '\r\n');
      file.writeAsStringSync(updated);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Removes an iOS `<key>/<string>` permission pair from `Info.plist`.
  static Future<bool> removeIosPermission({
    required String projectRoot,
    required String iosKey,
  }) async {
    final cleanKey = iosKey.trim();
    if (cleanKey.isEmpty) return false;

    final file = _iosPlistFile(projectRoot);
    if (!file.existsSync()) return false;

    try {
      final content = file.readAsStringSync();
      final isCrlf = content.contains('\r\n');
      final document = XmlDocument.parse(content);
      final dictNode = document.findAllElements('dict').firstOrNull;
      if (dictNode == null) return false;

      final children = dictNode.childElements.toList();
      for (var i = 0; i < children.length; i++) {
        final k = children[i];
        if (k.name.local == 'key' && k.innerText.trim() == cleanKey) {
          if (i + 1 < children.length &&
              children[i + 1].name.local == 'string') {
            children[i + 1].remove();
          }
          k.remove();
          break;
        }
      }

      var updated = document.toXmlString(pretty: true, indent: '\t');
      if (isCrlf) updated = updated.replaceAll('\n', '\r\n');
      file.writeAsStringSync(updated);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Maps currently configured native tags back to [DevicePermission] values
  /// so `RegisteredProject` stays synchronized across FLRD.
  static Set<DevicePermission> computeDetectedDevicePermissions(
    ProjectPermissionsSnapshot snapshot,
  ) {
    final result = <DevicePermission>{};
    for (final perm in DevicePermission.values) {
      final hasAndroid = snapshot.androidPermissions.any(
        (tag) =>
            tag == perm.androidTag ||
            (perm == DevicePermission.photoLibrary &&
                tag == 'android.permission.READ_EXTERNAL_STORAGE') ||
            (perm == DevicePermission.location &&
                tag == 'android.permission.ACCESS_COARSE_LOCATION') ||
            (perm == DevicePermission.biometrics &&
                tag == 'android.permission.USE_FINGERPRINT'),
      );
      final hasIos = snapshot.iosUsageDescriptions.containsKey(perm.iosKey);
      if (hasAndroid || hasIos) {
        result.add(perm);
      }
    }
    return result;
  }
}
