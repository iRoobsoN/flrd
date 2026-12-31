// Explicador de erros do FLRD.
//
// Classifica localmente (sem IA e sem rede) os erros mais comuns de
// build/run do Flutter a partir das linhas do terminal, e devolve uma
// explicação em pt-BR: o que é, onde está, causa provável e como corrigir.
//
// Quando nenhum padrão conhecido casa, retorna `null` — nesse caso quem
// chama pode cair para o diagnóstico com IA (Gemini BYOK) já existente.
import '../../../core/localization/app_strings.dart';
import 'native_crash_service.dart';

class ErrorExplanation {
  const ErrorExplanation({
    required this.id,
    required this.titulo,
    required this.tipo,
    required this.onde,
    required this.causaProvavel,
    required this.comoCorrigir,
    this.comandoSugerido,
    this.trechoDoLog,
    this.keepRules = const [],
  });

  /// Identificador estável do padrão (ex.: `gradle_plugin_nao_encontrado`).
  final String id;

  /// Título curto em pt-BR (ex.: "Plugin do Gradle não encontrado").
  final String titulo;

  /// Fase/tipo do erro (ex.: "Build Android (Gradle)", "Runtime").
  final String tipo;

  /// Onde o erro está: arquivo/linha ou subsistema, quando identificável.
  final String onde;

  /// Causa provável em linguagem simples.
  final String causaProvavel;

  /// Passos de correção, um por linha.
  final String comoCorrigir;

  /// Comando que o usuário pode rodar no terminal, quando aplicável.
  final String? comandoSugerido;

  /// Linha do log que casou com o padrão (evidência).
  final String? trechoDoLog;

  /// Keep rules de correção automática segura (crash nativo/R8), quando
  /// houver. A UI oferece "Apply fix" com confirmação; nunca silencioso.
  final List<String> keepRules;

  bool get hasAutoFix => keepRules.isNotEmpty;
}

class ErrorExplainerService {
  const ErrorExplainerService();

  /// Analisa as linhas do log (mais recentes por último) e retorna a
  /// explicação do primeiro padrão conhecido encontrado, ou `null`.
  ErrorExplanation? explain(List<String> logLines) {
    if (logLines.isEmpty) return null;

    // Crash nativo conhecido (release/R8) tem prioridade: é o erro que
    // fecha o app antes da primeira tela e não aparece em debug.
    final native = const NativeCrashMatcher().match(logLines);
    if (native != null) {
      return ErrorExplanation(
        id: native.signature.id,
        titulo: native.signature.title(),
        tipo: tr(
          'Crash nativo (release)',
          'Native crash (release)',
          'Fallo nativo (release)',
        ),
        onde: tr(
          'Na inicialização do Android, antes do código Dart rodar '
              '(App Startup / ContentProvider).',
          'During Android initialization, before any Dart code runs '
              '(App Startup / ContentProvider).',
          'Durante la inicialización de Android, antes de que se ejecute código Dart '
              '(App Startup / ContentProvider).',
        ),
        causaProvavel: native.signature.cause(),
        comoCorrigir: native.signature.fixSteps(),
        trechoDoLog: native.evidence.isEmpty ? null : native.evidence,
        keepRules: native.keepRules,
      );
    }

    final joined = logLines.join('\n');

    for (final pattern in _patterns) {
      final match = pattern.regex.firstMatch(joined);
      if (match != null) {
        return pattern.build(match, _evidenceLine(logLines, pattern.regex));
      }
    }
    return null;
  }

  /// Evidência = PRIMEIRA ocorrência do erro (é ela que tem a stack trace
  /// completa; repetições em loop costumam vir resumidas), seguida das
  /// linhas de stack trace logo abaixo dela, quando existirem.
  String? _evidenceLine(List<String> lines, RegExp regex) {
    for (var i = 0; i < lines.length; i++) {
      if (!regex.hasMatch(lines[i])) continue;
      final buffer = StringBuffer(lines[i].trim());
      var stackLines = 0;
      for (var j = i + 1; j < lines.length && stackLines < 12; j++) {
        final next = lines[j].trim();
        final isStack = next.startsWith('#') ||
            next.contains('.dart:') ||
            next.startsWith('STACK') ||
            next.contains('EXCEPTION CAUGHT') ||
            next.contains('Caused by:') ||
            next.contains('AndroidRuntime:');
        if (!isStack) break;
        buffer.writeln();
        buffer.write(next);
        stackLines++;
      }
      final repetitions =
          lines.where((line) => regex.hasMatch(line)).length - 1;
      if (repetitions > 0) {
        buffer.writeln();
        buffer.write(tr(
            '(repetiu mais $repetitions vez(es) no log)',
            '(repeated $repetitions more time(s) in the log)',
            '(se repitió $repetitions vez/veces más en el log)'));
      }
      return buffer.toString();
    }
    return null;
  }
}

class _ErrorPattern {
  const _ErrorPattern(this.regex, this.build);
  final RegExp regex;
  final ErrorExplanation Function(RegExpMatch match, String? evidence) build;
}

final List<_ErrorPattern> _patterns = [
  // Plugin do Gradle não resolvido (o caso do Hero em 2026-12-17).
  _ErrorPattern(
    RegExp(
      r"Plugin \[id: '([^']+)'(?:, version: '([^']+)')?\] was not found",
    ),
    (m, evidence) => ErrorExplanation(
      id: 'gradle_plugin_nao_encontrado',
      titulo: tr('Plugin do Gradle não encontrado', 'Gradle plugin not found',
          'Plugin de Gradle no encontrado'),
      tipo: tr('Build Android (Gradle)', 'Android build (Gradle)',
          'Compilación Android (Gradle)'),
      onde: tr(
          'Na resolução de plugins do Gradle, antes de compilar o app. '
              'Plugin: ${m.group(1)}${m.group(2) != null ? ' ${m.group(2)}' : ''}.',
          'During Gradle plugin resolution, before compiling the app. '
              'Plugin: ${m.group(1)}${m.group(2) != null ? ' ${m.group(2)}' : ''}.',
          'Durante la resolución de plugins de Gradle, antes de compilar la app. '
              'Plugin: ${m.group(1)}${m.group(2) != null ? ' ${m.group(2)}' : ''}.'),
      causaProvavel: tr(
          'O Gradle não conseguiu baixar o plugin do repositório central. '
              'Isso costuma ser rede instável/bloqueada ou cache do Gradle '
              'vazio/incompleto neste PC (comum na primeira compilação Android '
              'com uma versão nova do Flutter). Não é erro do código do app.',
          'Gradle could not download the plugin from the central repository. '
              'This is usually an unstable/blocked network or an empty/incomplete '
              'Gradle cache on this PC (common on the first Android build '
              'with a new Flutter version). It is not an error in the app code.',
          'Gradle no pudo descargar el plugin del repositorio central. '
              'Suele deberse a una red inestable/bloqueada o a una caché de Gradle '
              'vacía/incompleta en esta PC (común en la primera compilación de Android '
              'con una versión nueva de Flutter). No es un error del código de la app.'),
      comoCorrigir: tr(
        '1. Confira a internet deste PC e tente lançar de novo.\n'
            '2. Se repetir, rode flutter clean e flutter pub get, e relance.\n'
            '3. Persistindo, apague a pasta de cache do Gradle '
            '(%USERPROFILE%\\.gradle\\caches) e relance — o próximo build '
            'baixa tudo de novo e pode demorar.',
        '1. Check this PC internet connection and try launching again.\n'
            '2. If it repeats, run flutter clean and flutter pub get, then relaunch.\n'
            '3. If it persists, delete the Gradle cache folder '
            '(%USERPROFILE%\\.gradle\\caches) and relaunch — the next build '
            'downloads everything again and may take a while.',
        '1. Verifica la conexión a internet de esta PC e intenta lanzar de nuevo.\n'
            '2. Si se repite, ejecuta flutter clean y flutter pub get, y vuelve a lanzar.\n'
            '3. Si persiste, elimina la carpeta de caché de Gradle '
            '(%USERPROFILE%\\.gradle\\caches) y vuelve a lanzar — la próxima compilación '
            'descargará todo de nuevo y puede tardar.',
      ),
      comandoSugerido: 'flutter clean && flutter pub get',
      trechoDoLog: evidence,
    ),
  ),

  // Dependência Dart/Flutter não resolvida no pub.
  _ErrorPattern(
    RegExp(
      r"(version solving failed|Because .* depends on .* which doesn't match any versions|pub get failed)",
      caseSensitive: false,
    ),
    (m, evidence) => ErrorExplanation(
      id: 'dependencia_nao_resolvida',
      titulo: tr('Dependência não resolvida (pub)',
          'Unresolved dependency (pub)', 'Dependencia no resuelta (pub)'),
      tipo: tr('Dependências (pubspec.yaml)', 'Dependencies (pubspec.yaml)',
          'Dependencias (pubspec.yaml)'),
      onde: tr(
          'Na resolução de versões do pubspec.yaml / pubspec.lock.',
          'During version resolution of pubspec.yaml / pubspec.lock.',
          'Durante la resolución de versiones de pubspec.yaml / pubspec.lock.'),
      causaProvavel: tr(
          'Algum pacote pede uma versão incompatível com outro pacote ou '
              'com o SDK atual, ou o pacote/versão não existe mais no pub.dev.',
          'Some package requires a version incompatible with another package or '
              'with the current SDK, or the package/version no longer exists on pub.dev.',
          'Algún paquete solicita una versión incompatible con otro paquete o '
              'con el SDK actual, o el paquete/versión ya no existe en pub.dev.'),
      comoCorrigir: tr(
          '1. Leia a primeira linha "Because ..." do log: ela nomeia o conflito.\n'
              '2. Ajuste a faixa de versão do pacote citado no pubspec.yaml.\n'
              '3. Rode flutter pub upgrade --major-versions só se quiser '
              'atualizar tudo de uma vez (revise o que mudou depois).',
          '1. Read the first "Because ..." line in the log: it names the conflict.\n'
              '2. Adjust the version range of the cited package in pubspec.yaml.\n'
              '3. Run flutter pub upgrade --major-versions only if you want to '
              'update everything at once (review what changed afterwards).',
          '1. Lee la primera línea "Because ..." del log: indica cuál es el conflicto.\n'
              '2. Ajusta el rango de versión del paquete mencionado en pubspec.yaml.\n'
              '3. Ejecuta flutter pub upgrade --major-versions solo si deseas '
              'actualizar todo de una vez (revisa lo que cambió después).'),
      comandoSugerido: 'flutter pub get',
      trechoDoLog: evidence,
    ),
  ),

  // SDK / compileSdk / minSdk incompatível.
  _ErrorPattern(
    RegExp(
      r"(requires a higher (?:compileSdk|Android SDK)|compileSdkVersion .* is not specified|uses-sdk:minSdkVersion .* cannot be smaller|requires Android SDK version)",
      caseSensitive: false,
    ),
    (m, evidence) => ErrorExplanation(
      id: 'sdk_android_incompativel',
      titulo: tr(
          'Versão do SDK Android incompatível',
          'Incompatible Android SDK version',
          'Versión del SDK de Android incompatible'),
      tipo: tr('Build Android (Gradle)', 'Android build (Gradle)',
          'Compilación Android (Gradle)'),
      onde: tr(
          'android/app/build.gradle(.kts), nos campos compileSdk/minSdk.',
          'android/app/build.gradle(.kts), in the compileSdk/minSdk fields.',
          'android/app/build.gradle(.kts), en los campos compileSdk/minSdk.'),
      causaProvavel: tr(
          'Um plugin ou o próprio projeto exige um compileSdk/minSdk maior '
              'do que o configurado, ou o Android SDK instalado não tem a '
              'plataforma pedida.',
          'A plugin or the project itself requires a higher compileSdk/minSdk '
              'than the one configured, or the installed Android SDK lacks the '
              'requested platform.',
          'Un plugin o el propio proyecto exige un compileSdk/minSdk superior '
              'al configurado, o el SDK de Android instalado no tiene la '
              'plataforma solicitada.'),
      comoCorrigir: tr(
          '1. Suba o compileSdk (e o minSdk, se o log pedir) em '
              'android/app/build.gradle.kts para o valor citado no log.\n'
              '2. Se a plataforma não estiver instalada, instale pelo Android '
              'Studio > SDK Manager ou rode flutter doctor para confirmar.',
          '1. Raise compileSdk (and minSdk, if the log asks) in '
              'android/app/build.gradle.kts to the value cited in the log.\n'
              '2. If the platform is not installed, install it via Android '
              'Studio > SDK Manager or run flutter doctor to confirm.',
          '1. Sube compileSdk (y minSdk, si el log lo pide) en '
              'android/app/build.gradle.kts al valor indicado en el log.\n'
              '2. Si la plataforma no está instalada, instálala desde Android '
              'Studio > SDK Manager o ejecuta flutter doctor para confirmarlo.'),
      comandoSugerido: 'flutter doctor -v',
      trechoDoLog: evidence,
    ),
  ),

  // Assinatura / keystore.
  _ErrorPattern(
    RegExp(
      r"(keystore file .* not found|Failed to read key .* from store|Keystore was tampered with, or password was incorrect|signing config .* is missing)",
      caseSensitive: false,
    ),
    (m, evidence) => ErrorExplanation(
      id: 'assinatura_keystore',
      titulo: tr('Problema de assinatura (keystore)',
          'Signing problem (keystore)', 'Problema de firma (keystore)'),
      tipo: tr('Build Android (assinatura)', 'Android build (signing)',
          'Compilación Android (firma)'),
      onde: tr(
          'Configuração de signing em android/app/build.gradle(.kts) '
              'e/ou android/key.properties.',
          'Signing configuration in android/app/build.gradle(.kts) '
              'and/or android/key.properties.',
          'Configuración de firma en android/app/build.gradle(.kts) '
              'y/o android/key.properties.'),
      causaProvavel: tr(
          'O arquivo da chave (.jks/.keystore) não está no caminho '
              'configurado, ou a senha/alias do key.properties não bate com a chave.',
          'The key file (.jks/.keystore) is not at the configured path, '
              'or the password/alias in key.properties does not match the key.',
          'El archivo de la clave (.jks/.keystore) no está en la ruta '
              'configurada, o la contraseña/alias de key.properties no coincide con la clave.'),
      comoCorrigir: tr(
          '1. Confira se o arquivo da chave existe no caminho do '
              'key.properties (storeFile).\n'
              '2. Confira storePassword, keyAlias e keyPassword.\n'
              '3. Para testar sem assinar release, lance em debug, que usa a '
              'chave de depuração automática.',
          '1. Check that the key file exists at the path in '
              'key.properties (storeFile).\n'
              '2. Check storePassword, keyAlias and keyPassword.\n'
              '3. To test without release signing, launch in debug, which uses the '
              'automatic debug key.',
          '1. Comprueba que el archivo de clave existe en la ruta de '
              'key.properties (storeFile).\n'
              '2. Verifica storePassword, keyAlias y keyPassword.\n'
              '3. Para probar sin firma de release, inicia en modo debug, que usa la '
              'clave de depuración automática.'),
      trechoDoLog: evidence,
    ),
  ),

  // MissingPluginException em runtime.
  _ErrorPattern(
    RegExp(r"MissingPluginException\(No implementation found for method (\S+)"),
    (m, evidence) => ErrorExplanation(
      id: 'missing_plugin_exception',
      titulo: tr(
          'Plugin sem implementação no aparelho',
          'Plugin with no implementation on the device',
          'Plugin sin implementación en el dispositivo'),
      tipo: tr('Runtime (app rodando)', 'Runtime (app running)',
          'Tiempo de ejecución (app en marcha)'),
      onde: tr(
          'Chamada de plataforma "${m.group(1)}" sem implementação '
              'registrada nesta build.',
          'Platform call "${m.group(1)}" with no implementation '
              'registered in this build.',
          'Llamada de plataforma "${m.group(1)}" sin implementación '
              'registrada en esta compilación.'),
      causaProvavel: tr(
          'O pacote foi adicionado/atualizado mas o app rodando é antigo '
              '(hot reload não registra plugin novo), ou o plugin não suporta '
              'esta plataforma.',
          'The package was added/updated but the running app is old '
              '(hot reload does not register new plugins), or the plugin does not support '
              'this platform.',
          'El paquete se agregó o actualizó pero la app en ejecución es anterior '
              '(hot reload no registra plugins nuevos), o el plugin no es compatible '
              'con esta plataforma.'),
      comoCorrigir: tr(
          '1. Pare o app e lance de novo (rebuild completo, não hot reload).\n'
              '2. Se continuar, rode flutter clean && flutter pub get e relance.\n'
              '3. Confira se o plugin declara suporte a Android no pub.dev.',
          '1. Stop the app and launch again (full rebuild, not hot reload).\n'
              '2. If it continues, run flutter clean && flutter pub get and relaunch.\n'
              '3. Check whether the plugin declares Android support on pub.dev.',
          '1. Detén la app y vuelve a iniciarla (recompilación completa, no hot reload).\n'
              '2. Si continúa, ejecuta flutter clean && flutter pub get y vuelve a iniciar.\n'
              '3. Verifica en pub.dev si el plugin declara soporte para Android.'),
      comandoSugerido: 'flutter clean && flutter pub get',
      trechoDoLog: evidence,
    ),
  ),

  // Aparelho desconectado / adb.
  _ErrorPattern(
    RegExp(
      r"(device .* not found|No supported devices connected|adb: device offline|Lost connection to device)",
      caseSensitive: false,
    ),
    (m, evidence) => ErrorExplanation(
      id: 'dispositivo_desconectado',
      titulo: tr(
          'Aparelho não encontrado / desconectado',
          'Device not found / disconnected',
          'Dispositivo no encontrado / desconectado'),
      tipo: tr('Conexão com o dispositivo (adb)', 'Device connection (adb)',
          'Conexión con el dispositivo (adb)'),
      onde: tr(
          'Na comunicação do Flutter/adb com o celular.',
          'In Flutter/adb communication with the phone.',
          'En la comunicación de Flutter/adb con el teléfono.'),
      causaProvavel: tr(
          'Cabo solto, depuração USB desligada/não autorizada, ou o '
              'aparelho bloqueou a tela e derrubou a sessão.',
          'Loose cable, USB debugging off/not authorized, or the '
              'device locked the screen and dropped the session.',
          'Cable suelto, depuración USB desactivada/no autorizada o el '
              'dispositivo bloqueó la pantalla y cerró la sesión.'),
      comoCorrigir: tr(
          '1. Reconecte o cabo e desbloqueie o celular.\n'
              '2. Aceite o aviso "Permitir depuração USB" se aparecer.\n'
              '3. Rode flutter devices para confirmar que ele voltou.',
          '1. Reconnect the cable and unlock the phone.\n'
              '2. Accept the "Allow USB debugging" prompt if it appears.\n'
              '3. Run flutter devices to confirm it is back.',
          '1. Vuelve a conectar el cable y desbloquea el teléfono.\n'
              '2. Acepta el aviso "Permitir depuración USB" si aparece.\n'
              '3. Ejecuta flutter devices para confirmar que volvió a conectarse.'),
      comandoSugerido: 'flutter devices',
      trechoDoLog: evidence,
    ),
  ),

  // Porta/VM service / já existe instância.
  _ErrorPattern(
    RegExp(
      r"(Error connecting to the service protocol|SocketException: OS Error:.*(?:Connection refused|already in use))",
      caseSensitive: false,
    ),
    (m, evidence) => ErrorExplanation(
      id: 'conexao_debug',
      titulo: tr(
          'Falha ao conectar no serviço de debug',
          'Failed to connect to the debug service',
          'Error al conectar con el servicio de depuración'),
      tipo: tr('Runtime (sessão de debug)', 'Runtime (debug session)',
          'Tiempo de ejecución (sesión de depuración)'),
      onde: tr(
          'Na conexão do Flutter com o app no aparelho (VM service).',
          'In the Flutter connection to the app on the device (VM service).',
          'En la conexión de Flutter con la app en el dispositivo (VM service).'),
      causaProvavel: tr(
          'O app fechou logo ao abrir (crash na inicialização) ou uma '
              'sessão anterior ficou presa ocupando a conexão.',
          'The app closed right on opening (startup crash) or a previous '
              'session got stuck holding the connection.',
          'La app se cerró justo al abrirse (fallo al iniciar) o una sesión '
              'anterior quedó bloqueada ocupando la conexión.'),
      comoCorrigir: tr(
          '1. Veja as linhas acima no log: se houver exceção Dart, o app '
              'crashou ao abrir — corrija aquela exceção primeiro.\n'
              '2. Feche o app no celular, pare a sessão e lance de novo.',
          '1. Check the lines above in the log: if there is a Dart exception, the app '
              'crashed on opening — fix that exception first.\n'
              '2. Close the app on the phone, stop the session and launch again.',
          '1. Revisa las líneas anteriores del log: si hay una excepción de Dart, la app '
              'falló al abrirse — corrige esa excepción primero.\n'
              '2. Cierra la app en el teléfono, detén la sesión y vuelve a iniciarla.'),
      trechoDoLog: evidence,
    ),
  ),

  // Erro de compilação Dart com arquivo:linha.
  _ErrorPattern(
    RegExp(r"lib[/\\]([\w/\\.-]+\.dart):(\d+):(\d+): Error: (.+)"),
    (m, evidence) => ErrorExplanation(
      id: 'erro_compilacao_dart',
      titulo: tr(
          'Erro de compilação no código Dart',
          'Compilation error in the Dart code',
          'Error de compilación en el código Dart'),
      tipo: tr('Compilação Dart', 'Dart compilation', 'Compilación Dart'),
      onde: tr(
          'lib/${m.group(1)}, linha ${m.group(2)}, coluna ${m.group(3)}.',
          'lib/${m.group(1)}, line ${m.group(2)}, column ${m.group(3)}.',
          'lib/${m.group(1)}, línea ${m.group(2)}, columna ${m.group(3)}.'),
      causaProvavel: m.group(4)!.trim(),
      comoCorrigir: tr(
          'Abra o arquivo na linha indicada e corrija o problema apontado. '
              'Se for "isn\'t defined" ou tipo incompatível, confira imports e '
              'a assinatura do método/classe citado.',
          'Open the file at the indicated line and fix the reported problem. '
              'If it is "isn\'t defined" or an incompatible type, check imports and '
              'the signature of the cited method/class.',
          'Abre el archivo en la línea indicada y corrige el problema señalado. '
              'Si dice "isn\'t defined" o tipo incompatible, revisa los imports y '
              'la firma del método/clase mencionado.'),
      trechoDoLog: evidence,
    ),
  ),

  // Assinatura diferente da versão já instalada (Play Store vs debug).
  _ErrorPattern(
    RegExp(r'INSTALL_FAILED_UPDATE_INCOMPATIBLE'),
    (m, evidence) => ErrorExplanation(
      id: 'instalacao_assinatura_diferente',
      titulo: tr(
          'Assinatura diferente da versão instalada',
          'Different signature from the installed version',
          'Firma diferente a la versión instalada'),
      tipo: tr('Instalação no aparelho (adb)', 'Device installation (adb)',
          'Instalación en el dispositivo (adb)'),
      onde: tr(
          'Na instalação do APK sobre uma versão já presente no celular.',
          'When installing the APK over a version already on the phone.',
          'Al instalar el APK sobre una versión ya instalada en el teléfono.'),
      causaProvavel: tr(
          'Já existe o app instalado com outra assinatura (ex.: versão da '
              'Play Store/release) e o Android não aceita atualizar por cima '
              'com a assinatura de debug.',
          'The app is already installed with a different signature (e.g. Play Store/release '
              'version) and Android will not update over it '
              'with the debug signature.',
          'La app ya está instalada con otra firma (p. ej., versión de '
              'Play Store/release) y Android no permite actualizarla encima '
              'con la firma de depuración.'),
      comoCorrigir: tr(
          'Desinstale a versão atual no celular (os dados locais dela são '
              'apagados) e lance de novo. O FLRD já tenta desinstalar e '
              'reinstalar automaticamente quando isso acontece.',
          'Uninstall the current version on the phone (its local data is '
              'deleted) and launch again. FLRD already tries to uninstall and '
              'reinstall automatically when this happens.',
          'Desinstala la versión actual en el teléfono (sus datos locales se '
              'borrarán) y vuelve a iniciar. FLRD ya intenta desinstalar y '
              'reinstalar automáticamente cuando esto ocurre.'),
      trechoDoLog: evidence,
    ),
  ),

  // Null check em runtime (o erro de abertura do Hero).
  _ErrorPattern(
    RegExp(r'Null check operator used on a null value'),
    (m, evidence) => ErrorExplanation(
      id: 'null_check_runtime',
      titulo: tr(
          'Valor nulo usado com "!" (null check)',
          'Null value used with "!" (null check)',
          'Valor nulo usado con "!" (null check)'),
      tipo: tr('Runtime (app rodando)', 'Runtime (app running)',
          'Tiempo de ejecución (app en marcha)'),
      onde: tr(
          'Em algum ponto do código que força um valor com "!" e '
              'recebeu null. A stack trace no log indica arquivo e linha.',
          'Somewhere in the code that forces a value with "!" and '
              'got null. The stack trace in the log shows the file and line.',
          'En algún punto del código que fuerza un valor con "!" y '
              'recibió null. El stack trace en el log indica el archivo y la línea.'),
      causaProvavel: tr(
          'Algo que o código assumia existir ainda não foi inicializado '
              'ou veio vazio: dado salvo ausente, serviço não iniciado, ou '
              'resultado de plugin/consulta que retornou null. Se repetir em '
              'loop, provavelmente está num build/timer que roda toda hora.',
          'Something the code assumed existed was not initialized yet '
              'or came back empty: missing saved data, a service not started, or a '
              'plugin/query result that returned null. If it repeats in a '
              'loop, it is probably in a build/timer that runs constantly.',
          'Algo que el código asumía que existía aún no se inicializó '
              'o llegó vacío: datos guardados ausentes, un servicio no iniciado o '
              'un resultado de plugin/consulta que devolvió null. Si se repite en '
              'bucle, probablemente está en un build/timer que se ejecuta continuamente.'),
      comoCorrigir: tr(
          '1. Ache a primeira stack trace no log e abra o arquivo:linha '
              'citado.\n'
              '2. Troque o "!" por tratamento de null (?. , ?? valor padrão, '
              'ou retorno antecipado) ou garanta a inicialização antes do uso.\n'
              '3. Em release esse erro pode fechar o app ao abrir; corrija e '
              'teste em modo release antes de publicar.',
          '1. Find the first stack trace in the log and open the cited '
              'file:line.\n'
              '2. Replace "!" with null handling (?. , ?? default value, '
              'or early return) or ensure initialization before use.\n'
              '3. In release this error can close the app on opening; fix it and '
              'test in release mode before publishing.',
          '1. Encuentra el primer stack trace en el log y abre el archivo:línea '
              'indicado.\n'
              '2. Reemplaza "!" por manejo seguro de null (?. , ?? valor predeterminado '
              'o retorno anticipado) o garantiza la inicialización antes de usarlo.\n'
              '3. En modo release este error puede cerrar la app al abrirse; corrígelo y '
              'pruébalo en modo release antes de publicar.'),
      trechoDoLog: evidence,
    ),
  ),
];
