import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flrd/core/config/monetization_config.dart';
import 'package:flrd/core/window/custom_titlebar.dart';
import 'package:flrd/features/ai/providers/ai_settings_provider.dart';
import 'package:flrd/features/settings/presentation/settings_and_billing_dialog.dart';

void main() {
  group('MonetizationConfig Tests', () {
    test('Contains only real donation endpoints (Pix, PayPal, GitHub)', () {
      expect(
        MonetizationConfig.pixKey,
        equals('robson.dv14@gmail.com'),
      );
      expect(
        MonetizationConfig.payPalUrl,
        equals(
          'https://www.paypal.com/cgi-bin/webscr?cmd=_donations&business=robson.dv14@gmail.com&currency_code=USD',
        ),
      );
      expect(
        MonetizationConfig.githubSponsorsUrl,
        equals('https://github.com/sponsors/iRoobsoN'),
      );
      expect(
        MonetizationConfig.googleAiStudioUrl,
        equals('https://aistudio.google.com/app/apikey'),
      );
    });
  });

  group('SettingsAndBillingDialog Widget Tests', () {
    testWidgets('Renders all 3 tabs and header correctly',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SettingsAndBillingDialog(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Check Header
      expect(find.text('Settings & Billing'), findsOneWidget);
      expect(
        find.text(
            'Manage AI keys, FLRD subscriptions, and project sponsorships'),
        findsOneWidget,
      );

      // Check Tabs exist
      expect(find.text('Artificial Intelligence (AI)'), findsOneWidget);
      expect(find.text('Plan & Billing'), findsOneWidget);
      expect(find.text('Support Project'), findsOneWidget);
    });

    testWidgets('Tab 1 (IA): Saves Gemini API key into aiSettingsProvider',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(
              body: SettingsAndBillingDialog(initialTabIndex: 0),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify BYOK section elements
      expect(find.text('Bring Your Own Key (BYOK) — Google Gemini'),
          findsOneWidget);
      expect(find.text('Gemini API Key (Google AI Studio)'), findsOneWidget);
      expect(find.text('Get Free Key at Google AI Studio'), findsOneWidget);
      expect(find.text('Save API Key'), findsOneWidget);

      // Enter a new API Key
      final textFieldFinder = find.byType(TextField);
      expect(textFieldFinder, findsOneWidget);

      await tester.enterText(textFieldFinder, 'AIzaSy_test_key_12345');
      await tester.pump();

      // Tap Save
      await tester.tap(find.text('Save API Key'));
      await tester.pumpAndSettle();

      // Verify that provider received the key
      expect(container.read(aiSettingsProvider).apiKey,
          equals('AIzaSy_test_key_12345'));
      expect(container.read(aiSettingsProvider).hasApiKey, isTrue);

      // Verify feedback SnackBar
      expect(find.text('Gemini API Key saved successfully!'), findsOneWidget);
    });

    testWidgets(
        'Tab 2 (Plano & Assinatura): honest free/open-source card, no fake plans',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SettingsAndBillingDialog(initialTabIndex: 1),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('free and open source'), findsOneWidget);
      expect(find.text('FLRD Starter'), findsNothing);
      expect(find.text('FLRD Studio Pro'), findsNothing);
      expect(find.textContaining('Subscribe'), findsNothing);
      expect(find.text('Activate License'), findsNothing);
    });

    testWidgets('Tab 3 (Apoiar Projeto): Shows Pix key and Copy button',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SettingsAndBillingDialog(initialTabIndex: 2),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify open source support section
      expect(find.text('Support Independent Development'), findsOneWidget);
      expect(find.text('PIX (Brazil)'), findsOneWidget);
      expect(find.text('robson.dv14@gmail.com'), findsOneWidget);
      expect(find.text('Copy Key'), findsOneWidget);

      // Verify PayPal and GitHub cards
      expect(find.text('PayPal (Global)'), findsOneWidget);
      expect(find.text('GitHub Sponsors (@iRoobsoN)'), findsOneWidget);

      // Tap Copiar Chave
      await tester.tap(find.text('Copy Key'));
      await tester.pumpAndSettle();

      expect(
        find.text('Pix key copied successfully: robson.dv14@gmail.com'),
        findsOneWidget,
      );
    });

    testWidgets(
        'CustomTitleBar opens SettingsAndBillingDialog when Settings button is pressed',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  CustomTitleBar(),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Locate the settings icon button
      final settingsButton = find.byIcon(Icons.settings_rounded);
      expect(settingsButton, findsOneWidget);

      // Tap settings button
      await tester.tap(settingsButton);
      await tester.pumpAndSettle();

      // Verify dialog is opened
      expect(find.byType(SettingsAndBillingDialog), findsOneWidget);
      expect(find.text('Settings & Billing'), findsOneWidget);

      // Close the dialog
      expect(find.byTooltip('Close'), findsOneWidget);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();

      // Verify dialog is dismissed
      expect(find.byType(SettingsAndBillingDialog), findsNothing);
    });
  });
}
