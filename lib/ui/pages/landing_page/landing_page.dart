import 'dart:developer';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart'; 
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:oxidized/oxidized.dart';
import 'package:paintroid/core/database/project_database.dart';
import 'package:paintroid/core/models/database/project.dart';
import 'package:paintroid/core/providers/object/device_service.dart';
import 'package:paintroid/core/providers/object/file_service.dart';
import 'package:paintroid/core/providers/object/image_service.dart';
import 'package:paintroid/core/providers/object/io_handler.dart';
import 'package:paintroid/core/providers/state/canvas_state_provider.dart';
import 'package:paintroid/core/providers/state/toolbox_state_provider.dart';
import 'package:paintroid/core/providers/state/workspace_state_notifier.dart';
import 'package:paintroid/core/utils/load_image_failure.dart';
import 'package:paintroid/core/utils/widget_identifier.dart';
import 'package:paintroid/ui/pages/landing_page/components/custom_action_button.dart';
import 'package:paintroid/ui/pages/landing_page/components/image_preview.dart';
import 'package:paintroid/ui/pages/landing_page/components/main_overflow_menu.dart';
import 'package:paintroid/ui/pages/landing_page/components/project_list_tile.dart';
import 'package:paintroid/ui/pages/landing_page/components/project_overflow_menu.dart';
import 'package:paintroid/ui/shared/icon_svg.dart';
import 'package:paintroid/ui/theme/theme.dart';
import 'package:paintroid/ui/utils/toast_utils.dart';
import 'package:toast/toast.dart';
import 'package:paintroid/core/localization/app_localizations.dart';

class LandingPage extends ConsumerStatefulWidget {
  final String title;
  final String? initialFileUri;
  
  const LandingPage({super.key, required this.title,this.initialFileUri});

  @override
  ConsumerState<LandingPage> createState() => _LandingPageState();
}

class _LandingPageState extends ConsumerState<LandingPage> {
  late ProjectDatabase database;
  late IFileService fileService;
  late IImageService imageService;

  @override
  void initState() {
    super.initState();

    final platform = MethodChannel('org.catrobat.paintroid/file_handler');
    SystemChannels.lifecycle.setMessageHandler((msg) async {
      if (msg == AppLifecycleState.resumed.toString()) {
        final String? newUri = await platform.invokeMethod('getInitialFile');
        if (newUri != null) {
          _handleInitialFile(newUri);
        }
      }
      return null;
    });

    if (widget.initialFileUri != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _handleInitialFile(widget.initialFileUri!);
      });
    }
  }

  Future<void> _handleInitialFile(String uri) async {
    if (mounted) {
      final ioHandler = ref.read(IOHandler.provider);
      final shouldContinue = await ioHandler.handleUnsavedChanges(context, this);
      if (!shouldContinue) return;
    }

    final imageLoaded = await ref
        .read(workspaceStateProvider.notifier)
        .performIOTask<bool>(() async {
          try {
            final platform = const MethodChannel(
              'org.catrobat.paintroid/file_handler',
            );
            final Uint8List? imageBytes = await platform.invokeMethod(
              'getFileBytes',
              {'uri': uri},
            );

<<<<<<< Updated upstream
        if (imageBytes != null && mounted) {
          await _clearCanvas();
          final ui.Image image = await decodeImageFromList(imageBytes);
          await ref.read(toolBoxStateProvider.notifier).runAfterPendingToolEvents(
            () async {
              ref.read(canvasStateProvider.notifier).setBackgroundImage(image);
            },
          );
          if (!mounted) return;
          final currentRoute = ModalRoute.of(context)?.settings.name;
          if (currentRoute != '/PocketPaint') {
             await _navigateToPocketPaint();
          } else {
             setState(() {});
=======
            if (imageBytes != null && mounted) {
              await _clearCanvas();
              final ui.Image image = await decodeImageFromList(imageBytes);
              await ref
                  .read(toolBoxStateProvider.notifier)
                  .runAfterPendingToolEvents(() async {
                    ref
                        .read(canvasStateProvider.notifier)
                        .setBackgroundImage(image);
                  });
              return true;
            }
          } catch (e) {
            log('error in loading file from Intent: $e');
            ToastUtils.showShortToast(
              message: 'failed to open image from file.',
            );
>>>>>>> Stashed changes
          }
          return false;
        });

    if (!imageLoaded || !mounted) return;
    final currentRoute = ModalRoute.of(context)?.settings.name;
    if (currentRoute != '/PocketPaint') {
      await _navigateToPocketPaint();
    } else {
      setState(() {});
    }
  }

  Future<List<Project>> _getProjects() async {
    return database.projectDAO.getProjects();
  }

  Future<void> _navigateToPocketPaint() async {
    await Navigator.pushNamed(context, '/PocketPaint');
     if (mounted){setState(() {});}
  }

  Future<bool> _loadProject(IOHandler ioHandler, Project project) async {
    return fileService.getFile(project.path).when(
      ok: (file) async {
        return await ioHandler.loadFromFiles(Result.ok(file));
      },
      err: (failure) {
        if (failure != LoadImageFailure.userCancelled) {
          ToastUtils.showShortToast(message: failure.message);
        }
        return false;
      },
    );
  }

<<<<<<< Updated upstream
  Future<void> _clearCanvas() {
    return ref.read(toolBoxStateProvider.notifier).runAfterPendingToolEvents(
      () async {
        ref.read(workspaceStateProvider.notifier).updateProject();
        final canvasStateNotifier = ref.read(canvasStateProvider.notifier);
        canvasStateNotifier.clearBackgroundImageAndResetDimensions();
        await canvasStateNotifier.resetCanvasWithNewCommands([]);
      },
    );
=======
  Future<void> _clearCanvas() async {
    ref.read(workspaceStateProvider.notifier).updateProject();
    final canvasStateNotifier = ref.read(canvasStateProvider.notifier);
    canvasStateNotifier.clearBackgroundImageAndResetDimensions();
    await canvasStateNotifier.resetCanvasWithNewCommands([]);
>>>>>>> Stashed changes
  }

  Future<void> _openProject(
      Project? project, IOHandler ioHandler, WidgetRef ref) async {
    if (project != null) {
      ref.read(workspaceStateProvider.notifier).performIOTask(() async {
        await ref.read(IDeviceService.sizeProvider.future);
        bool loaded = await _loadProject(ioHandler, project);
        if (loaded) {
          ref.read(workspaceStateProvider.notifier).updateProject(loadProject: project);
          _navigateToPocketPaint();
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    ToastContext().init(context);
    final localizations = AppLocalizations.of(context);

    final db = ref.watch(ProjectDatabase.provider);
    db.when(
      data: (value) => database = value,
      error: (err, stacktrace) =>
          ToastUtils.showShortToast(message: 'Error: $err'),
      loading: () {},
    );
    final ioHandler = ref.watch(IOHandler.provider);
    Project? latestModifiedProject;
    fileService = ref.watch(IFileService.provider);
    imageService = ref.watch(IImageService.provider);

    return Scaffold(
      backgroundColor: PaintroidTheme.of(context).primaryColor,
      appBar: AppBar(
        title: Text(widget.title),
        actions: const [MainOverflowMenu()],
      ),
      body: FutureBuilder(
        future: _getProjects(),
        builder: (BuildContext context, AsyncSnapshot<List<Project>> snapshot) {
          if (snapshot.connectionState == ConnectionState.done &&
              snapshot.hasData) {
            if (snapshot.data!.isNotEmpty) {
              latestModifiedProject = snapshot.data![0];
            }
            return Column(
              children: [
                Flexible(
                  flex: 2,
                  child: _ProjectPreview(
                      ioHandler: ioHandler,
                      imageService: imageService,
                      latestModifiedProject: latestModifiedProject,
                      onProjectPreviewTap: () async {
                        if (latestModifiedProject != null) {
                          _openProject(latestModifiedProject, ioHandler, ref);
                        } else {
                          await _clearCanvas();
<<<<<<< Updated upstream
                          _navigateToPocketPaint();
=======
                          await _navigateToPocketPaint();
>>>>>>> Stashed changes
                        }
                      }),
                ),
                Container(
                  color: PaintroidTheme.of(context).primaryContainerColor,
                  padding: const EdgeInsets.all(20),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      localizations.myProjects,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 20,
                        color: PaintroidTheme.of(context).onSurfaceColor,
                      ),
                    ),
                  ),
                ),
                Flexible(
                  flex: 3,
                  child: ListView.builder(
                    itemBuilder: (context, index) {
                      if (index != 0) {
                        Project project = snapshot.data![index];
                        return ProjectListTile(
                          project: project,
                          imageService: imageService,
                          index: index,
                          onTap: () async {
                            await _clearCanvas();
                            _openProject(project, ioHandler, ref);
                          },
                        );
                      }
                      return Container();
                    },
                    itemCount: snapshot.data?.length,
                  ),
                ),
              ],
            );
          } else {
            return Center(
              child: CircularProgressIndicator(
                backgroundColor: PaintroidTheme.of(context).fabBackgroundColor,
              ),
            );
          }
        },
      ),
      floatingActionButton: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          CustomActionButton(
            heroTag: 'import_image',
            icon: Icons.file_download,
            hint: localizations.menuLoadImage,
            onPressed: () async {
              await _clearCanvas();
<<<<<<< Updated upstream
              final bool imageLoaded =
                  await ioHandler.loadImage(context, this, unsavedChanges: false);
=======
              if (!context.mounted) return;
              final bool imageLoaded = await ioHandler.loadImage(
                context,
                this,
                unsavedChanges: false,
              );
>>>>>>> Stashed changes
              if (imageLoaded && mounted) {
                _navigateToPocketPaint();
              }
            },
          ),
          const SizedBox(
            height: 10,
          ),
          CustomActionButton(
            key: const ValueKey(WidgetIdentifier.newImageActionButton),
            heroTag: 'new_image',
            icon: Icons.add,
            hint: localizations.menuNewImage,
            onPressed: () async {
              await _clearCanvas();
<<<<<<< Updated upstream
              _navigateToPocketPaint();
=======
              await _navigateToPocketPaint();
>>>>>>> Stashed changes
            },
          ),
        ],
      ),
    );
  }
}

class _ProjectPreview extends StatelessWidget {
  final Project? latestModifiedProject;
  final IOHandler ioHandler;
  final IImageService imageService;
  final VoidCallback onProjectPreviewTap;

  const _ProjectPreview({
    this.latestModifiedProject,
    required this.ioHandler,
    required this.imageService,
    required this.onProjectPreviewTap,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Material(
          child: InkWell(
            onTap: onProjectPreviewTap,
            child: ImagePreview(
              project: latestModifiedProject,
              imageService: imageService,
              color: PaintroidTheme.of(context)
                  .onSurfaceColor
                  .withValues(alpha: 0.5),
            ),
          ),
        ),
        Center(
          child: IconButton(
            key: const Key('myEditIcon'),
            iconSize: 264,
            onPressed: () async {
              onProjectPreviewTap.call();
            },
            icon: latestModifiedProject == null
                ? Container(
                    height: 170.0,
                    width: 170.0,
                    decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: PaintroidTheme.of(context)
                            .outlineColor
                            .withAlpha(180)),
                    child: Center(
                      child: Icon(
                        Icons.add,
                        color: PaintroidTheme.of(context).backgroundColor,
                        size: 150.0,
                      ),
                    ),
                  )
                : const IconSvg(
                    path: 'assets/svg/ic_edit_circle.svg',
                    height: 264.0,
                    width: 264.0,
                  ),
          ),
        ),
        Align(
          alignment: AlignmentDirectional.topEnd,
          child: latestModifiedProject == null
              ? null
              : ProjectOverflowMenu(
                  key: const Key('ProjectOverflowMenu Key0'),
                  project: latestModifiedProject!,
                ),
        ),
      ],
    );
  }
}
