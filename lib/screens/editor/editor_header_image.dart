import 'dart:io';
import 'package:flutter/material.dart';

import '../../services/image_service.dart';
import '../../services/permission_service.dart';
import '../entry_read/entry_header_image.dart' show headerHeightForRatio;

// ─────────────────────────────────────────────────────────────────────────────
// EDITOR HEADER IMAGE
// The cover image at the top of a piece is optional and never asked for.
//   - No image: nothing is shown. "Add cover image" lives in the editor's
//     overflow menu (see [pickCoverImage]).
//   - Has image: shown full width with replace and remove controls.
// There is one crop (16:9), so adding a cover is a single step.
// ─────────────────────────────────────────────────────────────────────────────

/// Lets the writer choose a photo and crops it to 16:9.
/// Returns (path, ratio), or null if cancelled or permission was denied.
Future<(String, String)?> pickCoverImage(BuildContext context) async {
  final hasPermission = await PermissionService.instance.ensurePhotos(context);
  if (!hasPermission || !context.mounted) return null;
  final path = await ImageService.instance.pickHeaderImage(
    context,
    ratioX: 16,
    ratioY: 9,
  );
  if (path == null) return null;
  return (path, '16:9');
}

class EditorHeaderImage extends StatelessWidget {
  final String? currentPath;
  final String? currentRatio;
  final ValueChanged<(String?, String?)>
      onImageChanged; // (path, ratio), null path = remove

  const EditorHeaderImage({
    super.key,
    required this.currentPath,
    this.currentRatio,
    required this.onImageChanged,
  });

  Future<void> _replaceImage(BuildContext context) async {
    final picked = await pickCoverImage(context);
    if (picked != null) onImageChanged((picked.$1, picked.$2));
  }

  void _removeImage() => onImageChanged((null, null));

  @override
  Widget build(BuildContext context) {
    final hasImage = currentPath != null &&
        currentPath!.isNotEmpty &&
        File(currentPath!).existsSync();

    if (!hasImage) return const SizedBox.shrink();

    return _ExistingImage(
      path: currentPath!,
      ratio: currentRatio,
      onRemove: _removeImage,
      onReplace: () => _replaceImage(context),
    );
  }
}

// ── Has image: full-width with remove/replace overlay ─────────────────────────

class _ExistingImage extends StatelessWidget {
  final String path;
  final String? ratio;
  final VoidCallback onRemove;
  final VoidCallback onReplace;

  const _ExistingImage({
    required this.path,
    this.ratio,
    required this.onRemove,
    required this.onReplace,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final height = headerHeightForRatio(constraints.maxWidth, ratio);
      final image = height == null
          ? Image.file(
              File(path),
              width: double.infinity,
              fit: BoxFit.fitWidth,
              alignment: Alignment.topCenter,
              errorBuilder: (_, __, ___) =>
                  SizedBox(height: constraints.maxWidth / 2),
            )
          : Image.file(
              File(path),
              width: double.infinity,
              height: height,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => SizedBox(height: height),
            );
      return Stack(
        children: [
          GestureDetector(
            onTap: onReplace,
            child: image,
          ),
          // Remove button — top-right
          Positioned(
            top: 12,
            right: 12,
            child: GestureDetector(
              onTap: onRemove,
              child: Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.55),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.close, size: 16, color: Colors.white),
              ),
            ),
          ),
        ],
      );
    });
  }
}
