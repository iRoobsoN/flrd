import 'dart:convert';

import '../../wizard/models/project_config.dart';
import '../presets/boutique_template_loader.dart';
import '../presets/preset_file_helper.dart';
import 'firebase_functions_scaffold_injector.dart';

/// Generates Cloud Firestore & Firebase Hosting scaffolding files for
/// `PresetType.boutiqueService` (`firebase.json`, `firestore.indexes.json`,
/// hardened `firestore.rules`, optional `.firebaserc`, `lib/config/firebase_tenant_config.dart`,
/// and a compilable `lib/firebase_options.dart` stub).
class FirebaseScaffoldInjector {
  FirebaseScaffoldInjector._();

  static Future<void> inject({
    required String projectRoot,
    required ProjectConfig config,
  }) async {
    final fb = config.firebaseConfig;
    final tenantId = fb.resolvedTenantId(config.projectName);
    final hostingUrl = fb.publicHostingUrl(config.projectName);
    final region =
        fb.region.trim().isEmpty ? 'southamerica-east1' : fb.region.trim();

    const encoder = JsonEncoder.withIndent('  ');

    // 1. firebase.json (Firestore + Hosting SPA rewrite + optional Cloud Functions)
    final firebaseJson = <String, dynamic>{
      'firestore': {
        'rules': 'firestore.rules',
        'indexes': 'firestore.indexes.json',
        'database': '(default)',
        'location': region,
      },
      'hosting': {
        'public': 'build/web',
        'ignore': ['firebase.json', '**/.*', '**/node_modules/**'],
        'rewrites': [
          {'source': '**', 'destination': '/index.html'},
        ],
      },
      if (fb.isMultiTenantSaas && fb.includeCloudFunctions)
        'functions': [
          {
            'source': 'functions',
            'codebase': 'default',
            'runtime': 'nodejs20',
            'ignore': [
              'node_modules',
              '.git',
              'firebase-debug.log',
              'firebase-debug.*.log',
              '*.local',
            ],
            'predeploy': ['npm --prefix "\$RESOURCE_DIR" run build'],
          },
        ],
    };
    await PresetFileHelper.writeFile(
      projectRoot: projectRoot,
      relativePath: 'firebase.json',
      content: '${encoder.convert(firebaseJson)}\n',
    );

    // 2. firestore.indexes.json (client-side sorting within scoped tenant collections)
    await PresetFileHelper.writeFile(
      projectRoot: projectRoot,
      relativePath: 'firestore.indexes.json',
      content: '${encoder.convert({
            'indexes': <dynamic>[],
            'fieldOverrides': <dynamic>[]
          })}\n',
    );

    // 3. firestore.rules (loaded from specialist-authored decoupled template)
    final rulesAsset = fb.authMode == FirebaseAuthMode.productionMultiTenant
        ? 'firebase/firestore.rules.prod.tmpl'
        : 'firebase/firestore.rules.demo.tmpl';
    final rulesTemplate = await BoutiqueTemplateLoader.load(rulesAsset);
    final renderedRules = BoutiqueTemplateLoader.render(
      rulesTemplate,
      {'TENANT_ID': tenantId},
    );
    await PresetFileHelper.writeFile(
      projectRoot: projectRoot,
      relativePath: 'firestore.rules',
      content: renderedRules,
    );

    // 4. .firebaserc (only when user provided a Firebase projectId)
    final cleanProjectId = fb.projectId.trim();
    if (cleanProjectId.isNotEmpty) {
      await PresetFileHelper.writeFile(
        projectRoot: projectRoot,
        relativePath: '.firebaserc',
        content: '${encoder.convert({
              'projects': {'default': cleanProjectId},
            })}\n',
      );
    }

    // 5. lib/config/firebase_tenant_config.dart (survives `flutterfire configure` overwrites)
    final escapedProjectId = _escapeDartString(
      cleanProjectId.isNotEmpty
          ? cleanProjectId
          : tenantId.replaceAll('_', '-'),
    );
    final escapedTenantId = _escapeDartString(tenantId);
    final escapedTenantSlug =
        _escapeDartString(fb.resolvedTenantSlug(config.projectName));
    final escapedHostingUrl = _escapeDartString(hostingUrl);
    final escapedRegion = _escapeDartString(region);
    final isProdMultiTenant = fb.isMultiTenantSaas;

    await PresetFileHelper.writeFile(
      projectRoot: projectRoot,
      relativePath: 'lib/config/firebase_tenant_config.dart',
      content: '''
/// Tenant and hosting constants preserved even after `flutterfire configure`
/// regenerates `lib/firebase_options.dart`.
class FirebaseTenantConfig {
  FirebaseTenantConfig._();

  static const bool cloudSyncEnabled = ${config.boutiqueUsesFirebase};
  static const bool usesFirebaseAuth = ${config.boutiqueUsesFirebaseAuth};
  static const bool productionMultiTenantMode = $isProdMultiTenant;
  static const bool includeSuperAdmin = ${isProdMultiTenant && fb.includeSuperAdmin};
  static const String tenancyModel = '${fb.tenancyModel.id}';
  static const String seedMode = '${config.seedMode.id}';
  static const String billingGateway = '${fb.billingGateway.id}';
  static const String projectId = '$escapedProjectId';
  static const String tenantId = '$escapedTenantId';
  static const String tenantSlug = '$escapedTenantSlug';
  static const String firestoreRegion = '$escapedRegion';
  static const String publicHostingUrl = '$escapedHostingUrl';
}
''',
    );

    // 6. Compilable stub lib/firebase_options.dart when firebase_core is installed
    if (config.boutiqueUsesFirebase) {
      await PresetFileHelper.writeFile(
        projectRoot: projectRoot,
        relativePath: 'lib/firebase_options.dart',
        content: _buildFirebaseOptionsStub(
          projectId: escapedProjectId,
          hostingUrl: escapedHostingUrl,
          orgId: _escapeDartString(config.orgId),
          projectName: _escapeDartString(config.projectName),
        ),
      );
    }

    // 7. Cloud Functions v2 starter (Multi-Tenant SaaS) + bootstrap scripts
    await FirebaseFunctionsScaffoldInjector.inject(
      projectRoot: projectRoot,
      config: config,
    );
  }

  static String _buildFirebaseOptionsStub({
    required String projectId,
    required String hostingUrl,
    required String orgId,
    required String projectName,
  }) {
    return '''
// Placeholder generated by FLRD so the project compiles and runs offline-first
// immediately. Run the command below to connect your real Firebase project:
//
//   flutterfire configure --project=$projectId --platforms=android,web
//
// Then validate rules before deploy:
//   npx -y firebase-tools@latest deploy --only firestore:rules --dry-run

import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;

class DefaultFirebaseOptions {
  DefaultFirebaseOptions._();

  /// Public Firebase Hosting URL used by `ShareLinkDialog` inside mobile APKs.
  static const String publicHostingUrl = '$hostingUrl';

  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      case TargetPlatform.macOS:
      case TargetPlatform.windows:
      case TargetPlatform.linux:
      case TargetPlatform.fuchsia:
        return web;
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'REPLACE_WITH_WEB_API_KEY',
    appId: '1:000000000000:web:0000000000000000000000',
    messagingSenderId: '000000000000',
    projectId: '$projectId',
    authDomain: '$projectId.firebaseapp.com',
    storageBucket: '$projectId.firebasestorage.app',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'REPLACE_WITH_ANDROID_API_KEY',
    appId: '1:000000000000:android:0000000000000000000000',
    messagingSenderId: '000000000000',
    projectId: '$projectId',
    storageBucket: '$projectId.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'REPLACE_WITH_IOS_API_KEY',
    appId: '1:000000000000:ios:0000000000000000000000',
    messagingSenderId: '000000000000',
    projectId: '$projectId',
    storageBucket: '$projectId.firebasestorage.app',
    iosBundleId: '$orgId.$projectName',
  );
}
''';
  }

  static String _escapeDartString(String value) {
    return value
        .replaceAll(r'\', r'\\')
        .replaceAll("'", r"\'")
        .replaceAll(r'$', r'\$');
  }
}
