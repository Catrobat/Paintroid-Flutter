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
  ProjectDatabase? _database;
  Future<List<Project>>? _projectsFuture;
  late IFileService fileService;
  late IImageService imageService;
  bool _isSearching = false;
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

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

    ref.read(workspaceStateProvider.notifier).performIOTask(() async {
      try {
        final platform = const MethodChannel('org.catrobat.paintroid/file_handler');
        final Uint8List? imageBytes = await platform.invokeMethod('getFileBytes', {'uri': uri});

        if (imageBytes != null && mounted) {
          _clearCanvas();
          final ui.Image image = await decodeImageFromList(imageBytes);
          ref.read(canvasStateProvider.notifier).setBackgroundImage(image);
          if (!mounted) return;
          final currentRoute = ModalRoute.of(context)?.settings.name;
          if (currentRoute != '/PocketPaint') {
             await _navigateToPocketPaint();
          } else {
             setState(() {});
          }
        }
      } catch (e) {
        log('error in loading file from Intent: $e');
        ToastUtils.showShortToast(message: 'failed to open image from file.');
      }
    });
  }

  Future<List<Project>> _getProjects() async {
    return _database!.projectDAO.getProjects();
  }

  Future<void> _navigateToPocketPaint() async {
    await Navigator.pushNamed(context, '/PocketPaint');
    if (mounted) {
      setState(() {
        if (_database != null) {
          _projectsFuture = _getProjects();
        }
      });
    }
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

  void _clearCanvas() {
    ref.read(workspaceStateProvider.notifier).updateProject();
    ref.read(canvasStateProvider.notifier)
      ..clearBackgroundImageAndResetDimensions()
      ..resetCanvasWithNewCommands([]);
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

  void _startSearch() {
    setState(() {
      _isSearching = true;
    });
  }

  void _stopSearch() {
    setState(() {
      _isSearching = false;
      _searchQuery = '';
      _searchController.clear();
    });
  }

  void _clearSearch() {
    setState(() {
      _searchQuery = '';
      _searchController.clear();
    });
  }

  void _onSearchChanged(String query) {
    setState(() {
      _searchQuery = query;
    });
  }

  List<Project> _filterProjects(List<Project> projects) {
    final trimmedQuery = _searchQuery.trim().toLowerCase();
    if (trimmedQuery.isEmpty) {
      return projects;
    }
    return projects
        .where((project) => project.name.toLowerCase().contains(trimmedQuery))
        .toList();
  }

  PreferredSizeWidget _buildAppBar(
    BuildContext context,
    AppLocalizations localizations,
  ) {
    if (_isSearching) {
      final onPrimaryColor = PaintroidTheme.of(context).onPrimaryColor;
      final materialLocalizations = MaterialLocalizations.of(context);
      return AppBar(
        leading: IconButton(
          key: const ValueKey(WidgetIdentifier.searchCloseButton),
          icon: const Icon(Icons.arrow_back),
          tooltip: materialLocalizations.backButtonTooltip,
          onPressed: _stopSearch,
        ),
        title: TextField(
          key: const ValueKey(WidgetIdentifier.searchField),
          controller: _searchController,
          autofocus: true,
          onChanged: _onSearchChanged,
          style: TextStyle(color: onPrimaryColor),
          cursorColor: onPrimaryColor,
          decoration: InputDecoration(
            hintText: localizations.searchProjects,
            hintStyle: TextStyle(
              color: onPrimaryColor.withValues(alpha: 0.7),
            ),
            border: InputBorder.none,
          ),
        ),
        actions: [
          if (_searchQuery.isNotEmpty)
            IconButton(
              key: const ValueKey(WidgetIdentifier.searchClearButton),
              icon: const Icon(Icons.close),
              tooltip: materialLocalizations.closeButtonTooltip,
              onPressed: _clearSearch,
            ),
          const MainOverflowMenu(),
        ],
      );
    }

    return AppBar(
      title: Text(widget.title),
      actions: [
        IconButton(
          key: const ValueKey(WidgetIdentifier.searchButton),
          icon: const Icon(Icons.search),
          tooltip: localizations.searchProjects,
          onPressed: _startSearch,
        ),
        const MainOverflowMenu(),
      ],
    );
  }

  Widget _buildSearchResults(
    BuildContext context,
    AppLocalizations localizations,
    List<Project> projects,
    IOHandler ioHandler,
  ) {
    final filteredProjects = _filterProjects(projects);
    if (filteredProjects.isEmpty) {
      return Center(
        child: Text(
          localizations.noProjectsFound,
          style: TextStyle(
            color: PaintroidTheme.of(context).onPrimaryColor,
            fontSize: 16,
          ),
        ),
      );
    }

    return ListView.builder(
      itemCount: filteredProjects.length,
      itemBuilder: (context, index) {
        final project = filteredProjects[index];
        return ProjectListTile(
          key: ValueKey('search_${project.id ?? project.path}_$index'),
          project: project,
          imageService: imageService,
          index: index,
          onTap: () async {
            _clearCanvas();
            _openProject(project, ioHandler, ref);
          },
        );
      },
    );
  }

  Widget _buildDefaultBody(
    BuildContext context,
    AppLocalizations localizations,
    List<Project> projects,
    IOHandler ioHandler,
  ) {
    Project? latestModifiedProject;
    if (projects.isNotEmpty) {
      latestModifiedProject = projects[0];
    }

    return Column(
      children: [
        Flexible(
          flex: 2,
          child: _ProjectPreview(
            ioHandler: ioHandler,
            imageService: imageService,
            latestModifiedProject: latestModifiedProject,
            onProjectPreviewTap: () {
              if (latestModifiedProject != null) {
                _openProject(latestModifiedProject, ioHandler, ref);
              } else {
                _clearCanvas();
                _navigateToPocketPaint();
              }
            },
          ),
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
                final project = projects[index];
                return ProjectListTile(
                  project: project,
                  imageService: imageService,
                  index: index,
                  onTap: () async {
                    _clearCanvas();
                    _openProject(project, ioHandler, ref);
                  },
                );
              }
              return Container();
            },
            itemCount: projects.length,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    ToastContext().init(context);
    final localizations = AppLocalizations.of(context);

    ref.listen<AsyncValue<ProjectDatabase>>(
      ProjectDatabase.provider,
      (_, next) {
        next.whenData((value) {
          _database = value;
          _projectsFuture = _getProjects();
        });
      },
    );

    final db = ref.watch(ProjectDatabase.provider);
    db.when(
      data: (value) {
        if (_database == null) {
          _database = value;
          _projectsFuture = _getProjects();
        }
      },
      error: (err, stacktrace) =>
          ToastUtils.showShortToast(message: 'Error: $err'),
      loading: () {},
    );
    final ioHandler = ref.watch(IOHandler.provider);
    fileService = ref.watch(IFileService.provider);
    imageService = ref.watch(IImageService.provider);

    return PopScope(
      canPop: !_isSearching,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _isSearching) {
          _stopSearch();
        }
      },
      child: Scaffold(
        backgroundColor: PaintroidTheme.of(context).primaryColor,
        appBar: _buildAppBar(context, localizations),
        body: FutureBuilder(
          future: _projectsFuture,
          builder: (BuildContext context, AsyncSnapshot<List<Project>> snapshot) {
            if (snapshot.connectionState == ConnectionState.done &&
                snapshot.hasError) {
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.error_outline,
                      size: 48,
                      color: PaintroidTheme.of(context).onPrimaryColor,
                    ),
                    const SizedBox(height: 12),
                    TextButton.icon(
                      onPressed: () {
                        if (_database != null) {
                          setState(() {
                            _projectsFuture = _getProjects();
                          });
                        }
                      },
                      icon: Icon(
                        Icons.refresh,
                        color: PaintroidTheme.of(context).onPrimaryColor,
                      ),
                      label: Text(
                        localizations.retry,
                        style: TextStyle(
                          color: PaintroidTheme.of(context).onPrimaryColor,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }
            if (snapshot.connectionState == ConnectionState.done &&
                snapshot.hasData) {
              final projects = snapshot.data!;
              return _isSearching
                  ? _buildSearchResults(context, localizations, projects, ioHandler)
                  : _buildDefaultBody(context, localizations, projects, ioHandler);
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
              _clearCanvas();
              final bool imageLoaded =
                  await ioHandler.loadImage(context, this, unsavedChanges: false);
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
              _clearCanvas();
              _navigateToPocketPaint();
            },
          ),
        ],
      ),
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
