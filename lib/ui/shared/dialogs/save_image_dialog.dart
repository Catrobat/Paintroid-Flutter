import 'package:flutter/material.dart';

import 'package:paintroid/core/enums/image_format.dart';
import 'package:paintroid/core/models/image_meta_data.dart';
import 'package:paintroid/ui/shared/image_format_info.dart';
import 'package:paintroid/ui/theme/theme.dart';
import 'package:paintroid/core/localization/app_localizations.dart';

Future<ImageMetaData?> showSaveImageDialog(
        BuildContext context, bool savingProject,
        {String initialName = ''}) =>
    showGeneralDialog<ImageMetaData?>(
        context: context,
        pageBuilder: (_, __, ___) => SaveImageDialog(
              savingProject: savingProject,
              initialName: initialName,
            ),
        barrierDismissible: true,
        barrierLabel: 'Dismiss save image dialog box');

class SaveImageDialog extends StatefulWidget {
  final bool savingProject;
  final String initialName;

  const SaveImageDialog({
    super.key,
    required this.savingProject,
    this.initialName = '',
  });

  @override
  State<SaveImageDialog> createState() => _SaveImageDialogState();
}

class _SaveImageDialogState extends State<SaveImageDialog> {
  late final TextEditingController nameFieldController;
  final formKey = GlobalKey<FormState>(debugLabel: 'SaveImageDialog Form');
  var selectedFormat = ImageFormat.jpg;
  var imageQualityValue = 100;

  @override
  void initState() {
    super.initState();

    nameFieldController = TextEditingController(text: widget.initialName);

    if (widget.savingProject) {
      selectedFormat = ImageFormat.catrobatImage;
    }
  }

  @override
  void dispose() {
    nameFieldController.dispose();
    super.dispose();
  }

  void _dismissDialogWithData() {
    late ImageMetaData data;
    switch (selectedFormat) {
      case ImageFormat.png:
        data = PngMetaData(nameFieldController.text);
        break;
      case ImageFormat.jpg:
        data = JpgMetaData(nameFieldController.text, imageQualityValue);
        break;
      case ImageFormat.catrobatImage:
        data = CatrobatImageMetaData(nameFieldController.text);
        break;
    }
    Navigator.of(context).pop(data);
  }

  @override
  Widget build(BuildContext context) {
  final localizations = AppLocalizations.of(context);
    var dialogTitle = widget.savingProject ? 
                      localizations.menuSaveProject : localizations.menuSaveImage;

    return AlertDialog(
      backgroundColor: PaintroidTheme.of(context).onSurfaceColor,
      title: Text(
        dialogTitle,
        style: PaintroidTheme.of(context).titleTheme.titleMedium,
      ),
      actions: [_cancelButton(localizations.cancelButtonText.toUpperCase()), _saveButton(localizations.saveButtonText.toUpperCase())],
      contentTextStyle: PaintroidTheme.of(context).textTheme.bodyMedium,
      content: Form(
        key: formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            _imageNameTextField(widget.savingProject? localizations.dialogSaveProjectName : localizations.dialogSaveImageName,
                                widget.savingProject? localizations.dialogErrorProjectName : localizations.dialogErrorImageName ),
            Divider(
              height: 16,
              color: PaintroidTheme.of(context).onSurfaceVariantColor,
            ),
            if (!widget.savingProject)
              Column(
                children: [
                  _imageFormatDropdown(localizations.dialogSaveImageFormat),
                  Divider(
                    height: 8,
                    color: PaintroidTheme.of(context).onSurfaceVariantColor,
                  ),
                ],
              ),
            if (!widget.savingProject && selectedFormat == ImageFormat.jpg)
              Column(
                children: [
                  _qualitySlider(localizations.dialogSaveJpgOptionQuality),
                  Divider(
                    height: 8,
                    color: PaintroidTheme.of(context).onSurfaceVariantColor,
                  ),
                ],
              ),
            ImageFormatInfo(selectedFormat),
          ],
        ),
      ),
    );
  }

  TextButton _cancelButton(String localization) {
    return TextButton(
      onPressed: () => Navigator.of(context).pop(),
      child: Text(
        localization,
        style: TextStyle(color: PaintroidTheme.of(context).primaryColor),
      ),
    );
  }

  TextButton _saveButton(String localization) {
    return TextButton(
      onPressed: () {
        final formState = formKey.currentState;
        if (formState != null && formState.validate()) {
          _dismissDialogWithData();
        }
      },
      child: Text(
        localization,
        style: TextStyle(color: PaintroidTheme.of(context).primaryColor),
      ),
    );
  }

  Widget _qualitySlider(String localization) {
    return StatefulBuilder(
      builder: (context, setState) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('$localization: $imageQualityValue%'),
            Slider(
              secondaryActiveColor: PaintroidTheme.of(context).primaryColor,
              thumbColor: PaintroidTheme.of(context).primaryColor,
              activeColor: PaintroidTheme.of(context).primaryColor,
              inactiveColor: PaintroidTheme.of(context).secondaryContainerColor,
              max: 100,
              divisions: 100,
              value: imageQualityValue.toDouble(),
              onChanged: (newValue) {
                setState(() => imageQualityValue = newValue.toInt());
              },
            ),
          ],
        );
      },
    );
  }

  TextFormField _imageNameTextField(String localization, String localizationErr) {
    return TextFormField(
      controller: nameFieldController,
      decoration: InputDecoration(
        hintText: localization,
        hintStyle: PaintroidTheme.of(context).textTheme.bodySmall!.apply(
              color: PaintroidTheme.of(context).onSurfaceColor,
            ),
        filled: true,
        fillColor: PaintroidTheme.of(context).secondaryContainerColor,
        border: const OutlineInputBorder(
            borderRadius: BorderRadius.all(Radius.circular(8))),
      ),
      validator: (text) {
        if (text == null || text.isEmpty) {
          var errMsg = localizationErr;
          return errMsg;
        }
        return null;
      },
    );
  }

  Row _imageFormatDropdown(String localization) {
    return Row(
      children: [
        Text('$localization:'),
        const VerticalDivider(width: 12),
        DropdownButton<ImageFormat>(
          dropdownColor: PaintroidTheme.of(context).onSurfaceColor,
          iconEnabledColor: PaintroidTheme.of(context).shadowColor,
          borderRadius: BorderRadius.circular(12),
          value: selectedFormat,
          underline: Divider(
            height: 0,
            color: PaintroidTheme.of(context).shadowColor,
          ),
          items: ImageFormat.values.map((fileType) {
            return DropdownMenuItem<ImageFormat>(
              value: fileType,
              child: Text(
                fileType.extension,
                style: PaintroidTheme.of(context).textTheme.bodyMedium!.apply(
                      color: PaintroidTheme.of(context).shadowColor,
                    ),
              ),
            );
          }).toList(),
          onChanged: (selectedFileType) {
            if (selectedFileType != null) {
              setState(() => selectedFormat = selectedFileType);
            }
          },
        ),
      ],
    );
  }
}
