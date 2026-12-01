import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'models.dart';

/// Everything the app knows about activities, loaded from bundled assets.
class ContentBundle {
  ContentBundle({
    required List<ActivityDef> activities,
    required this.stickers,
    required this.suggestions,
    this.voice = const {},
  }) : activities = List.unmodifiable(activities),
       _byId = {for (final a in activities) a.id: a};

  /// Parse from raw JSON strings (used by the asset loader and by tests).
  factory ContentBundle.parse({
    required Iterable<String> activityJsons,
    required String rewardsJson,
    required String suggestionsJson,
    String? voiceJson,
  }) {
    final activities =
        activityJsons.map((s) => ActivityDef.fromJson(jsonDecode(s) as Map<String, dynamic>)).toList()
          ..sort((a, b) => a.id.compareTo(b.id));
    final rewards = jsonDecode(rewardsJson) as Map<String, dynamic>;
    final suggestions = jsonDecode(suggestionsJson) as Map<String, dynamic>;
    return ContentBundle(
      activities: activities,
      stickers: {
        for (final s in (rewards['stickers'] as List).cast<Map<String, dynamic>>())
          s['id'] as String: Sticker.fromJson(s),
      },
      suggestions: {
        for (final s in (suggestions['suggestions'] as List).cast<Map<String, dynamic>>())
          s['id'] as String: s['text'] as String,
      },
      voice: voiceJson == null ? const {} : _parseVoice(voiceJson),
    );
  }

  static Map<String, List<MediaRef>> _parseVoice(String json) {
    final lines = (jsonDecode(json) as Map<String, dynamic>)['lines'] as Map<String, dynamic>;
    return {
      for (final e in lines.entries)
        e.key: [for (final l in (e.value as List).cast<Map<String, dynamic>>()) MediaRef.fromJson(l)],
    };
  }

  final List<ActivityDef> activities;
  final Map<String, Sticker> stickers;
  final Map<String, String> suggestions;

  /// App voice lines by kind: praise, try_again, hint, demonstrate, complete (content/voice.json).
  final Map<String, List<MediaRef>> voice;
  final Map<String, ActivityDef> _byId;

  ActivityDef? byId(String id) => _byId[id];

  List<ActivityDef> inEnvironment(Environment env) => activities.where((a) => a.environment == env).toList();
}

class ContentRepository {
  ContentRepository(this._bundle);

  static const root = 'assets/content';
  final AssetBundle _bundle;

  /// Asset key for a media path from content JSON (e.g. "images/animals/lion.png").
  static String media(String relativePath) => '$root/media/$relativePath';

  Future<ContentBundle> load() async {
    final manifest = await AssetManifest.loadFromAssetBundle(_bundle);
    final paths = manifest
        .listAssets()
        .where((p) => p.startsWith('$root/activities/') && p.endsWith('.json'))
        .toList();
    final activityJsons = await Future.wait(paths.map(_bundle.loadString));
    return ContentBundle.parse(
      activityJsons: activityJsons,
      rewardsJson: await _bundle.loadString('$root/rewards.json'),
      suggestionsJson: await _bundle.loadString('$root/suggestions.json'),
      voiceJson: manifest.listAssets().contains('$root/voice.json')
          ? await _bundle.loadString('$root/voice.json')
          : null,
    );
  }
}

final contentProvider = FutureProvider<ContentBundle>((ref) => ContentRepository(rootBundle).load());
