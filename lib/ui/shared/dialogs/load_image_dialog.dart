import 'package:flutter/material.dart';
import 'package:paintroid/core/enums/image_location.dart';
import 'package:paintroid/core/localization/app_localizations.dart';
import 'package:paintroid/core/utils/widget_identifier.dart';
import 'package:paintroid/ui/shared/dialogs/generic_dialog.dart';

Future<ImageLocation?> showLoadImageDialog(BuildContext context) {
  final localizations = AppLocalizations.of(context);
  return showGeneralDialog<ImageLocation>(
      context: context,
      pageBuilder: (dialogContext, __, ___) => GenericDialog(
            title: localizations.menuLoadImage,
            text: localizations.loadImageDialogText,
            actions: [
              GenericDialogAction(
                title: localizations.loadImageDialogPhotos,
                onPressed: () =>
                    Navigator.of(dialogContext).pop(ImageLocation.photos),
                identifier: WidgetIdentifier.genericDialogActionPhotos,
              ),
              GenericDialogAction(
                title: localizations.loadImageDialogFiles,
                onPressed: () =>
                    Navigator.of(dialogContext).pop(ImageLocation.files),
                identifier: WidgetIdentifier.genericDialogActionFiles,
              ),
            ],
          ),
      barrierDismissible: true,
      barrierLabel: localizations.dialogDismissLoadImage);
}
