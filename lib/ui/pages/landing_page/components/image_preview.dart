import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:paintroid/core/models/database/project.dart';
import 'package:paintroid/core/providers/object/image_service.dart';
import 'package:paintroid/ui/utils/toast_utils.dart';

class ImagePreview extends StatefulWidget {
  final Project? project;
  final double? width;
  final Color color;
  final IImageService imageService;

  const ImagePreview({
    super.key,
    this.width,
    required this.color,
    this.project,
    required this.imageService,
  });

  @override
  State<ImagePreview> createState() => _ImagePreviewState();
}

class _ImagePreviewState extends State<ImagePreview> {
  Uint8List? _cachedPreview;

  @override
  void initState() {
    super.initState();
    _loadPreview();
  }

  @override
  void didUpdateWidget(covariant ImagePreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.project?.imagePreviewPath != widget.project?.imagePreviewPath ||
        oldWidget.imageService != widget.imageService) {
      _loadPreview();
    }
  }

  void _loadPreview() {
    final path = widget.project?.imagePreviewPath;
    if (widget.project == null) {
      _cachedPreview = null;
      return;
    }
    _cachedPreview = widget.imageService.getProjectPreview(path).when(
          ok: (preview) => preview,
          err: (failure) {
            ToastUtils.showShortToast(message: failure.message);
            return null;
          },
        );
  }

  ImageProvider _getProjectPreviewImageProvider(Uint8List img) =>
      Image.memory(img, fit: BoxFit.cover).image;

  @override
  Widget build(BuildContext context) {
    var imgPreview = BoxDecoration(color: widget.color);
    if (_cachedPreview != null) {
      imgPreview = BoxDecoration(
        color: widget.color,
        image: DecorationImage(
          image: _getProjectPreviewImageProvider(_cachedPreview!),
        ),
      );
    }
    if (widget.width != null) {
      return Container(
        width: widget.width!,
        decoration: imgPreview,
      );
    } else {
      return Container(
        decoration: imgPreview,
      );
    }
  }
}
