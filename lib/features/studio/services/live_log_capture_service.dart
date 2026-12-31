import '../../../core/localization/app_strings.dart';
import 'error_explainer_service.dart';
import 'warning_hunter_service.dart';

/// Captura em tempo real de warnings/erros do log de debug.
///
/// Enquanto o app roda no aparelho, cada linha do log passa por [ingest].
/// Linhas que são warning/erro são agrupadas por assinatura (mensagem
/// normalizada, sem timestamps/números voláteis), com contagem, primeira
/// e última ocorrência e contexto. O resumão ao vivo ([summary]) alimenta
/// o painel no terminal, e cada item já nasce conectado ao explicador de
/// erros e à caçadora de warnings para buscar a solução dentro do FLRD.
enum LiveLogSeverity { erro, warning, info }

class LiveLogIssue {
  LiveLogIssue({
    required this.signature,
    required this.severity,
    required this.firstLine,
    required this.firstSeenAt,
    required this.context,
    AppLanguage? language,
  })  : lastSeenAt = firstSeenAt,
        language = language ?? AppStrings.current;

  final String signature;
  final LiveLogSeverity severity;

  /// Primeira linha capturada (é a que costuma trazer a stack completa).
  final String firstLine;
  final DateTime firstSeenAt;

  /// Linhas de contexto logo após a primeira ocorrência (stack trace).
  final List<String> context;

  int count = 1;
  DateTime lastSeenAt;

  /// Idioma ativo quando [explanation] e [hunted] foram gerados.
  AppLanguage language;

  /// Explicação do explicador de erros, quando há padrão conhecido.
  ErrorExplanation? explanation;

  /// Warnings da caçadora detectados neste item (correção quando segura).
  List<HuntedWarning> hunted = const [];

  String get titulo => explanation?.titulo ?? _shorten(firstLine);

  static String _shorten(String line) =>
      line.length <= 90 ? line : '${line.substring(0, 90)}…';
}

class LiveLogCaptureService {
  LiveLogCaptureService({
    ErrorExplainerService explainer = const ErrorExplainerService(),
    WarningHunterService hunter = const WarningHunterService(),
  })  : _explainer = explainer,
        _hunter = hunter;

  final ErrorExplainerService _explainer;
  final WarningHunterService _hunter;
  final _issues = <String, LiveLogIssue>{};
  final _recentLines = <String>[];
  LiveLogIssue? _collectingContextFor;
  int _contextRemaining = 0;

  static final _erroRegex = RegExp(
    r'(FLUTTER ERROR|EXCEPTION CAUGHT|E/flutter|FATAL|Unhandled Exception|'
    r'Null check operator|MissingPluginException|PlatformException|'
    r'BUILD FAILED|FAILURE:|Error:|error:)',
  );
  static final _warningRegex = RegExp(
    r'(W/|warning|Warning|deprecated|misconfiguration|'
    r'RenderFlex overflowed|overflowed by|setState\(\) called after dispose)',
  );
  static final _stackLine =
      RegExp(r'^\s*#\d+\s|^\s*at\s|package:|\(.*\.dart:\d+');

  /// Ruído do sistema Android (codecs, mídia, classloader) que não é do
  /// app nem acionável pelo dev — fora do resumão pra não enterrar o que
  /// importa. Validado em sessão real: 30 tipos, quase tudo ruído.
  static final _noiseRegex = RegExp(
    r'W/(VideoCapabilities|AudioCapabilities|cr_VAUtil|cr_media|System|'
    r'ServiceBindIntentUtils)\b|Unsupported (mime|mediaType)|'
    r'Unknown chunk type|ClassLoader referenced unknown path|'
    r'Unrecognized profile/level|Unknown profile:|'
    r'W/Ads.*(Update ad debug logging|Not retrying to fetch app settings|'
    r'Invoke Firebase method|will not integrate with Firebase)|'
    r'W/UserMessagingPlatform.*Metrics',
  );

  /// Atualiza explicações e warnings cacheados para o idioma ativo atual.
  void retranslate() {
    for (final issue in _issues.values) {
      _refreshTranslationsIfNeeded(issue);
    }
  }

  void _refreshTranslationsIfNeeded(LiveLogIssue issue) {
    final activeLanguage = AppStrings.current;
    if (issue.language == activeLanguage) return;
    final lines = [issue.firstLine, ...issue.context];
    issue.explanation = _explainer.explain(lines);
    issue.hunted = _hunter.parse(lines);
    issue.language = activeLanguage;
  }

  /// Resumão ao vivo: erros primeiro, depois mais repetidos.
  List<LiveLogIssue> get summary {
    retranslate();
    final list = _issues.values.toList()
      ..sort((a, b) {
        final bySeverity = a.severity.index.compareTo(b.severity.index);
        if (bySeverity != 0) return bySeverity;
        final byCount = b.count.compareTo(a.count);
        return byCount != 0 ? byCount : b.lastSeenAt.compareTo(a.lastSeenAt);
      });
    return List.unmodifiable(list);
  }

  int get totalOccurrences => _issues.values.fold(0, (sum, i) => sum + i.count);

  void clear() {
    _issues.clear();
    _recentLines.clear();
    _collectingContextFor = null;
  }

  /// Alimenta uma linha do log. Retorna o item criado/atualizado quando a
  /// linha é warning/erro, ou `null` para linha comum.
  LiveLogIssue? ingest(String rawLine, {DateTime? now}) {
    final line = rawLine.trim();
    if (line.isEmpty) return null;
    final at = now ?? DateTime.now();
    _recentLines.add(line);
    if (_recentLines.length > 300) _recentLines.removeAt(0);

    // Contexto (stack trace) logo após a primeira ocorrência.
    if (_collectingContextFor != null && _contextRemaining > 0) {
      if (_stackLine.hasMatch(line)) {
        _collectingContextFor!.context.add(line);
        _contextRemaining--;
        return null;
      }
      _collectingContextFor = null;
    }

    final severity = _erroRegex.hasMatch(line)
        ? LiveLogSeverity.erro
        : _warningRegex.hasMatch(line)
            ? LiveLogSeverity.warning
            : null;
    if (severity == null) return null;
    if (severity == LiveLogSeverity.warning && _noiseRegex.hasMatch(line)) {
      return null;
    }

    final signature = _signature(line);
    final existing = _issues[signature];
    if (existing != null) {
      existing.count++;
      existing.lastSeenAt = at;
      _refreshTranslationsIfNeeded(existing);
      return existing;
    }

    final activeLanguage = AppStrings.current;
    final issue = LiveLogIssue(
      signature: signature,
      severity: severity,
      firstLine: line,
      firstSeenAt: at,
      context: [],
      language: activeLanguage,
    );
    // Conecta ao explicador e à caçadora já no nascimento do item.
    issue.explanation = _explainer.explain([line]);
    issue.hunted = _hunter.parse([line]);
    _issues[signature] = issue;
    _collectingContextFor = issue;
    _contextRemaining = 12;
    return issue;
  }

  /// Reavalia explicação/caça com o contexto completo (stack já coletada).
  void enrich(LiveLogIssue issue) {
    final activeLanguage = AppStrings.current;
    final languageChanged = issue.language != activeLanguage;
    final lines = [issue.firstLine, ...issue.context];
    if (languageChanged || issue.explanation == null) {
      issue.explanation = _explainer.explain(lines);
    }
    if (languageChanged || issue.hunted.isEmpty) {
      issue.hunted = _hunter.parse(lines);
    }
    issue.language = activeLanguage;
  }

  /// Assinatura estável: remove timestamp, prefixos de log e números
  /// voláteis para repetições em loop caírem no mesmo item.
  static String _signature(String line) {
    var s = line
        .replaceAll(RegExp(r'^\[\d{2}:\d{2}:\d{2}\]\s*'), '')
        .replaceAll(RegExp(r'^[IWEF]/flutter\s*\(\s*\d+\):\s*'), '')
        .replaceAll(RegExp(r'\b\d+(\.\d+)?\s*(ms|s|px|%)\b'), '#')
        .replaceAll(RegExp(r'\(\d+\)'), '(#)')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim()
        .toLowerCase();
    if (s.length > 160) s = s.substring(0, 160);
    return s;
  }
}
