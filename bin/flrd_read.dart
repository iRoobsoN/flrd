// Entrypoint puro-Dart dos comandos de leitura para agentes.
//
// Existe porque bin/flrd.dart importa o gerador de projetos, que por sua vez
// importa package:flutter/material (via project_config.dart) — e `dart run`
// não compila código que depende do engine Flutter. Este entrypoint importa
// só lib/cli, então roda com Dart puro:
//
//   dart run bin/flrd_read.dart doctor --json
//   dart run bin/flrd_read.dart project inspect <path> --json
//   dart run bin/flrd_read.dart firebase plan <path> --json
//
// Os mesmos comandos também estão ligados em bin/flrd.dart
// (`flrd doctor --json` etc.) para quando o create for desacoplado do
// material ou o CLI for distribuído compilado.
import 'dart:io';

import 'package:flrd/cli/flrd_cli.dart';

Future<void> main(List<String> arguments) async {
  final outcome = await FlrdCli().run(arguments);
  stdout.write(outcome.stdoutText);
  if (outcome.stderrText.isNotEmpty) stderr.write(outcome.stderrText);
  exit(outcome.exitCode);
}
