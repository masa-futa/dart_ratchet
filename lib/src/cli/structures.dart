import '../analysis/packages.dart';
import '../analysis/parser.dart';
import '../analysis/project_analyzer.dart';
import '../analysis/structure.dart';
import '../model/file_graph.dart';
import '../model/file_structure.dart';
import 'project_options.dart';

/// Reads what the dependencies between the files of [project] are computed
/// from. No metric is measured, and suppression comments have no effect.
({AnalysisResult result, List<FileStructure> files, PackageLookup findPackage})
readStructures(Project project) {
  final files = <FileStructure>[];
  final result = analyzeProject(
    root: project.root,
    paths: project.defaultPaths(),
    config: project.config.withEnabled((_) => false),
    useSuppressions: false,
    onSource: (source) => files.add(readStructure(source)),
  );
  final measured = result.files.toSet();
  final versions = LanguageVersions();
  return (
    result: result,
    files: [
      for (final file in files)
        addUnmeasuredParts(
          file,
          root: project.root,
          measured: measured,
          versions: versions,
        ),
    ],
    findPackage: Packages(project.root, result.files).find,
  );
}
