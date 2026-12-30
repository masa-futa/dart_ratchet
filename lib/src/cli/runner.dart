import 'dart:io';

import 'package:args/command_runner.dart';

import '../model/failure.dart';
import '../render/printable.dart';
import '../version.dart';
import 'baseline_command.dart';
import 'check_command.dart';
import 'hotspots_command.dart';
import 'report_command.dart';

/// 終了コード。
abstract final class ExitCodes {
  static const passed = 0;
  static const violation = 1;
  static const failure = 2;
}

/// CLI を実行して終了コードを返す。
Future<int> runCli(
  List<String> arguments, {
  required StringSink out,
  required StringSink err,
  String? workingDirectory,
}) async {
  final cwd = workingDirectory ?? Directory.current.path;
  final runner = _Runner(out)
    ..addCommand(CheckCommand(out: out, cwd: cwd))
    ..addCommand(BaselineCommand(out: out, cwd: cwd))
    ..addCommand(HotspotsCommand(out: out, err: err, cwd: cwd))
    ..addCommand(ReportCommand(out: out, cwd: cwd));
  try {
    return await runner.run(arguments) ?? ExitCodes.passed;
  } on UsageException catch (e) {
    err.writeln(e);
  } on RatchetException catch (e) {
    err.writeln('エラー: ${printable(e.message)}');
  } on FileSystemException catch (e) {
    err.writeln('エラー: ${printable('${e.path ?? ''}: ${e.message}')}');
  } catch (e, stackTrace) {
    // 想定外の落ち方でも「違反あり」と区別できるようにする。
    err.writeln('内部エラー: $e\n$stackTrace');
  }
  return ExitCodes.failure;
}

final class _Runner extends CommandRunner<int> {
  _Runner(this.out)
    : super('dart_ratchet', 'Dart / Flutter のコード品質を測り、悪化だけを失敗にします。') {
    argParser.addFlag('version', negatable: false, help: 'バージョンを表示する。');
  }

  final StringSink out;

  @override
  void printUsage() => out.writeln(usage);

  @override
  Future<int?> run(Iterable<String> args) async {
    final results = parse(args);
    if (results.flag('version')) {
      out.writeln('dart_ratchet $packageVersion');
      return ExitCodes.passed;
    }
    return runCommand(results);
  }
}
