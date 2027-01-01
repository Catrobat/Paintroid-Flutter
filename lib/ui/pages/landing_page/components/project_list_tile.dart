import 'package:flutter/material.dart';

import 'package:intl/intl.dart';

import 'package:paintroid/core/models/database/project.dart';
import 'package:paintroid/core/providers/object/image_service.dart';
import 'package:paintroid/ui/pages/landing_page/components/image_preview.dart';
import 'package:paintroid/ui/pages/landing_page/components/project_overflow_menu.dart';
import 'package:paintroid/ui/theme/theme.dart';
import 'package:paintroid/core/localization/app_localizations.dart';

class ProjectListTile extends StatelessWidget {
  final Project project;
  final IImageService imageService;
  final int index;
  final VoidCallback onTap;

  const ProjectListTile({
    super.key,
    required this.project,
    required this.imageService,
    required this.index,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final localizations = AppLocalizations.of(context);
    final DateFormat dateFormat = DateFormat('dd-MM-yyyy');

    return Card(
      child: ListTile(
        leading: ImagePreview(
          project: project,
          imageService: imageService,
          width: 80,
          color: PaintroidTheme.of(context).onSurfaceColor,
          border: Border.all(
            color: PaintroidTheme.of(context).outlineColor,
            width: 2,
          ),
        ),
        dense: false,
        title: Text(
          project.name,
          style: TextStyle(color: PaintroidTheme.of(context).shadowColor),
        ),
        subtitle: Text(
          '${localizations.detailsLastModified}: ${dateFormat.format(project.lastModified)}',
          style: TextStyle(color: PaintroidTheme.of(context).shadowColor),
        ),
        trailing: ProjectOverflowMenu(
          key: Key('ProjectOverflowMenu Key$index'),
          project: project,
        ),
        enabled: true,
        onTap: onTap,
        tileColor: PaintroidTheme.of(context).backgroundColor,
      ),
    );
  }
}
