import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:xml/xml.dart';
import '../../wizard/models/project_config.dart';

class AndroidManifestInjector {
  AndroidManifestInjector._();

  /// Safely injects requested permissions into the AndroidManifest.xml using AST parsing.
  static Future<bool> injectPermissions({
    required String projectRoot,
    required Set<DevicePermission> permissions,
  }) async {
    final normalizedRoot = projectRoot.isEmpty
        ? '.'
        : projectRoot.replaceAll('\\', p.separator);
    final manifestPath = p.normalize(
      p.join(
        normalizedRoot,
        'android',
        'app',
        'src',
        'main',
        'AndroidManifest.xml',
      ),
    );
    final manifestFile = File(manifestPath);

    if (!await manifestFile.exists()) {
      return false;
    }

    try {
      final content = await manifestFile.readAsString();
      final document = XmlDocument.parse(content);
      final manifestNode = document.findAllElements('manifest').firstOrNull;

      if (manifestNode == null) return false;

      // Existing permissions to avoid duplicates
      final existingPermissions = document
          .findAllElements('uses-permission')
          .map((el) => el.getAttribute('android:name'))
          .whereType<String>()
          .toSet();

      final applicationNode =
          manifestNode.findElements('application').firstOrNull;
      final insertIndex = applicationNode != null
          ? manifestNode.children.indexOf(applicationNode)
          : manifestNode.children.length;

      var offset = 0;
      for (final perm in permissions) {
        if (!existingPermissions.contains(perm.androidTag)) {
          final newElement = XmlElement(
            XmlName('uses-permission'),
            [XmlAttribute(XmlName('android:name'), perm.androidTag)],
          );
          manifestNode.children.insert(insertIndex + offset, newElement);
          offset++;
        }
      }

      await manifestFile.writeAsString(document.toXmlString(pretty: true, indent: '    '));
      return true;
    } on FileSystemException {
      return false;
    } catch (_) {
      return false;
    }
  }

  static const List<String> _boutiquePermissions = [
    'android.permission.INTERNET',
    'android.permission.POST_NOTIFICATIONS',
    'android.permission.VIBRATE',
    'android.permission.RECEIVE_BOOT_COMPLETED',
    'android.permission.WAKE_LOCK',
  ];

  static const String _fcmChannelMetaName =
      'com.google.firebase.messaging.default_notification_channel_id';

  /// Injects notification permissions and the default high-importance FCM channel
  /// metadata required by the Boutique Service OS preset using XML AST parsing.
  static Future<bool> injectBoutiqueNotificationSupport({
    required String projectRoot,
    String channelId = 'high_importance_bookings',
  }) async {
    final normalizedRoot = projectRoot.isEmpty
        ? '.'
        : projectRoot.replaceAll('\\', p.separator);
    final manifestPath = p.normalize(
      p.join(
        normalizedRoot,
        'android',
        'app',
        'src',
        'main',
        'AndroidManifest.xml',
      ),
    );
    final manifestFile = File(manifestPath);

    if (!await manifestFile.exists()) {
      return false;
    }

    try {
      final content = await manifestFile.readAsString();
      final document = XmlDocument.parse(content);
      final manifestNode = document.findAllElements('manifest').firstOrNull;
      if (manifestNode == null) return false;

      final existingPermissions = document
          .findAllElements('uses-permission')
          .map((el) => el.getAttribute('android:name'))
          .whereType<String>()
          .toSet();

      final applicationNode =
          manifestNode.findElements('application').firstOrNull;
      final insertIndex = applicationNode != null
          ? manifestNode.children.indexOf(applicationNode)
          : manifestNode.children.length;

      var offset = 0;
      for (final tag in _boutiquePermissions) {
        if (!existingPermissions.contains(tag)) {
          final element = XmlElement(
            XmlName('uses-permission'),
            [XmlAttribute(XmlName('android:name'), tag)],
          );
          manifestNode.children.insert(insertIndex + offset, element);
          offset++;
        }
      }

      if (applicationNode != null) {
        XmlElement? existingMeta;
        for (final meta in applicationNode.findElements('meta-data')) {
          if (meta.getAttribute('android:name') == _fcmChannelMetaName) {
            existingMeta = meta;
            break;
          }
        }
        if (existingMeta != null) {
          existingMeta.setAttribute('android:value', channelId);
        } else {
          applicationNode.children.add(
            XmlElement(
              XmlName('meta-data'),
              [
                XmlAttribute(XmlName('android:name'), _fcmChannelMetaName),
                XmlAttribute(XmlName('android:value'), channelId),
              ],
            ),
          );
        }
      }

      await manifestFile.writeAsString(
        document.toXmlString(pretty: true, indent: '    '),
      );
      return true;
    } on FileSystemException {
      return false;
    } on XmlException {
      return false;
    }
  }
}
