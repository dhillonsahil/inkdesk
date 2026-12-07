import 'dart:io';
import 'dart:typed_data';

import 'package:inkdesk/annotations/models/annotation_models.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

/// In-memory staged image byte store allowing inserted local images to render
/// immediately before a project is saved to `.inkdesk/assets/` on disk.
final class StagedImageAssets {
  final Map<String, Uint8List> _bytesByRelativePath = <String, Uint8List>{};

  /// Registers image bytes under [relativePath].
  void put(String relativePath, Uint8List bytes) {
    _bytesByRelativePath[relativePath] = bytes;
  }

  /// Looks up staged image bytes by [relativePath].
  Uint8List? get(String relativePath) => _bytesByRelativePath[relativePath];

  /// Snapshot of all staged assets for writing to `<projectDir>/assets/`.
  Map<String, Uint8List> get entries =>
      Map<String, Uint8List>.unmodifiable(_bytesByRelativePath);

  /// Clears staged assets.
  void clear() => _bytesByRelativePath.clear();
}

/// Renders local [ImageAnnotation] widgets positioned in page coordinates
/// without ever loading arbitrary remote URLs.
class PageImageLayer extends StatelessWidget {
  /// Creates a [PageImageLayer].
  const PageImageLayer({
    required this.annotations,
    required this.stagedAssets,
    this.projectPath,
    super.key,
  });

  /// All page annotations (filters internally to [ImageAnnotation]).
  final List<AnnotationObject> annotations;

  /// In-memory staged local image bytes.
  final StagedImageAssets stagedAssets;

  /// Saved `.inkdesk` project root directory, if persisted.
  final String? projectPath;

  @override
  Widget build(BuildContext context) {
    final images = annotations.whereType<ImageAnnotation>().toList();
    if (images.isEmpty) {
      return const SizedBox.shrink();
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        for (final img in images)
          Positioned(
            left: img.bounds.left,
            top: img.bounds.top,
            width: img.bounds.width,
            height: img.bounds.height,
            child: IgnorePointer(
              child: Transform.rotate(
                angle: img.rotationRadians,
                child: Opacity(
                  opacity: img.opacity.clamp(0.05, 1.0),
                  child: _LocalImageContent(
                    annotation: img,
                    stagedBytes: stagedAssets.get(img.assetRelativePath),
                    projectPath: projectPath,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _LocalImageContent extends StatelessWidget {
  const _LocalImageContent({
    required this.annotation,
    required this.stagedBytes,
    required this.projectPath,
  });

  final ImageAnnotation annotation;
  final Uint8List? stagedBytes;
  final String? projectPath;

  @override
  Widget build(BuildContext context) {
    if (stagedBytes != null) {
      return Image.memory(
        stagedBytes!,
        fit: BoxFit.fill,
        gaplessPlayback: true,
      );
    }
    if (projectPath != null) {
      final resolved = File(p.join(projectPath!, annotation.assetRelativePath));
      if (resolved.existsSync()) {
        return Image.file(
          resolved,
          fit: BoxFit.fill,
          gaplessPlayback: true,
        );
      }
    }
    return Container(
      color: const Color(0x2294A3B8),
      alignment: Alignment.center,
      child: const Icon(
        Icons.broken_image_outlined,
        color: Color(0xFF64748B),
      ),
    );
  }
}
