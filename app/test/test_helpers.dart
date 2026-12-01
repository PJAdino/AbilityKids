import 'dart:io';

import 'package:abilitykids/data/content/content_repository.dart';

/// Loads the real content/ folder from the repo (tests run with cwd = app/).
ContentBundle loadRepoContent() {
  final root = Directory('../content');
  final activityFiles = Directory('${root.path}/activities')
      .listSync()
      .whereType<File>()
      .where((f) => f.path.endsWith('.json'));
  return ContentBundle.parse(
    activityJsons: activityFiles.map((f) => f.readAsStringSync()),
    rewardsJson: File('${root.path}/rewards.json').readAsStringSync(),
    suggestionsJson: File('${root.path}/suggestions.json').readAsStringSync(),
    voiceJson: File('${root.path}/voice.json').readAsStringSync(),
  );
}
