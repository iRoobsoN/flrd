import 'app_strings.dart';

/// Centralized, pure-Dart localization catalog for FLRD Doctor diagnostics,
/// extended host PC probes, enrichment guidances, Markdown checklists, and UI labels.
///
/// Every entry strictly separates Portuguese (BR), English (US), and Spanish (ES)
/// so languages never mix regardless of when a scan was executed.
class DoctorStrings {
  final AppLanguage language;
  const DoctorStrings(this.language);

  String _pick(String pt, String en, String es) => switch (language) {
        AppLanguage.pt => pt,
        AppLanguage.en => en,
        AppLanguage.es => es,
      };

  // ---------------------------------------------------------------------------
  // Dialog UI labels
  // ---------------------------------------------------------------------------
  String get readyLabel => _pick(
        'Componentes Prontos',
        'Components Ready',
        'Componentes Listos',
      );

  String get scanningLabel => _pick(
        'Escaneando ambiente...',
        'Scanning environment...',
        'Escaneando entorno...',
      );

  String get scanningBadge => _pick(
        'Escaneando',
        'Scanning',
        'Escaneando',
      );

  String get scanningBtnLabel => _pick(
        'Escaneando...',
        'Scanning...',
        'Escaneando...',
      );

  String get expandAllLabel => _pick(
        'Expandir Todos',
        'Expand All',
        'Expandir Todo',
      );

  String get collapseAllLabel => _pick(
        'Recolher Todos',
        'Collapse All',
        'Contraer Todo',
      );

  String get filterAllLabel => _pick(
        'Todos',
        'All',
        'Todos',
      );

  String get filterIssuesLabel => _pick(
        'Atenção',
        'Needs Attention',
        'Atención',
      );

  String get filterHealthyLabel => _pick(
        'Prontos',
        'Healthy',
        'Listos',
      );

  String get rawLogLabel => _pick(
        'Log do flutter doctor',
        'flutter doctor Output',
        'Registro de flutter doctor',
      );

  String get copyLogLabel => _pick(
        'Copiar Log',
        'Copy Log',
        'Copiar Registro',
      );

  String get logCopiedLabel => _pick(
        'Log do terminal copiado!',
        'Terminal log copied!',
        '¡Registro de terminal copiado!',
      );

  String get closeLabel => _pick(
        'Fechar',
        'Close',
        'Cerrar',
      );

  String get emptyFilterLabel => _pick(
        'Nenhum componente com esse filtro.',
        'No components match filter.',
        'Ningún componente coincide con este filtro.',
      );

  String get emptyItemsLabel => _pick(
        'Nenhum item detectado.',
        'No items detected.',
        'Ningún elemento detectado.',
      );

  String readySectionHeader(int count) => _pick(
        'Já Configurados no PC ($count)',
        'Already Configured on PC ($count)',
        'Ya Configurados en el PC ($count)',
      );

  String pendingSectionHeader(int count) => _pick(
        'Pendências Sinalizadas ($count)',
        'Pending Configuration ($count)',
        'Pendientes por Configurar ($count)',
      );

  String overviewDoneHeader(int count) => _pick(
        'Já feitos neste PC ($count)',
        'Done on PC ($count)',
        'Ya listos en este PC ($count)',
      );

  String overviewPendingHeader(int count) => _pick(
        'Pendentes para atenção ($count)',
        'Pending ($count)',
        'Pendientes ($count)',
      );

  String get overviewNoneYet => _pick(
        'nenhum ainda',
        'none yet',
        'ninguno todavía',
      );

  String get overviewAllClear => _pick(
        'Nenhuma pendência neste PC — pronto para build!',
        'All clear on this PC — ready to build!',
        'Sin pendientes en este PC — ¡listo para compilar!',
      );

  String get statusReady => _pick('Pronto', 'Ready', 'Listo');
  String get statusWarning => _pick('Aviso', 'Warning', 'Aviso');
  String get statusMissing => _pick('Faltando', 'Missing', 'Faltante');

  String get actionBadge => _pick('Ação', 'Action', 'Acción');

  String get recommendedSolution => _pick(
        'Solução Recomendada',
        'Recommended Solution',
        'Solución Recomendada',
      );

  String get copyChecklistLabel => _pick(
        'Copiar Checklist',
        'Copy Checklist',
        'Copiar Lista',
      );

  String get checklistCopiedMsg => _pick(
        'Checklist (prontos + pendentes) copiado!',
        'PC checklist copied to clipboard!',
        '¡Lista de verificación copiada al portapapeles!',
      );

  String get shortLabelDevices => _pick(
        'Dispositivos',
        'Devices',
        'Dispositivos',
      );

  String get shortLabelNetwork => _pick(
        'Rede / Internet',
        'Network / Internet',
        'Red / Internet',
      );

  String invalidLinkError(String url) => _pick(
        'Link inválido: $url',
        'Invalid link: $url',
        'Enlace inválido: $url',
      );

  String cannotOpenLinkError(String url) => _pick(
        'Não foi possível abrir o link: $url',
        'Could not open link: $url',
        'No se pudo abrir el enlace: $url',
      );

  String openLinkExceptionError(Object e) => _pick(
        'Erro ao abrir link: $e',
        'Error opening link: $e',
        'Error al abrir el enlace: $e',
      );

  // ---------------------------------------------------------------------------
  // Markdown Checklist export
  // ---------------------------------------------------------------------------
  String checklistTitle(int healthy, int total, int pct) => _pick(
        '# FLRD Doctor — Diagnóstico do PC ($healthy/$total prontos • $pct%)',
        '# FLRD Doctor — PC Environment Checklist ($healthy/$total ready • $pct%)',
        '# FLRD Doctor — Diagnóstico del PC ($healthy/$total listos • $pct%)',
      );

  String checklistReadyHeading(int count) => _pick(
        '## ✅ Já Prontos no PC ($count)',
        '## ✅ Ready on This PC ($count)',
        '## ✅ Ya Listos en este PC ($count)',
      );

  String get checklistNoReady => _pick(
        '- Nenhum componente pronto ainda.',
        '- No healthy components yet.',
        '- Ningún componente listo todavía.',
      );

  String checklistPendingHeading(int count) => _pick(
        '## ⚠️ Pendentes ($count)',
        '## ⚠️ Pending Setup ($count)',
        '## ⚠️ Pendientes ($count)',
      );

  String get checklistNoPending => _pick(
        '- Nenhuma pendência encontrada neste PC.',
        '- No pending items.',
        '- No se encontraron pendientes en este PC.',
      );

  String get checklistSolutionPrefix => _pick(
        'Solução',
        'Solution',
        'Solución',
      );

  String get checklistCommandPrefix => _pick(
        'Comando',
        'Command',
        'Comando',
      );

  // ---------------------------------------------------------------------------
  // Pre-flight & Sandbox reports (LocalizedText)
  // ---------------------------------------------------------------------------
  static const LocalizedText missingSdkTitle =
      LocalizedText.same('Flutter SDK');

  static const LocalizedText missingSdkDetails = LocalizedText(
    pt: 'Executável do Flutter não foi encontrado no PATH do sistema.\n'
        'O Flutter SDK é necessário para compilar, testar e executar seus aplicativos desktop e mobile.',
    en: 'Flutter executable was not found in your system PATH.\n'
        'The Flutter SDK is required to build, test, and run your desktop and mobile applications.',
    es: 'No se encontró el ejecutable de Flutter en el PATH del sistema.\n'
        'El Flutter SDK es necesario para compilar, probar y ejecutar tus aplicaciones de escritorio y móviles.',
  );

  static const LocalizedText missingSdkGuidance = LocalizedText(
    pt: 'Baixe e extraia o Flutter SDK em uma pasta sem espaços '
        '(ex.: C:\\src\\flutter no Windows ou ~/flutter no macOS/Linux) '
        'e adicione a pasta "bin" à variável de ambiente PATH do sistema.',
    en: 'Download and extract the Flutter SDK into a directory without spaces '
        '(e.g. C:\\src\\flutter on Windows or ~/flutter on macOS/Linux), '
        'then append its "bin" directory to your system PATH environment variable.',
    es: 'Descarga y extrae el Flutter SDK en una carpeta sin espacios '
        '(p. ej. C:\\src\\flutter en Windows o ~/flutter en macOS/Linux) '
        'y agrega la carpeta "bin" a la variable de entorno PATH del sistema.',
  );

  static const LocalizedText missingSdkDefaultError = LocalizedText(
    pt: 'Flutter SDK não está instalado ou não está disponível no PATH do sistema.',
    en: 'Flutter SDK is not installed or not available in system PATH.',
    es: 'Flutter SDK no está instalado o no está disponible en el PATH del sistema.',
  );

  static const LocalizedText flutterNotFoundPathError = LocalizedText(
    pt: 'Executável do Flutter não encontrado no PATH do sistema.',
    en: 'Flutter executable not found in system PATH.',
    es: 'Ejecutable de Flutter no encontrado en el PATH del sistema.',
  );

  static LocalizedText doctorExitError(int exitCode) => LocalizedText(
        pt: 'flutter doctor encerrou com código $exitCode.',
        en: 'Flutter doctor exited with code $exitCode.',
        es: 'flutter doctor finalizó con el código $exitCode.',
      );

  static const LocalizedText couldNotParseDoctorOutput = LocalizedText(
    pt: 'Não foi possível interpretar a saída do flutter doctor.',
    en: 'Could not parse flutter doctor output.',
    es: 'No se pudo analizar la salida de flutter doctor.',
  );

  static const LocalizedText emptyDoctorOutput = LocalizedText(
    pt: 'A saída do flutter doctor veio vazia.',
    en: 'Doctor output was empty.',
    es: 'La salida de flutter doctor estaba vacía.',
  );

  static const LocalizedText webSandboxTitle = LocalizedText(
    pt: 'Sandbox Flutter Web',
    en: 'Flutter Web Sandbox',
    es: 'Sandbox de Flutter Web',
  );

  static const LocalizedText webSandboxDetails = LocalizedText(
    pt: 'Executando dentro do ambiente de prévia web (sandbox).',
    en: 'Running within web preview sandbox environment.',
    es: 'Ejecutando dentro del entorno de vista previa web (sandbox).',
  );

  static const LocalizedText webSandboxGuidance = LocalizedText(
    pt: 'Ferramentas completas de compilação nativa exigem a execução no app desktop.',
    en: 'Full native compilation tools require desktop execution.',
    es: 'Las herramientas completas de compilación nativa requieren ejecución en escritorio.',
  );

  static const LocalizedText browserRuntimeTitle = LocalizedText(
    pt: 'Runtime do Navegador & CanvasKit',
    en: 'Browser Runtime & CanvasKit',
    es: 'Entorno del Navegador y CanvasKit',
  );

  static const LocalizedText browserRuntimeDetails = LocalizedText(
    pt: 'Motor de renderização Chromium / CanvasKit ativo.',
    en: 'Chromium / CanvasKit rendering engine active.',
    es: 'Motor de renderizado Chromium / CanvasKit activo.',
  );

  // ---------------------------------------------------------------------------
  // Extended PC Probes (Git, Java JDK, Native C++/NDK, ADB/USB)
  // ---------------------------------------------------------------------------
  static const LocalizedText gitTitle = LocalizedText(
    pt: 'Git CLI (Controle de Versão & Pacotes)',
    en: 'Git CLI (Version Control & Packages)',
    es: 'Git CLI (Control de Versiones y Paquetes)',
  );

  static LocalizedText gitHealthyDetails(String versionLine) => LocalizedText(
        pt: '• $versionLine\n• Necessário para pub get de repositórios Git e submódulos nativos.',
        en: '• $versionLine\n• Required for pub get on Git repositories and native submodules.',
        es: '• $versionLine\n• Necesario para pub get de repositorios Git y submódulos nativos.',
      );

  static const LocalizedText gitMissingDetails = LocalizedText(
    pt: '✗ Git não encontrado no PATH do sistema.',
    en: '✗ Git was not found in your system PATH.',
    es: '✗ No se encontró Git en el PATH del sistema.',
  );

  static const LocalizedText gitMissingGuidance = LocalizedText(
    pt: 'Instale o Git para clonar dependências pub/git e submódulos C/C++ (ex.: ggml / stable-diffusion).',
    en: 'Install Git to clone pub/git dependencies and C/C++ submodules (e.g. ggml / stable-diffusion).',
    es: 'Instala Git para clonar dependencias pub/git y submódulos C/C++ (p. ej. ggml / stable-diffusion).',
  );

  static const LocalizedText javaJdkTitle = LocalizedText(
    pt: 'Java / JDK Compatível (Gradle Android)',
    en: 'Compatible Java / JDK (Android Gradle)',
    es: 'Java / JDK Compatible (Gradle Android)',
  );

  static LocalizedText javaHealthyDetails(int major, String? configuredJdkDir) {
    final ptSource = configuredJdkDir != null
        ? '• Configurado no Flutter (--jdk-dir): $configuredJdkDir'
        : '• Detectado no PATH / Android Studio JBR';
    final enSource = configuredJdkDir != null
        ? '• Configured in Flutter (--jdk-dir): $configuredJdkDir'
        : '• Detected in PATH / Android Studio JBR';
    final esSource = configuredJdkDir != null
        ? '• Configurado en Flutter (--jdk-dir): $configuredJdkDir'
        : '• Detectado en PATH / Android Studio JBR';
    return LocalizedText(
      pt: '• Java LTS $major ativo e compatível com Gradle 8.x/9.x\n$ptSource',
      en: '• Java LTS $major active and compatible with Gradle 8.x/9.x\n$enSource',
      es: '• Java LTS $major activo y compatible con Gradle 8.x/9.x\n$esSource',
    );
  }

  static LocalizedText javaTooNewDetails(
    int activeMajor, {
    int? compatibleMajor,
    String? compatiblePath,
  }) {
    final hasCompat = compatibleMajor != null && compatiblePath != null;
    return LocalizedText(
      pt: '• Java ativo no momento: $activeMajor (incompatível com Gradle 8.x padrão).\n'
          '${hasCompat ? "• JDK compatível já encontrado no PC: Java $compatibleMajor em $compatiblePath" : "• Nenhum JDK 17/21 LTS encontrado automaticamente."}',
      en: '• Currently active Java: $activeMajor (incompatible with default Gradle 8.x).\n'
          '${hasCompat ? "• Compatible JDK already found on this PC: Java $compatibleMajor at $compatiblePath" : "• No Java 17/21 LTS JDK was found automatically."}',
      es: '• Java activo actualmente: $activeMajor (incompatible con Gradle 8.x predeterminado).\n'
          '${hasCompat ? "• JDK compatible encontrado en este PC: Java $compatibleMajor en $compatiblePath" : "• No se encontró automáticamente ningún JDK 17/21 LTS."}',
    );
  }

  static LocalizedText javaTooNewGuidance({int? compatibleMajor}) {
    if (compatibleMajor != null) {
      return LocalizedText(
        pt: 'Você já tem o JDK $compatibleMajor instalado neste PC! Aponte o Flutter para ele usando o comando abaixo para evitar erro do Gradle.',
        en: 'You already have JDK $compatibleMajor installed on this PC! Point Flutter to it using the command below to avoid Gradle errors.',
        es: '¡Ya tienes JDK $compatibleMajor instalado en este PC! Apunta Flutter a él usando el comando de abajo para evitar errores de Gradle.',
      );
    }
    return const LocalizedText(
      pt: 'Instale o Eclipse Temurin JDK 17 ou 21 (LTS) e aponte com `flutter config --jdk-dir=...`.',
      en: 'Install Eclipse Temurin JDK 17 or 21 (LTS) and configure it with `flutter config --jdk-dir=...`.',
      es: 'Instala Eclipse Temurin JDK 17 o 21 (LTS) y configúralo con `flutter config --jdk-dir=...`.',
    );
  }

  static LocalizedText javaNotInPathButFoundDetails(int major, String path) =>
      LocalizedText(
        pt: '• Java padrão não detectado no PATH.\n'
            '• JDK $major encontrado no PC: $path',
        en: '• Default Java was not detected in PATH.\n'
            '• JDK $major found on this PC: $path',
        es: '• No se detectó Java predeterminado en el PATH.\n'
            '• JDK $major encontrado en este PC: $path',
      );

  static const LocalizedText javaNotInPathButFoundGuidance = LocalizedText(
    pt: 'Vincule o JDK já instalado ao Flutter para compilar APKs sem depender do PATH global.',
    en: 'Link the installed JDK to Flutter so you can build APKs without relying on the global PATH.',
    es: 'Vincula el JDK ya instalado a Flutter para compilar APKs sin depender del PATH global.',
  );

  static const LocalizedText javaMissingDetails = LocalizedText(
    pt: '✗ Nenhum Java JDK 17/21 (LTS) detectado para builds Gradle/Android.',
    en: '✗ No Java JDK 17/21 (LTS) detected for Gradle/Android builds.',
    es: '✗ No se detectó ningún Java JDK 17/21 (LTS) para compilaciones Gradle/Android.',
  );

  static const LocalizedText javaMissingGuidance = LocalizedText(
    pt: 'Instale o OpenJDK 17 LTS (Temurin) ou Android Studio JBR para compilar apps Android.',
    en: 'Install OpenJDK 17 LTS (Temurin) or Android Studio JBR to build Android apps.',
    es: 'Instala OpenJDK 17 LTS (Temurin) o Android Studio JBR para compilar apps Android.',
  );

  static const LocalizedText nativeToolchainTitle = LocalizedText(
    pt: 'Toolchain Nativa C++ / NDK (Ninja & glslc)',
    en: 'Native C++ / NDK Toolchain (Ninja & glslc)',
    es: 'Toolchain Nativa C++ / NDK (Ninja y glslc)',
  );

  static LocalizedText nativeToolchainHealthyDetails(
    String ninjaVersion,
    List<String> ndkVersions,
  ) {
    final ndks = ndkVersions.join(', ');
    return LocalizedText(
      pt: '• Ninja: $ninjaVersion\n'
          '• Android NDK instalado: $ndks\n'
          '• Pronto para compilar bibliotecas nativas C++/CMake/Vulkan.',
      en: '• Ninja: $ninjaVersion\n'
          '• Installed Android NDK: $ndks\n'
          '• Ready to compile native C++/CMake/Vulkan libraries.',
      es: '• Ninja: $ninjaVersion\n'
          '• Android NDK instalado: $ndks\n'
          '• Listo para compilar bibliotecas nativas C++/CMake/Vulkan.',
    );
  }

  static LocalizedText nativeToolchainPendingDetails({
    required String? ninjaVersion,
    required List<String> ndkVersions,
    required String? sdkPath,
  }) {
    final hasSdk = sdkPath != null && sdkPath.trim().isNotEmpty;
    final ptNdk = ndkVersions.isEmpty
        ? (hasSdk
            ? 'nenhuma versão instalada em $sdkPath'
            : 'nenhuma versão instalada (Android SDK não detectado)')
        : ndkVersions.join(', ');
    final enNdk = ndkVersions.isEmpty
        ? (hasSdk
            ? 'no version installed at $sdkPath'
            : 'no version installed (Android SDK not detected)')
        : ndkVersions.join(', ');
    final esNdk = ndkVersions.isEmpty
        ? (hasSdk
            ? 'ninguna versión instalada en $sdkPath'
            : 'ninguna versión instalada (Android SDK no detectado)')
        : ndkVersions.join(', ');

    final ptMissing = <String>[
      if (ninjaVersion == null) 'Ninja',
      if (ndkVersions.isEmpty) 'Android NDK (Side by side)',
    ].join(' + ');
    final enMissing = <String>[
      if (ninjaVersion == null) 'Ninja build tool',
      if (ndkVersions.isEmpty) 'Android NDK (Side by side)',
    ].join(' + ');
    final esMissing = <String>[
      if (ninjaVersion == null) 'herramienta Ninja',
      if (ndkVersions.isEmpty) 'Android NDK (Side by side)',
    ].join(' + ');

    return LocalizedText(
      pt: '• Ninja: ${ninjaVersion ?? "não encontrado no PATH"}\n'
          '• Android NDK: $ptNdk\n'
          '! Pendente para apps com C++/JNI/Vulkan: $ptMissing.',
      en: '• Ninja: ${ninjaVersion ?? "not found in PATH"}\n'
          '• Android NDK: $enNdk\n'
          '! Pending for C++/JNI/Vulkan apps: $enMissing.',
      es: '• Ninja: ${ninjaVersion ?? "no encontrado en el PATH"}\n'
          '• Android NDK: $esNdk\n'
          '! Pendiente para apps con C++/JNI/Vulkan: $esMissing.',
    );
  }

  static LocalizedText nativeToolchainGuidance({required bool missingNinja}) {
    if (missingNinja) {
      return const LocalizedText(
        pt: 'Instale o Ninja (`winget install Ninja-build.Ninja`) e o Android NDK via SDK Manager caso o projeto utilize código nativo C++.',
        en: 'Install Ninja (`winget install Ninja-build.Ninja`) and the Android NDK via SDK Manager if your project uses native C++ code.',
        es: 'Instala Ninja (`winget install Ninja-build.Ninja`) y Android NDK mediante SDK Manager si tu proyecto utiliza código nativo C++.',
      );
    }
    return const LocalizedText(
      pt: 'No Android Studio > SDK Manager > SDK Tools, marque "NDK (Side by side)" e "CMake" para habilitar builds C++/JNI.',
      en: 'In Android Studio > SDK Manager > SDK Tools, check "NDK (Side by side)" and "CMake" to enable C++/JNI builds.',
      es: 'En Android Studio > SDK Manager > SDK Tools, marca "NDK (Side by side)" y "CMake" para habilitar compilaciones C++/JNI.',
    );
  }

  static const LocalizedText adbUsbTitle = LocalizedText(
    pt: 'ADB & Celular USB (Deploy Android)',
    en: 'ADB & USB Device (Android Deploy)',
    es: 'ADB y Teléfono USB (Despliegue Android)',
  );

  static LocalizedText adbAuthorizedDetails(
    String adbExe,
    List<String> authorized,
  ) {
    final joined = authorized.join(' | ');
    final count = authorized.length;
    return LocalizedText(
      pt: '• ADB pronto: $adbExe\n'
          '• $count ${count == 1 ? "dispositivo autorizado" : "dispositivos autorizados"}: $joined',
      en: '• ADB ready: $adbExe\n'
          '• $count authorized ${count == 1 ? "device" : "devices"}: $joined',
      es: '• ADB listo: $adbExe\n'
          '• $count ${count == 1 ? "dispositivo autorizado" : "dispositivos autorizados"}: $joined',
    );
  }

  static LocalizedText adbUnauthorizedDetails(
    String adbExe,
    String firstUnauthorized,
  ) =>
      LocalizedText(
        pt: '• ADB pronto em: $adbExe\n'
            '! Dispositivo aguardando autorização na tela do celular: $firstUnauthorized',
        en: '• ADB ready at: $adbExe\n'
            '! Device waiting for authorization on the phone screen: $firstUnauthorized',
        es: '• ADB listo en: $adbExe\n'
            '! Dispositivo esperando autorización en la pantalla del teléfono: $firstUnauthorized',
      );

  static const LocalizedText adbUnauthorizedGuidance = LocalizedText(
    pt: 'Desbloqueie o celular e toque em "Permitir depuração USB sempre neste computador".',
    en: 'Unlock your phone and tap "Always allow USB debugging from this computer".',
    es: 'Desbloquea el teléfono y toca "Permitir siempre la depuración USB desde este equipo".',
  );

  static LocalizedText adbReadyNoDeviceDetails(String adbExe) => LocalizedText(
        pt: '• ADB pronto neste PC: $adbExe\n'
            '• Nenhum celular conectado no momento (conecte via cabo USB com Depuração USB ativa quando quiser rodar no aparelho).',
        en: '• ADB ready on this PC: $adbExe\n'
            '• No phone connected right now (connect via USB cable with USB Debugging enabled whenever you want to run on a device).',
        es: '• ADB listo en este PC: $adbExe\n'
            '• Ningún teléfono conectado por ahora (conéctalo por cable USB con Depuración USB activa cuando quieras ejecutar en el dispositivo).',
      );

  static const LocalizedText adbMissingDetails = LocalizedText(
    pt: '! Executável adb não encontrado no PATH nem no platform-tools.',
    en: '! adb executable was not found in PATH or platform-tools.',
    es: '! No se encontró el ejecutable adb en el PATH ni en platform-tools.',
  );

  static const LocalizedText adbMissingGuidance = LocalizedText(
    pt: 'Instale Android SDK Platform-Tools no Android Studio ou via WinGet para instalar e depurar apps direto no celular.',
    en: 'Install Android SDK Platform-Tools in Android Studio or via WinGet to install and debug apps directly on your phone.',
    es: 'Instala Android SDK Platform-Tools en Android Studio o mediante WinGet para instalar y depurar apps directamente en tu teléfono.',
  );

  // ---------------------------------------------------------------------------
  // Enriched flutter doctor item guidances
  // ---------------------------------------------------------------------------
  static const LocalizedText guideAndroidCmdlineAndLicenses = LocalizedText(
    pt: '1) Instale "Android SDK Command-line Tools (latest)" em Android Studio > SDK Manager > SDK Tools.\n'
        '2) Depois execute `flutter doctor --android-licenses` no terminal e aceite todos os termos.',
    en: '1) Install "Android SDK Command-line Tools (latest)" in Android Studio > SDK Manager > SDK Tools.\n'
        '2) Then run `flutter doctor --android-licenses` in your terminal and accept all terms.',
    es: '1) Instala "Android SDK Command-line Tools (latest)" en Android Studio > SDK Manager > SDK Tools.\n'
        '2) Luego ejecuta `flutter doctor --android-licenses` en tu terminal y acepta todos los términos.',
  );

  static const LocalizedText guideAndroidLicenses = LocalizedText(
    pt: 'Aceite as licenças da plataforma Android SDK executando o comando de licenças no terminal e aceitando todos os termos.',
    en: 'Accept the Android SDK platform licenses by executing the license command in your terminal and accepting all terms.',
    es: 'Acepta las licencias de la plataforma Android SDK ejecutando el comando de licencias en tu terminal y aceptando todos los términos.',
  );

  static const LocalizedText guideInstallAndroidStudio = LocalizedText(
    pt: 'Instale o Android Studio para configurar o Android SDK oficial, Platform-Tools e emuladores de dispositivos virtuais.',
    en: 'Install Android Studio to configure the official Android SDK, Platform-Tools, and Virtual Device Emulators.',
    es: 'Instala Android Studio para configurar el Android SDK oficial, Platform-Tools y emuladores de dispositivos virtuales.',
  );

  static const LocalizedText guideInstallCmdlineTools = LocalizedText(
    pt: 'Abra Android Studio > SDK Manager > aba SDK Tools, marque "Android SDK Command-line Tools (latest)" e clique em Apply.',
    en: 'Open Android Studio > SDK Manager > SDK Tools tab, check "Android SDK Command-line Tools (latest)", and click Apply.',
    es: 'Abre Android Studio > SDK Manager > pestaña SDK Tools, marca "Android SDK Command-line Tools (latest)" y haz clic en Apply.',
  );

  static const LocalizedText guideVisualStudio = LocalizedText(
    pt: 'Instale o Visual Studio 2022 com a carga de trabalho "Desktop development with C++" '
        '(incluindo MSVC v143 e Windows 10/11 SDK) para compilar aplicativos nativos Windows desktop.',
    en: 'Install Visual Studio 2022 with the "Desktop development with C++" workload '
        '(including MSVC v143 and Windows 10/11 SDK) to build native Windows desktop applications.',
    es: 'Instala Visual Studio 2022 con la carga de trabajo "Desktop development with C++" '
        '(incluyendo MSVC v143 y Windows 10/11 SDK) para compilar aplicaciones nativas de escritorio en Windows.',
  );

  static const LocalizedText guideChrome = LocalizedText(
    pt: 'Instale o Google Chrome para desenvolver, depurar e visualizar aplicativos Flutter Web.',
    en: 'Install Google Chrome to develop, debug, and preview Flutter Web applications.',
    es: 'Instala Google Chrome para desarrollar, depurar y previsualizar aplicaciones Flutter Web.',
  );

  static const LocalizedText guideCocoaPods = LocalizedText(
    pt: 'Instale o CocoaPods para resolver dependências nativas de iOS e macOS.',
    en: 'Install CocoaPods to resolve iOS and macOS native pod dependencies.',
    es: 'Instala CocoaPods para resolver dependencias nativas de iOS y macOS.',
  );

  static const LocalizedText guideXcode = LocalizedText(
    pt: 'Instale o Xcode pela Mac App Store e execute a configuração inicial de linha de comando para desenvolver para iOS e macOS.',
    en: 'Install Xcode from the Mac App Store and run initial command-line setup to support iOS and macOS development.',
    es: 'Instala Xcode desde la Mac App Store y ejecuta la configuración inicial de línea de comandos para desarrollar en iOS y macOS.',
  );

  static const LocalizedText guideLinuxToolchain = LocalizedText(
    pt: 'Instale os pacotes necessários de compilação Linux (clang, cmake, ninja-build, pkg-config, libgtk-3-dev).',
    en: 'Install required Linux build packages (clang, cmake, ninja-build, pkg-config, libgtk-3-dev).',
    es: 'Instala los paquetes necesarios de compilación en Linux (clang, cmake, ninja-build, pkg-config, libgtk-3-dev).',
  );

  static const LocalizedText guideConnectedDevice = LocalizedText(
    pt: 'Conecte um dispositivo físico via USB com Depuração USB ativada, ou inicie um emulador / alvo desktop.',
    en: 'Connect a physical device via USB with USB debugging enabled, or launch an emulator / desktop target.',
    es: 'Conecta un dispositivo físico por USB con Depuración USB activada, o inicia un emulador / destino de escritorio.',
  );

  static const LocalizedText guideFlutterSdk = LocalizedText(
    pt: 'Instale o Flutter SDK oficial e configure a variável de ambiente PATH do sistema.',
    en: 'Install the official Flutter SDK and configure system PATH environment variables.',
    es: 'Instala el Flutter SDK oficial y configura la variable de entorno PATH del sistema.',
  );
}
