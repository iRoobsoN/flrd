import 'dart:io';

import 'package:path/path.dart' as p;

import '../../wizard/models/project_config.dart';

/// Writes the native Kotlin `MainActivity.kt` voice channel (`MethodChannel("<slug>/voice")`)
/// backed by Android `MediaPlayer` with `CONTENT_TYPE_SPEECH`, avoiding external audio plugins.
class AndroidVoiceChannelInjector {
  AndroidVoiceChannelInjector._();

  /// Generates or updates `MainActivity.kt` in the scaffolded Android project.
  ///
  /// Returns `true` when `MainActivity.kt` was written successfully, or `false`
  /// if no `android/` directory exists under [projectRoot].
  static Future<bool> inject({
    required String projectRoot,
    required ProjectConfig config,
  }) async {
    final normalizedRoot = projectRoot.isEmpty
        ? '.'
        : projectRoot.replaceAll('\\', p.separator);
    final androidDir = Directory(p.join(normalizedRoot, 'android'));
    if (!await androidDir.exists()) {
      return false;
    }

    final kotlinRoot = Directory(
      p.join(normalizedRoot, 'android', 'app', 'src', 'main', 'kotlin'),
    );

    File? existingActivity;
    if (await kotlinRoot.exists()) {
      await for (final entity
          in kotlinRoot.list(recursive: true, followLinks: false)) {
        if (entity is File && p.basename(entity.path) == 'MainActivity.kt') {
          existingActivity = entity;
          break;
        }
      }
    }

    final defaultPackage = _resolveDefaultPackage(config);
    var packageName = defaultPackage;

    File targetFile;
    if (existingActivity != null) {
      targetFile = existingActivity;
      try {
        final current = await existingActivity.readAsString();
        final match = RegExp(r'^\s*package\s+([a-zA-Z0-9_.]+)', multiLine: true)
            .firstMatch(current);
        if (match != null && match.group(1) != null) {
          packageName = match.group(1)!;
        }
      } on FileSystemException {
        // Fallback to default package derived from orgId + projectName.
      }
    } else {
      final orgSegments = packageName.split('.');
      targetFile = File(
        p.normalize(
          p.joinAll([kotlinRoot.path, ...orgSegments, 'MainActivity.kt']),
        ),
      );
    }

    final channelName = '${config.projectName}/voice';

    try {
      await targetFile.parent.create(recursive: true);
      await targetFile.writeAsString(
        _buildKotlinSource(
          packageName: packageName,
          channelName: channelName,
        ),
      );
      return true;
    } on FileSystemException {
      return false;
    }
  }

  static String _resolveDefaultPackage(ProjectConfig config) {
    final org = config.orgId.trim().replaceAll(RegExp(r'\.+$'), '');
    final project = config.projectName.trim();
    if (org.isEmpty) return project;
    return '$org.$project';
  }

  static String _buildKotlinSource({
    required String packageName,
    required String channelName,
  }) {
    return '''
package $packageName

import android.media.AudioAttributes
import android.media.MediaPlayer
import io.flutter.FlutterInjector
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val voiceChannelName = "$channelName"
    private var mediaPlayer: MediaPlayer? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, voiceChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "playAsset" -> {
                        val assetPath = call.argument<String>("assetPath")
                        if (assetPath.isNullOrBlank()) {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        val started = playVoiceAsset(assetPath)
                        result.success(started)
                    }
                    "stop" -> {
                        stopPlayback()
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun playVoiceAsset(assetPath: String): Boolean {
        stopPlayback()
        return try {
            val lookupKey = FlutterInjector.instance()
                .flutterLoader()
                .getLookupKeyForAsset(assetPath)
            val descriptor = assets.openFd(lookupKey)
            val player = MediaPlayer()
            player.setAudioAttributes(
                AudioAttributes.Builder()
                    .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                    .setUsage(AudioAttributes.USAGE_ASSISTANT)
                    .build()
            )
            descriptor.use { afd ->
                player.setDataSource(afd.fileDescriptor, afd.startOffset, afd.length)
            }
            player.setOnCompletionListener {
                releasePlayer(it)
            }
            player.setOnErrorListener { mp, _, _ ->
                releasePlayer(mp)
                true
            }
            player.prepare()
            player.start()
            mediaPlayer = player
            true
        } catch (_: Exception) {
            stopPlayback()
            false
        }
    }

    private fun releasePlayer(player: MediaPlayer) {
        try {
            player.reset()
        } catch (_: Exception) {
        }
        try {
            player.release()
        } catch (_: Exception) {
        }
        if (mediaPlayer === player) {
            mediaPlayer = null
        }
    }

    private fun stopPlayback() {
        val current = mediaPlayer ?: return
        mediaPlayer = null
        try {
            if (current.isPlaying) {
                current.stop()
            }
        } catch (_: Exception) {
        }
        releasePlayer(current)
    }

    override fun onDestroy() {
        stopPlayback()
        super.onDestroy()
    }
}
''';
  }
}
