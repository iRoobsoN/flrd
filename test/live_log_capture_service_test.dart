import 'package:flrd/features/studio/services/live_log_capture_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('LiveLogCaptureService', () {
    test('agrupa repetições em loop num item só com contagem', () {
      final capture = LiveLogCaptureService();
      for (var i = 0; i < 5; i++) {
        capture.ingest(
          '[21:09:2$i] I/flutter: FLUTTER ERROR: Null check operator '
          'used on a null value',
        );
      }
      expect(capture.summary, hasLength(1));
      expect(capture.summary.first.count, 5);
      expect(capture.summary.first.severity, LiveLogSeverity.erro);
      expect(capture.summary.first.explanation, isNotNull);
    });

    test('coleta stack trace como contexto da primeira ocorrência', () {
      final capture = LiveLogCaptureService();
      capture.ingest('FLUTTER ERROR: Null check operator used on a null value');
      capture.ingest('#0 WidgetInspectorService (widget_inspector.dart:884)');
      capture
          .ingest('#1 BindingBase.registerServiceExtension (binding.dart:961)');
      expect(capture.summary.first.context, hasLength(2));
    });

    test('warning do UMP é capturado e reconhecido pela caçadora', () {
      final capture = LiveLogCaptureService();
      capture.ingest(
        'W/Ads: Publisher misconfiguration: no form(s) configured '
        'for the input app ID',
      );
      expect(capture.summary, hasLength(1));
      expect(capture.summary.first.severity, LiveLogSeverity.warning);
      expect(capture.summary.first.hunted, isNotEmpty);
    });

    test('linha comum não vira item e resumão ordena por contagem', () {
      final capture = LiveLogCaptureService();
      expect(capture.ingest('Launching lib/main.dart on SM S938B'), isNull);
      capture.ingest('FLUTTER ERROR: algo quebrou');
      capture.ingest('FLUTTER ERROR: algo quebrou');
      capture.ingest('RenderFlex overflowed by 12 pixels');
      expect(capture.summary.first.count, 2);
      expect(capture.totalOccurrences, 3);
    });
  });
}
