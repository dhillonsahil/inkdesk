import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inkdesk/app/di.dart';
import 'package:inkdesk/core/result.dart';
import 'package:inkdesk/core/utils/id_generator.dart';
import 'package:inkdesk/documents/models/document_models.dart';
import 'package:inkdesk/storage/file_system_service.dart';
import 'package:path/path.dart' as p;

/// User-saved custom page template preset persisted locally in JSON.
@immutable
final class CustomPageTemplate {
  /// Creates a [CustomPageTemplate].
  const CustomPageTemplate({
    required this.id,
    required this.name,
    required this.templateKind,
    required this.backgroundPreset,
    required this.backgroundColorValue,
    this.rulingSpacing = 24.0,
  });

  /// Reconstructs from JSON map.
  factory CustomPageTemplate.fromJson(Map<String, Object?> json) {
    final kindName = json['templateKind'] as String? ?? 'ruledMedium';
    final bgName = json['backgroundPreset'] as String? ?? 'white';
    final bg = PageBackgroundPreset.values.firstWhere(
      (b) => b.name == bgName,
      orElse: () => PageBackgroundPreset.white,
    );
    return CustomPageTemplate(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? 'Custom Template',
      templateKind: PageTemplateKind.values.firstWhere(
        (t) => t.name == kindName,
        orElse: () => PageTemplateKind.ruledMedium,
      ),
      backgroundPreset: bg,
      backgroundColorValue:
          (json['backgroundColorValue'] as num?)?.toInt() ?? bg.defaultArgb,
      rulingSpacing: (json['rulingSpacing'] as num?)?.toDouble() ?? 24.0,
    );
  }

  /// Unique preset identifier.
  final String id;

  /// User-assigned template name.
  final String name;

  /// Underlying ruling/grid kind.
  final PageTemplateKind templateKind;

  /// Paper background preset.
  final PageBackgroundPreset backgroundPreset;

  /// Custom ARGB background color.
  final int backgroundColorValue;

  /// Ruling spacing in points.
  final double rulingSpacing;

  /// Serializes to JSON map.
  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'name': name,
        'templateKind': templateKind.name,
        'backgroundPreset': backgroundPreset.name,
        'backgroundColorValue': backgroundColorValue,
        'rulingSpacing': rulingSpacing,
      };
}

/// Manages user-created custom page templates stored in
/// `<appSupport>/custom_templates.json`.
final class CustomTemplateController
    extends Notifier<List<CustomPageTemplate>> {
  static const _fileName = 'custom_templates.json';
  bool _hasMutated = false;

  @override
  List<CustomPageTemplate> build() {
    _hasMutated = false;
    unawaited(Future<void>.microtask(_load));
    return const <CustomPageTemplate>[];
  }

  FileSystemService get _fs => ref.read(fileSystemServiceProvider);
  IdGenerator get _ids => ref.read(idGeneratorProvider);

  Future<void> _load() async {
    if (!ref.mounted || _hasMutated) {
      return;
    }
    final dirResult = await _fs.getAppSupportDirectory();
    if (!ref.mounted || _hasMutated || dirResult is Failure<String>) {
      return;
    }
    final path = p.join((dirResult as Success<String>).value, _fileName);
    if (!await _fs.fileExists(path)) {
      return;
    }
    final raw = await _fs.readString(path);
    if (!ref.mounted || _hasMutated || raw is Failure<String>) {
      return;
    }
    try {
      final decoded = jsonDecode((raw as Success<String>).value);
      if (decoded is List<Object?> && !_hasMutated) {
        state = List<CustomPageTemplate>.unmodifiable(
          decoded
              .whereType<Map<String, Object?>>()
              .map(CustomPageTemplate.fromJson)
              .where((t) => t.id.isNotEmpty),
        );
      }
    } on FormatException {
      // Ignore malformed custom template file cleanly.
    }
  }

  Future<void> _persist() async {
    final dirResult = await _fs.getAppSupportDirectory();
    if (dirResult case Success<String>(:final value)) {
      await _fs.writeStringAtomically(
        p.join(value, _fileName),
        const JsonEncoder.withIndent('  ')
            .convert(state.map((t) => t.toJson()).toList()),
      );
    }
  }

  /// Saves a reusable custom template preset from an existing [NotebookPage].
  Future<CustomPageTemplate> saveFromPage({
    required String name,
    required NotebookPage page,
  }) async {
    _hasMutated = true;
    final entry = CustomPageTemplate(
      id: _ids.nextId(),
      name: name.trim().isEmpty ? 'Custom Template' : name.trim(),
      templateKind: page.template,
      backgroundPreset: page.backgroundPreset,
      backgroundColorValue: page.backgroundColorValue,
      rulingSpacing: page.rulingSpacing,
    );
    state = List<CustomPageTemplate>.unmodifiable(<CustomPageTemplate>[
      entry,
      ...state,
    ]);
    await _persist();
    return entry;
  }

  /// Removes a saved custom template by [templateId].
  Future<void> deleteTemplate(String templateId) async {
    _hasMutated = true;
    state = List<CustomPageTemplate>.unmodifiable(
      state.where((t) => t.id != templateId),
    );
    await _persist();
  }
}

/// Provider for [CustomTemplateController].
final customTemplateControllerProvider =
    NotifierProvider<CustomTemplateController, List<CustomPageTemplate>>(
  CustomTemplateController.new,
);
