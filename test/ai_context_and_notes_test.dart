import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import 'package:flrd/features/ai/providers/ai_settings_provider.dart';
import 'package:flrd/features/ai/services/gemini_ai_service.dart';
import 'package:flrd/features/auth/domain/user_account.dart';
import 'package:flrd/features/auth/providers/auth_provider.dart';
import 'package:flrd/features/auth/services/firebase_auth_service.dart';
import 'package:flrd/features/projects/models/registered_project.dart';
import 'package:flrd/features/settings/presentation/settings_and_billing_dialog.dart';
import 'package:flrd/features/studio/domain/screen_material.dart';
import 'package:flrd/features/studio/models/route_node.dart';
import 'package:flrd/features/studio/presentation/widgets/ai_screen_generator_dialog.dart';
import 'package:flrd/features/studio/presentation/widgets/screen_materials_builder.dart';
import 'package:flrd/features/studio/providers/studio_provider.dart';
import 'package:flrd/features/wizard/models/project_config.dart';

class _MockContextHttpClient extends http.BaseClient {
  final Future<http.Response> Function(http.Request request) handler;

  _MockContextHttpClient(this.handler);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final httpRequest = request as http.Request;
    final response = await handler(httpRequest);
    return http.StreamedResponse(
      Stream.value(utf8.encode(response.body)),
      response.statusCode,
      headers: response.headers,
      reasonPhrase: response.reasonPhrase,
    );
  }
}

Future<void> _pumpContextAsync(
  WidgetTester tester, {
  int maxSteps = 100,
}) async {
  await tester.pump();
  for (var i = 0; i < maxSteps; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
    if (find.byType(CircularProgressIndicator).evaluate().isEmpty) {
      break;
    }
  }
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late RegisteredProject dummyProject;

  setUp(() async {
    tempDir =
        await Directory.systemTemp.createTemp('flrd_ai_context_notes_test_');
    dummyProject = RegisteredProject(
      id: 'proj_ai_context_notes',
      name: 'AI Context & Notes App',
      orgId: 'com.flrd.ainotes',
      path: tempDir.path,
      preset: PresetType.saas,
      navigationStyle: NavigationStyle.tabs,
      permissions: const {},
      lastModified: DateTime.now(),
      routeCount: 3,
    );
  });

  tearDown(() async {
    try {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    } catch (_) {}
  });

  const testNode = RouteNode(
    id: 'checkout',
    title: 'CheckoutScreen',
    subtitle: 'Finalização do Pedido',
    path: '/checkout',
    filePath: 'lib/features/checkout/checkout_screen.dart',
    position: Offset(150, 150),
    isProtected: true,
    icon: Icons.shopping_cart_checkout_rounded,
  );

  const List<RouteNode> existingRoutes = [
    RouteNode(
      id: 'home',
      title: 'HomeScreen',
      subtitle: 'Feed Principal',
      path: '/home',
      filePath: 'lib/features/home/home_screen.dart',
      icon: Icons.home_rounded,
      position: Offset(50, 50),
      isProtected: false,
    ),
    RouteNode(
      id: 'profile',
      title: 'ProfileScreen',
      subtitle: 'Configurações de Conta',
      path: '/profile',
      filePath: 'lib/features/profile/profile_screen.dart',
      icon: Icons.person_rounded,
      position: Offset(250, 50),
      isProtected: true,
    ),
  ];

  const sampleDartCode = '''
import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';

class CheckoutScreen extends StatelessWidget {
  const CheckoutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Checkout'),
        leading: const Icon(Icons.arrow_back),
      ),
      body: SingleChildScrollView(
        child: Column(
          children: [
            TextField(
              decoration: InputDecoration(
                labelText: 'Cupom de Desconto',
                hintText: 'PROMO2026',
              ),
            ),
            ElevatedButton(
              onPressed: () {},
              child: const Text('Finalizar Compra'),
            ),
          ],
        ),
      ),
    );
  }
}
''';

  group('1. ScreenMaterialItem.note Serialization and Persistence', () {
    test('Constructor, copyWith, equality and toJson/fromJson preserve note',
        () {
      const itemWithNote = ScreenMaterialItem(
        id: 'mat_test_btn',
        type: ScreenMaterialType.primaryButton,
        label: 'Finalizar Pagamento',
        hint: 'Clique para pagar',
        note:
            'Botão pulsante com gradiente Obsidian e modal de confirmação biométrica',
      );

      expect(itemWithNote.note,
          'Botão pulsante com gradiente Obsidian e modal de confirmação biométrica');
      expect(itemWithNote.displayName, 'Finalizar Pagamento');

      // Test copyWith updating note
      final updatedNote = itemWithNote.copyWith(
        note: 'Nota atualizada com haptic feedback',
      );
      expect(updatedNote.note, 'Nota atualizada com haptic feedback');
      expect(updatedNote.id, itemWithNote.id);

      // Test copyWith without modifying note
      final untouched = itemWithNote.copyWith(label: 'Pagar Agora');
      expect(untouched.note, itemWithNote.note);
      expect(untouched.label, 'Pagar Agora');

      // Test serialization to JSON
      final json = itemWithNote.toJson();
      expect(json['note'],
          'Botão pulsante com gradiente Obsidian e modal de confirmação biométrica');
      expect(json['label'], 'Finalizar Pagamento');
      expect(json['type'], 'primaryButton');

      // Test deserialization from JSON
      final deserialized = ScreenMaterialItem.fromJson(json);
      expect(deserialized.id, itemWithNote.id);
      expect(deserialized.type, itemWithNote.type);
      expect(deserialized.label, itemWithNote.label);
      expect(deserialized.note, itemWithNote.note);
      expect(deserialized, equals(itemWithNote));
    });

    test(
        'ScreenMaterialCodeUpdater and Parser roundtrip component notes in Dart code',
        () {
      const newMaterial = ScreenMaterialItem(
        id: 'mat_security_badge',
        type: ScreenMaterialType.containerCard,
        label: 'Selo de Segurança SSL',
        hint: 'Card com ícone de cadeado e texto de segurança',
        note: 'Efeito de blur glassmorphism 20px com borda translúcida neon',
      );

      final updatedCode = ScreenMaterialCodeUpdater.addMaterialToCode(
        currentCode: sampleDartCode,
        newMaterial: newMaterial,
        screenClassName: 'CheckoutScreen',
        routePath: '/checkout',
        routeTitle: 'CheckoutScreen',
      );

      // Verify that code contains the note comment
      expect(
          updatedCode,
          contains(
              '/// Note: Efeito de blur glassmorphism 20px com borda translúcida neon'));

      // Extract materials back from code and verify note is recovered
      final extractedMaterials = ScreenMaterialParser.extractMaterialsFromCode(
        updatedCode,
        'CheckoutScreen',
      );

      final foundBadge = extractedMaterials.firstWhere(
        (m) =>
            m.label.contains('Selo de Segurança SSL') ||
            m.type == ScreenMaterialType.containerCard,
      );
      expect(foundBadge.note, contains('Efeito de blur glassmorphism'));

      // Update material note in code using helper
      final reUpdatedCode = ScreenMaterialCodeUpdater.updateMaterialNoteInCode(
        currentCode: updatedCode,
        materialId: foundBadge.id,
        note: 'Nota modificada: Suporte a Apple Pay e Google Pay',
        screenClassName: 'CheckoutScreen',
        routePath: '/checkout',
        routeTitle: 'CheckoutScreen',
      );

      expect(
          reUpdatedCode,
          contains(
              '/// Note: Nota modificada: Suporte a Apple Pay e Google Pay'));

      final finalExtracted = ScreenMaterialParser.extractMaterialsFromCode(
        reUpdatedCode,
        'CheckoutScreen',
      );
      final updatedBadge = finalExtracted.firstWhere(
        (m) =>
            m.id == foundBadge.id || m.label.contains('Selo de Segurança SSL'),
      );
      expect(updatedBadge.note,
          'Nota modificada: Suporte a Apple Pay e Google Pay');
    });
  });

  group('2. generateAiEnhancePrompt Navigation Graph and Component Notes', () {
    test(
        'generateAiEnhancePrompt includes app routes and individual component notes',
        () {
      final materials = [
        const ScreenMaterialItem(
          id: 'mat_app_bar',
          type: ScreenMaterialType.appBar,
          label: 'Pagamento Seguro',
          note: 'Barra transparente com botão voltar customizado',
        ),
        const ScreenMaterialItem(
          id: 'mat_pix_btn',
          type: ScreenMaterialType.primaryButton,
          label: 'Gerar QR Code Pix',
          note:
              'Gera Pix dinâmico com countdown de 15 minutos e botão copiar código',
        ),
        const ScreenMaterialItem(
          id: 'mat_subtitle',
          type: ScreenMaterialType.subtitleText,
          label: 'Total a pagar: R\$ 249,90',
        ),
      ];

      final prompt = ScreenMaterialCodeUpdater.generateAiEnhancePrompt(
        testNode,
        materials,
        existingRoutes: existingRoutes,
        preset: PresetType.saas,
      );

      // Assert basic route and architecture context
      expect(prompt, contains('/checkout'));
      expect(prompt, contains('CheckoutScreen'));
      expect(prompt, contains('Finalização do Pedido'));
      expect(prompt, contains('SaaS'));
      expect(prompt, contains('AuthGuard ativado'));

      // Assert navigation graph injection
      expect(prompt, contains('### App Navigation Graph & Available Routes:'));
      expect(prompt, contains('HomeScreen ("/home")'));
      expect(prompt, contains('ProfileScreen ("/profile") [Protegida]'));
      expect(prompt, contains('context.go() ou context.push()'));

      // Assert user notes per component injection
      expect(
          prompt, contains('### User Component Notes & Behavioral Prompts:'));
      expect(
          prompt,
          contains(
              "- Component: Pagamento Seguro -> User Note: 'Barra transparente com botão voltar customizado'"));
      expect(
          prompt,
          contains(
              "- Component: Gerar QR Code Pix -> User Note: 'Gera Pix dinâmico com countdown de 15 minutos e botão copiar código'"));

      // Subtitle without note should not appear in User Component Notes section
      expect(
          prompt,
          isNot(contains(
              "- Component: Total a pagar: R\$ 249,90 -> User Note:")));
    });
  });

  group('3. generateWidgetSpecificPrompt Focused Single Component', () {
    test(
        'generateWidgetSpecificPrompt produces focused snippet prompt without full scaffold',
        () {
      const targetMaterial = ScreenMaterialItem(
        id: 'mat_card_metrics',
        type: ScreenMaterialType.containerCard,
        label: 'Card de Resumo Financeiro',
        note:
            'Gráfico em linha mini sparkline animado com percentual de crescimento em verde neon',
      );

      final prompt = ScreenMaterialCodeUpdater.generateWidgetSpecificPrompt(
        targetMaterial,
        routeNode: testNode,
        existingRoutes: existingRoutes,
        preset: PresetType.saas,
      );

      expect(prompt,
          contains('Gere um widget Flutter completo, reativo e elegante'));
      expect(prompt, contains('Card de Resumo Financeiro'));
      expect(prompt, contains('Glass Card'));
      expect(prompt,
          contains('Contexto da Tela: Rota "/checkout" (CheckoutScreen)'));
      expect(prompt, contains('Arquitetura do Projeto: SaaS'));
      expect(
          prompt,
          contains(
              '### Instrução Comportamental do Usuário (Nota Específica):'));
      expect(
          prompt,
          contains(
              'Gráfico em linha mini sparkline animado com percentual de crescimento em verde neon'));
      expect(prompt, contains('Requisitos do Widget:'));
      expect(prompt, contains('Obsidian Glass Design System'));
      expect(
          prompt,
          contains(
              'Auto-contido: Deve ser um widget pronto para ser embutido'));
    });
  });

  group(
      '4. AiScreenGeneratorDialog Plan Status, Credits, and Single-Widget Mode',
      () {
    Widget buildTestApp({
      required Widget child,
      List<Override> overrides = const [],
    }) {
      return ProviderScope(
        overrides: overrides,
        child: MaterialApp(
          home: Scaffold(body: child),
        ),
      );
    }

    testWidgets(
        'Displays current plan and honest BYOK status without Pro Cloud',
        (tester) async {
      const proUser = UserAccount(
        uid: 'user_pro_verifier',
        email: 'verifier@flrd.dev',
        displayName: 'Verifier Pro',
        subscriptionTier: SubscriptionTier.studioPro,
        aiCreditsRemaining: 185,
        aiCreditsTotal: 200,
      );

      final sessionFile =
          '${tempDir.path}${Platform.pathSeparator}session_verifier_${DateTime.now().microsecondsSinceEpoch}.json';
      final mockAuthService = FirebaseAuthService(
        sessionFilePath: sessionFile,
        mockMode: true,
      );

      await tester.pumpWidget(
        buildTestApp(
          child: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () =>
                  AiScreenGeneratorDialog.show(context, dummyProject),
              child: const Text('Open Generator'),
            ),
          ),
          overrides: [
            firebaseAuthServiceProvider.overrideWithValue(mockAuthService),
            authProvider.overrideWith((ref) {
              final notifier = AuthNotifier(
                authService: mockAuthService,
                ref: ref,
                autoRestore: false,
              );
              notifier.updateUser(proUser);
              return notifier;
            }),
          ],
        ),
      );

      await tester.tap(find.text('Open Generator'));
      await tester.pumpAndSettle();

      expect(find.text('⭐ FLRD Studio Pro'), findsOneWidget);
      expect(find.text('Unlimited Quota / Free BYOK'), findsOneWidget);
      expect(find.text('🔑 Gemini (BYOK) key required'), findsOneWidget);
      expect(find.text('⚡ FLRD Pro Cloud'), findsNothing);
      expect(find.text('⚡ Manage Plan / Subscription'), findsOneWidget);
    });

    testWidgets('Shows "Gerenciar Plano / Inscrição" button opening settings',
        (tester) async {
      await tester.pumpWidget(
        buildTestApp(
          child: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () =>
                  AiScreenGeneratorDialog.show(context, dummyProject),
              child: const Text('Open Generator'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Generator'));
      await tester.pumpAndSettle();

      final manageBtn = find.text('⚡ Manage Plan / Subscription');
      expect(manageBtn, findsOneWidget);
      await tester.tap(manageBtn);
      await tester.pumpAndSettle();

      expect(find.byType(SettingsAndBillingDialog), findsOneWidget);
    });

    testWidgets(
        'Consumes 0 credits and shows error when BYOK key is unconfigured',
        (tester) async {
      const proUser = UserAccount(
        uid: 'user_pro_charge',
        email: 'charge@flrd.dev',
        subscriptionTier: SubscriptionTier.studioPro,
        aiCreditsRemaining: 185,
        aiCreditsTotal: 200,
      );

      final sessionFile =
          '${tempDir.path}${Platform.pathSeparator}session_charge_${DateTime.now().microsecondsSinceEpoch}.json';
      final mockAuthService = FirebaseAuthService(
        sessionFilePath: sessionFile,
        mockMode: true,
      );

      late AuthNotifier authNotifier;

      await tester.pumpWidget(
        buildTestApp(
          child: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () =>
                  AiScreenGeneratorDialog.show(context, dummyProject),
              child: const Text('Open Generator'),
            ),
          ),
          overrides: [
            firebaseAuthServiceProvider.overrideWithValue(mockAuthService),
            authProvider.overrideWith((ref) {
              authNotifier = AuthNotifier(
                authService: mockAuthService,
                ref: ref,
                autoRestore: false,
              );
              authNotifier.updateUser(proUser);
              return authNotifier;
            }),
          ],
        ),
      );

      await tester.tap(find.text('Open Generator'));
      await tester.pumpAndSettle();

      expect(authNotifier.state.creditsRemaining, equals(185));

      final generateBtn = find.byKey(const Key('generate_screen_button'));
      await tester.ensureVisible(generateBtn);
      await tester.tap(generateBtn);
      await tester.pumpAndSettle();

      expect(authNotifier.state.creditsRemaining, equals(185));
      expect(
          find.byKey(const ValueKey('dialog_ai_error_banner')), findsOneWidget);
      expect(
        find.textContaining('Gemini (BYOK) key required'),
        findsAtLeastNWidgets(2),
      );
    });

    testWidgets(
        'New Screen Plan-First exposes 1-click Rollback and blocks RouteNode when flutter analyze fails',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      File(p.join(tempDir.path, 'pubspec.yaml')).writeAsStringSync('''
name: ai_notes_demo
version: 1.0.0+1
environment:
  sdk: ">=3.2.0 <4.0.0"
dependencies:
  flutter:
    sdk: flutter
''');

      const brokenScreenCode = '''import 'package:flutter/material.dart';

class PaymentScreen extends StatelessWidget {
  const PaymentScreen({super.key});
  @override
  Widget build(BuildContext context) => Text(UndefinedSymbol.value);
}
''';

      final mockClient = _MockContextHttpClient((request) async {
        final body = request.body;
        if (body.contains('"patches"') || body.contains('UndefinedSymbol')) {
          return http.Response(
            jsonEncode({
              'candidates': [
                {
                  'content': {
                    'parts': [
                      {'text': 'Sem correção automática possível.'},
                    ],
                  },
                },
              ],
            }),
            200,
          );
        }
        return http.Response(
          jsonEncode({
            'candidates': [
              {
                'content': {
                  'parts': [
                    {'text': '```dart\n$brokenScreenCode\n```'},
                  ],
                },
              },
            ],
          }),
          200,
        );
      });

      Future<ProcessResult> failingRunner(
        String exe,
        List<String> args, {
        String? workingDirectory,
      }) async {
        return ProcessResult(
          1,
          1,
          "  error • Undefined name 'UndefinedSymbol' • lib/features/payment/presentation/paymentscreen.dart:6:41 • undefined_identifier\n",
          '',
        );
      }

      final container = ProviderContainer(
        overrides: [
          aiSettingsProvider.overrideWith(
            (ref) => AiSettingsNotifier.inMemory(
              const AiSettingsState(apiKey: 'AIzaContextVerifyKey'),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () => AiScreenGeneratorDialog.show(
                    context,
                    dummyProject,
                    aiHttpClient: mockClient,
                    verificationProcessRunner: failingRunner,
                  ),
                  child: const Text('Open Generator'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Generator'));
      await tester.pumpAndSettle();

      final initialNodes = container.read(studioProvider).nodes.length;

      await tester
          .ensureVisible(find.byKey(const Key('generate_screen_button')));
      await tester.tap(find.byKey(const Key('generate_screen_button')));
      await _pumpContextAsync(tester);

      expect(find.byKey(const ValueKey('dialog_plan_preview_card')),
          findsOneWidget);

      await tester.ensureVisible(
        find.byKey(const Key('dialog_apply_and_verify_screen_button')),
      );
      await tester.tap(
        find.byKey(const Key('dialog_apply_and_verify_screen_button')),
      );
      await _pumpContextAsync(tester);

      // RouteNode must NOT be added when analyzer fails
      expect(container.read(studioProvider).nodes.length, equals(initialNodes));
      expect(find.text('⚠️ Analyzer found 1 error(s)'), findsOneWidget);

      final rollbackBtn = find.byKey(const ValueKey('dialog_rollback_button'));
      expect(rollbackBtn, findsOneWidget);
      await tester.ensureVisible(rollbackBtn);
      await tester.tap(rollbackBtn);
      await _pumpContextAsync(tester);

      expect(find.text('↩️ Changes reverted from backup'), findsOneWidget);
      expect(
        File(p.join(tempDir.path,
                'lib/features/payment/presentation/paymentscreen.dart'))
            .existsSync(),
        isFalse,
      );
    });

    testWidgets('Supports single-widget generation mode (targetMaterial)',
        (tester) async {
      const material = ScreenMaterialItem(
        id: 'mat_single_widget',
        type: ScreenMaterialType.switchTile,
        label: 'Notificações Push',
        note:
            'Switch com som suave ao alternar e salvamento local no SharedPreferences',
      );

      await tester.pumpWidget(
        buildTestApp(
          child: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => AiScreenGeneratorDialog.show(
                context,
                dummyProject,
                targetMaterial: material,
              ),
              child: const Text('Open Widget Generator'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Widget Generator'));
      await tester.pumpAndSettle();

      // Verify title switches to target material name
      expect(find.text('Refine Widget with AI: Notificações Push'),
          findsOneWidget);

      // Verify action button changes to widget refinement
      expect(find.text('✨ Refine and Inject Widget'), findsOneWidget);

      // Verify prompt contains note and target material
      final textField = tester.widget<TextField>(
        find.byWidgetPredicate(
          (w) => w is TextField && (w.maxLines == 4),
        ),
      );
      expect(textField.controller?.text, contains('Notificações Push'));
      expect(textField.controller?.text, contains('SharedPreferences'));
    });
  });

  group('5. ScreenMaterialsBuilder Note Workflow & Focused AI Refinement', () {
    testWidgets('Adding, editing, and clearing a note on a material',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      String currentCode = sampleDartCode;

      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) {
            return MaterialApp(
              home: Scaffold(
                body: SingleChildScrollView(
                  child: ScreenMaterialsBuilder(
                    node: testNode,
                    project: dummyProject,
                    currentCode: currentCode,
                    onCodeChanged: (newCode) =>
                        setState(() => currentCode = newCode),
                  ),
                ),
              ),
            );
          },
        ),
      );
      await tester.pumpAndSettle();

      // 1. Initial note button exists
      final noteButton = find.byKey(const ValueKey('material_note_button_0'));
      expect(noteButton, findsOneWidget);

      // 2. Open note dialog
      await tester.tap(noteButton);
      await tester.pumpAndSettle();

      expect(find.text('Widget Note / Prompt'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('material_note_text_field')),
        'Campo com máscara de cupom e validação assíncrona',
      );
      await tester.pumpAndSettle();

      // 3. Save note
      await tester.tap(find.byKey(const ValueKey('material_note_dialog_save')));
      await tester.pumpAndSettle();

      // 4. Assert note card and text
      expect(
          find.byKey(const ValueKey('material_note_card_0')), findsOneWidget);
      expect(find.text('"Campo com máscara de cupom e validação assíncrona"'),
          findsOneWidget);

      // 5. Assert Refine AI button is visible
      expect(
          find.byKey(const ValueKey('material_ai_refine_0')), findsOneWidget);

      // 6. Edit note
      await tester.tap(find.byKey(const ValueKey('material_note_edit_0')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('material_note_text_field')),
        'Nota editada com foco automático',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('material_note_dialog_save')));
      await tester.pumpAndSettle();

      expect(find.text('"Nota editada com foco automático"'), findsOneWidget);

      // 7. Clear note
      await tester.tap(find.byKey(const ValueKey('material_note_clear_0')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('material_note_card_0')), findsNothing);
      expect(
          find.byKey(const ValueKey('material_note_button_0')), findsOneWidget);
    });

    testWidgets(
        'Clicking [✨ Refinar este Widget com IA] triggers focused dialog',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      String currentCode = sampleDartCode;

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: ScreenMaterialsBuilder(
                  node: testNode,
                  project: dummyProject,
                  currentCode: currentCode,
                  onCodeChanged: (newCode) => currentCode = newCode,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Add a note to the material to expose [✨ Refinar este Widget com IA]
      await tester.tap(find.byKey(const ValueKey('material_note_button_0')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('material_note_text_field')),
        'Botão com shimmer e gradiente roxo',
      );
      await tester.tap(find.byKey(const ValueKey('material_note_dialog_save')));
      await tester.pumpAndSettle();

      // Tap [✨ Refinar este Widget com IA]
      final refineBtn = find.byKey(const ValueKey('material_ai_refine_0'));
      expect(refineBtn, findsOneWidget);
      await tester.tap(refineBtn);
      await tester.pumpAndSettle();

      // Verify that AiScreenGeneratorDialog opens in widget mode
      expect(find.byType(AiScreenGeneratorDialog), findsOneWidget);
      expect(find.textContaining('Refine Widget with AI:'), findsOneWidget);
      expect(find.text('✨ Refine and Inject Widget'), findsOneWidget);
    });
  });

  group('6. Note-Driven Synthesis and Prompt Leakage Prevention Tests', () {
    test(
        'synthesizeScreenCode produces valid Dart code without syntax errors when given a complex multi-line prompt containing "###", "Descrição do fluxo:", etc.',
        () {
      const fullPrompt = '''
Crie uma tela Flutter profissional e completa para a rota "/billing/invoices" (Faturas).
Descrição do fluxo: Histórico de faturamento e download de notas fiscais em PDF.
Preset de Arquitetura: saas (SaaS Full-Stack).
### App Navigation Graph & Available Routes:
- Início ("/home"): Dashboard
- Perfil ("/profile"): Configurações
### User Component Notes & Behavioral Prompts:
- Component: Tabela de Faturas -> User Note: 'paginação de 10 itens com skeleton loading'
- Component: Baixar Tudo -> User Note: 'exportar arquivo zip compactado'
''';

      final code = GeminiAiService.synthesizeScreenCode(
        screenClassName: 'InvoicesScreen',
        routePath: '/billing/invoices',
        prompt: fullPrompt,
        preset: PresetType.saas,
      );

      // Verify compilable structure
      expect(code, contains("import 'package:flutter/material.dart';"));
      expect(code, contains('class InvoicesScreen extends StatefulWidget'));
      expect(code,
          contains('class _InvoicesScreenState extends State<InvoicesScreen>'));
      expect(code, contains('class AppColors'));

      // Verify that multi-line markdown was placed entirely in Dart comments
      expect(code, contains('/// Crie uma tela Flutter profissional'));
      expect(
          code, contains('/// Descrição do fluxo: Histórico de faturamento'));
      expect(
          code, contains('/// ### App Navigation Graph & Available Routes:'));
      expect(
          code, contains('/// ### User Component Notes & Behavioral Prompts:'));

      // Validate balanced syntax tokens
      final openBraces = RegExp(r'\{').allMatches(code).length;
      final closeBraces = RegExp(r'\}').allMatches(code).length;
      expect(openBraces, equals(closeBraces));

      final openParens = RegExp(r'\(').allMatches(code).length;
      final closeParens = RegExp(r'\)').allMatches(code).length;
      expect(openParens, equals(closeParens));
    });

    test(
        'synthesizeScreenCode NEVER contains the full raw prompt in any Text(...) widget',
        () {
      const fullPrompt = '''
Crie uma tela Flutter profissional e completa para a rota "/analytics/performance".
Descrição do fluxo: Visão detalhada de conversões e funil de vendas.
Preset de Arquitetura: saas (SaaS Full-Stack).
### App Navigation Graph & Available Routes:
- Home ("/home")
- Checkout ("/checkout")
### User Component Notes & Behavioral Prompts:
- Component: Gráfico -> User Note: 'gráfico de funil 3D'
''';

      final code = GeminiAiService.synthesizeScreenCode(
        screenClassName: 'PerformanceScreen',
        routePath: '/analytics/performance',
        prompt: fullPrompt,
        preset: PresetType.saas,
      );

      // Raw prompt strings must not be dumped into Text widgets
      expect(code.contains("Text('$fullPrompt')"), isFalse);
      expect(code.contains('Text("""$fullPrompt""")'), isFalse);
      expect(code.contains("Text('''$fullPrompt''')"), isFalse);

      // Ensure no raw markdown or header leak inside Text widgets
      expect(RegExp(r'Text\s*\([^)]*###[^)]*\)').hasMatch(code), isFalse);
      expect(RegExp(r'Text\s*\([^)]*Descrição do fluxo:[^)]*\)').hasMatch(code),
          isFalse);

      // Clean extracted description must be rendered instead
      expect(
          code, contains('Visão detalhada de conversões e funil de vendas.'));
    });

    test(
        'synthesizeScreenCode respects user notes: dynamic title cycling ("trocando de nome aleatoriamente")',
        () {
      const materials = [
        ScreenMaterialItem(
          id: 'mat_app_bar_dynamic',
          type: ScreenMaterialType.appBar,
          label: 'Título Mágico',
          note: 'trocando de nome aleatoriamente ao clicar',
        ),
      ];

      final code = GeminiAiService.synthesizeScreenCode(
        screenClassName: 'MagicScreen',
        routePath: '/magic',
        prompt: 'Tela mágica com dynamic title.',
        preset: PresetType.saas,
        materials: materials,
      );

      expect(code, contains('int _titleIndex = 0;'));
      expect(code, contains('final List<String> _titles = const ['));
      expect(code, contains("'Magic',"));
      expect(code, contains("'Explorar',"));
      expect(code, contains("'Novidades',"));
      expect(code, contains("'Destaques',"));
      expect(
          code, contains('_titleIndex = (_titleIndex + 1) % _titles.length;'));
      expect(code, contains('Icons.shuffle_rounded'));
    });

    test(
        'synthesizeScreenCode respects user notes: centered alignment ("centralizado no meio da tela")',
        () {
      const materials = [
        ScreenMaterialItem(
          id: 'mat_center',
          type: ScreenMaterialType.containerCard,
          label: 'Apresentação',
          note: 'conteúdo centralizado no meio da tela',
        ),
      ];

      final code = GeminiAiService.synthesizeScreenCode(
        screenClassName: 'CenterIntroScreen',
        routePath: '/center-intro',
        prompt: 'Tela de introdução.',
        preset: PresetType.saas,
        materials: materials,
      );

      expect(code, contains('crossAxisAlignment: CrossAxisAlignment.center'));
      expect(code, contains('textAlign: TextAlign.center'));
      expect(code, contains('Center(child:'));
    });

    test(
        'synthesizeScreenCode respects user notes: color switching state ("trocar de cor")',
        () {
      const materials = [
        ScreenMaterialItem(
          id: 'mat_btn_color',
          type: ScreenMaterialType.primaryButton,
          label: 'Alternar Tema',
          note: 'botão para trocar de cor',
        ),
      ];

      final code = GeminiAiService.synthesizeScreenCode(
        screenClassName: 'ThemeToggleScreen',
        routePath: '/theme-toggle',
        prompt: 'Tela com botão dinâmico.',
        preset: PresetType.saas,
        materials: materials,
      );

      expect(code, contains('Color _buttonColor = AppColors.primary;'));
      expect(
          code,
          contains(
              '_buttonColor = _buttonColor == AppColors.primary ? AppColors.secondary : AppColors.primary;'));
      expect(code, contains('backgroundColor: _buttonColor'));
    });
  });
}
