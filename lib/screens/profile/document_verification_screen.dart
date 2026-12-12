import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import '../../core/navigation/app_route.dart';
import '../../network/api_client.dart';
import '../../services/token_storage_service.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_ui.dart';
import '../../widgets/document_card_scan_overlay.dart';
import '../../widgets/permission_dialogs.dart';
import '../../widgets/processing_tile.dart';
import '../../widgets/skeleton_widgets.dart';

class DocumentVerificationScreen extends StatefulWidget {
  const DocumentVerificationScreen({super.key});

  @override
  State<DocumentVerificationScreen> createState() =>
      _DocumentVerificationScreenState();
}

class _DocumentVerificationScreenState
    extends State<DocumentVerificationScreen> {
  final TokenStorageService _tokenStorage = TokenStorageService();
  bool _isLoading = true;
  String? _loadError;

  static const List<String> _scanStages = [
    'Parsing document…',
    'Matching keywords…',
    'Checking format…',
    'Verifying criteria…',
  ];

  final Map<String, DocumentScanState> _scanningStates = {};
  final Map<String, Timer> _stageTimers = {};
  final Set<String> _deletingSlots = {};

  List<dynamic> _userDocuments = [];

  @override
  void initState() {
    super.initState();
    _fetchVerificationData(showFullSpinner: true);
  }

  @override
  void dispose() {
    for (final timer in _stageTimers.values) {
      timer.cancel();
    }
    _stageTimers.clear();
    super.dispose();
  }

  Future<void> _fetchVerificationData({bool showFullSpinner = false}) async {
    if (showFullSpinner) {
      setState(() {
        _isLoading = true;
        _loadError = null;
      });
    } else {
      setState(() => _loadError = null);
    }

    try {
      final docsRes = await ApiClient.instance.dio.get('/documents');

      try {
        final meRes = await ApiClient.instance.dio.get('/auth/me');
        if (meRes.statusCode == 200 && meRes.data is Map) {
          final p = Map<String, dynamic>.from(meRes.data as Map);
          await _tokenStorage.saveStudentProfile(
            email: p['email'] ?? '',
            fullName: p['full_name'] ?? '',
            education: p['education'] ?? '',
            cgpa: (p['cgpa'] is num) ? (p['cgpa'] as num).toDouble() : 0.0,
            activeBacklogs: (p['active_backlogs'] is num)
                ? (p['active_backlogs'] as num).toInt()
                : 0,
            closedBacklogs: (p['closed_backlogs'] is num)
                ? (p['closed_backlogs'] as num).toInt()
                : 0,
            skills: (p['skills'] is List) ? List<String>.from(p['skills']) : [],
          );
        }
      } catch (_) {}

      if (mounted) {
        setState(() {
          if (docsRes.statusCode == 200 &&
              docsRes.data is Map &&
              docsRes.data['documents'] is List) {
            _userDocuments = List<dynamic>.from(
              docsRes.data['documents'] as List,
            );
          }
          _isLoading = false;
          _loadError = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _loadError =
              'Could not load verification status. Check your connection and try again.';
        });
      }
    }
  }

  Future<void> _pickAndUploadDocument(
    String targetType,
    String slotTitle,
  ) async {
    final errorColor = Theme.of(context).colorScheme.error;
    final hasPermission =
        await PermissionDialogs.requestDocumentAccessPermission(
          context,
          documentTitle: slotTitle,
          fileTypesDesc: 'PDF, PNG, JPG, JPEG (Max 10MB)',
        );
    if (!hasPermission) return;

    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'png', 'jpg', 'jpeg'],
      );

      if (result.isEmpty) return;

      final file = result.first;
      final path = file.path;
      final name = file.name;
      Uint8List? bytes;
      try {
        bytes = await file.readAsBytes();
      } catch (_) {}

      if ((path == null || path.isEmpty) && (bytes == null || bytes.isEmpty)) {
        return;
      }

      await _uploadDocumentFile(targetType, slotTitle, path, name, bytes);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Could not open file picker. Please try again.'),
          backgroundColor: errorColor,
        ),
      );
    }
  }

  Future<void> _uploadDocumentFile(
    String targetType,
    String slotTitle,
    String? path,
    String name, [
    Uint8List? bytes,
  ]) async {
    _stageTimers[targetType]?.cancel();
    var stageIdx = 0;
    setState(() {
      _scanningStates[targetType] = DocumentScanState(
        status: DocumentScanStatus.processing,
        stageText: _scanStages[0],
        lastFilePath: path,
        lastFileName: name,
      );
    });

    _stageTimers[targetType] = Timer.periodic(
      const Duration(milliseconds: 1400),
      (t) {
        if (!mounted ||
            _scanningStates[targetType]?.status !=
                DocumentScanStatus.processing) {
          t.cancel();
          return;
        }
        stageIdx = (stageIdx + 1) % _scanStages.length;
        setState(() {
          final cur = _scanningStates[targetType];
          if (cur != null && cur.status == DocumentScanStatus.processing) {
            _scanningStates[targetType] = cur.copyWith(
              stageText: _scanStages[stageIdx],
            );
          }
        });
      },
    );

    try {
      final MultipartFile multipartFile;
      if (bytes != null && bytes.isNotEmpty) {
        multipartFile = MultipartFile.fromBytes(bytes, filename: name);
      } else if (path != null && path.isNotEmpty) {
        multipartFile = await MultipartFile.fromFile(path, filename: name);
      } else {
        throw Exception('No file data or path available for upload');
      }

      final formData = FormData.fromMap({
        'file': multipartFile,
        'target_type': targetType,
      });

      final response = await ApiClient.instance.dio.post(
        '/documents/upload',
        data: formData,
        options: Options(
          sendTimeout: const Duration(seconds: 90),
          receiveTimeout: const Duration(seconds: 90),
        ),
      );

      _stageTimers[targetType]?.cancel();
      _stageTimers.remove(targetType);

      if (response.statusCode == 200) {
        final resData = response.data as Map<String, dynamic>? ?? {};
        final status = resData['status'] as String? ?? 'VERIFIED';
        final overallConf = resData['overall_confidence'] ?? 95.0;

        if (targetType == 'RESUME') {
          await _tokenStorage.saveResume(fileName: name, filePath: path ?? '');
        }

        await _fetchVerificationData(showFullSpinner: false);

        if (!mounted) return;
        final semantics = AppSemanticColors.of(context);
        setState(() {
          _scanningStates[targetType] = DocumentScanState(
            status: DocumentScanStatus.success,
            stageText: status == 'VERIFIED'
                ? 'Verified ($overallConf%)'
                : 'Processed: $status',
            lastFilePath: path,
            lastFileName: name,
          );
        });

        Future.delayed(const Duration(milliseconds: 1500), () {
          if (mounted) {
            setState(() {
              _scanningStates.remove(targetType);
            });
          }
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              status == 'VERIFIED'
                  ? '$slotTitle verified ($overallConf% confidence).'
                  : 'Document uploaded. Status: $status.',
            ),
            backgroundColor: status == 'VERIFIED'
                ? semantics.success
                : semantics.warning,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } on DioException catch (e) {
      _stageTimers[targetType]?.cancel();
      _stageTimers.remove(targetType);

      if (!mounted) return;
      if (e.type == DioExceptionType.receiveTimeout ||
          e.type == DioExceptionType.connectionTimeout) {
        await _fetchVerificationData();
        setState(() {
          _scanningStates.remove(targetType);
        });
        return;
      }

      var errorMsg = 'Verification failed. Ensure the document is clear.';
      if (e.response?.data is Map &&
          (e.response!.data as Map).containsKey('detail')) {
        errorMsg = e.response!.data['detail'].toString();
      }

      setState(() {
        _scanningStates[targetType] = DocumentScanState(
          status: DocumentScanStatus.error,
          errorMessage: errorMsg,
          lastFilePath: path,
          lastFileName: name,
        );
      });
    } catch (_) {
      _stageTimers[targetType]?.cancel();
      _stageTimers.remove(targetType);

      if (!mounted) return;
      setState(() {
        _scanningStates[targetType] = DocumentScanState(
          status: DocumentScanStatus.error,
          errorMessage: 'Upload failed. Please try again.',
          lastFilePath: path,
          lastFileName: name,
        );
      });
    }
  }

  void _retryUpload(String targetType, String slotTitle) {
    final cur = _scanningStates[targetType];
    if (cur?.lastFilePath != null && cur!.lastFilePath!.isNotEmpty) {
      _uploadDocumentFile(
        targetType,
        slotTitle,
        cur.lastFilePath!,
        cur.lastFileName ?? 'document',
      );
    } else {
      _pickAndUploadDocument(targetType, slotTitle);
    }
  }

  void _dismissScanError(String targetType) {
    setState(() {
      _scanningStates.remove(targetType);
    });
  }

  Map<String, dynamic>? _findDocForType(String docTypeKey) {
    if (_userDocuments.isEmpty) return null;
    for (final doc in _userDocuments) {
      final t = doc['document_type']?.toString().toUpperCase() ?? '';
      final target = doc['target_type']?.toString().toUpperCase() ?? '';

      if (target.isNotEmpty) {
        if (docTypeKey == 'RESUME' && target == 'RESUME') return doc;
        if (docTypeKey == 'TENTH' && target == 'TENTH_MARKSHEET') return doc;
        if (docTypeKey == 'TWELFTH_OR_DIPLOMA' &&
            target == 'TWELFTH_OR_DIPLOMA') {
          return doc;
        }
        if (docTypeKey == 'UG_MARKSHEET' && target == 'UG_MARKSHEET') {
          return doc;
        }
      } else {
        if (docTypeKey == 'RESUME' && t == 'RESUME') return doc;
        if (docTypeKey == 'TENTH' && t == 'TENTH_MARKSHEET') return doc;
        if (docTypeKey == 'TWELFTH_OR_DIPLOMA' &&
            (t == 'TWELFTH_MARKSHEET' || t == 'DIPLOMA_MARKSHEET')) {
          return doc;
        }
        if (docTypeKey == 'UG_MARKSHEET' && t == 'UG_MARKSHEET') return doc;
      }
    }
    return null;
  }

  Future<void> _confirmAndRemoveDocument(
    Map<String, dynamic>? docRecord,
    String targetType,
    String title,
  ) async {
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);

    final confirmed = await AppRoute.showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.delete_outline_rounded, color: theme.colorScheme.error),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text('Remove $title?', overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
        content: const Text(
          'This removes the document and any fields extracted from it.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: theme.colorScheme.error,
              foregroundColor: theme.colorScheme.onError,
            ),
            child: const Text('Remove'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() {
      _deletingSlots.add(targetType);
    });

    try {
      final docId = docRecord?['document_id']?.toString() ?? targetType;
      await ApiClient.instance.dio.delete(
        '/documents/$docId',
        queryParameters: {'target_type': targetType},
      );

      if (targetType == 'RESUME') {
        try {
          await ApiClient.instance.dio.delete('/auth/resume');
        } catch (_) {}
        await _tokenStorage.clearResume();
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('$title removed.'),
            backgroundColor: semantics.success,
          ),
        );
      }

      await _fetchVerificationData(showFullSpinner: false);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Could not remove document. Please try again.'),
            backgroundColor: theme.colorScheme.error,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _deletingSlots.remove(targetType);
        });
      }
    }
  }

  Future<void> _showDocumentDetails(
    Map<String, dynamic>? docRecord,
    String title,
    String targetType,
  ) async {
    if (docRecord == null) return;
    final theme = Theme.of(context);
    final filename = docRecord['filename']?.toString() ?? 'Document';
    final fileUrl = docRecord['file_url']?.toString();
    final gridFileId = docRecord['grid_file_id']?.toString();
    final isImage =
        filename.toLowerCase().endsWith('.jpg') ||
        filename.toLowerCase().endsWith('.jpeg') ||
        filename.toLowerCase().endsWith('.png') ||
        filename.toLowerCase().endsWith('.webp');

    AppRoute.showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(
        child: Card(
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: AppSpacing.xl,
              vertical: AppSpacing.lg,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                ),
                SizedBox(width: AppSpacing.md),
                Text('Loading document…'),
              ],
            ),
          ),
        ),
      ),
    );

    Uint8List? fileBytes;
    try {
      var downloadPath = fileUrl ?? '';
      if (downloadPath.isEmpty && gridFileId != null) {
        downloadPath = '/api/v1/files/$gridFileId';
      }
      if (downloadPath.isNotEmpty) {
        final response = await ApiClient.instance.dio.get<List<int>>(
          downloadPath,
          options: Options(responseType: ResponseType.bytes),
        );
        if (response.statusCode == 200 && response.data != null) {
          fileBytes = Uint8List.fromList(response.data!);
        }
      }
    } catch (_) {}

    if (mounted) {
      Navigator.of(context, rootNavigator: true).pop();
    }

    if (fileBytes == null || fileBytes.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not open "$filename".'),
          backgroundColor: theme.colorScheme.error,
        ),
      );
      return;
    }

    final tempDir = Directory.systemTemp;
    final tempFile = File('${tempDir.path}/$filename');
    await tempFile.writeAsBytes(fileBytes);

    if (!mounted) return;

    if (isImage) {
      AppRoute.showDialog(
        context: context,
        builder: (_) => Dialog.fullscreen(
          child: Scaffold(
            backgroundColor: Colors.black,
            appBar: AppBar(
              backgroundColor: Colors.black,
              foregroundColor: Colors.white,
              title: Text(filename),
              actions: [
                IconButton(
                  icon: const Icon(Icons.open_in_new_rounded),
                  tooltip: 'Open in external viewer',
                  onPressed: () async {
                    final allow =
                        await PermissionDialogs.requestExternalViewerPermission(
                          context,
                          filename: filename,
                          viewerType: 'Gallery / Photos',
                        );
                    if (allow) {
                      OpenFilex.open(tempFile.path);
                    }
                  },
                ),
              ],
            ),
            body: SafeArea(
              child: Center(
                child: InteractiveViewer(
                  minScale: 0.5,
                  maxScale: 5.0,
                  child: Image.memory(fileBytes!, fit: BoxFit.contain),
                ),
              ),
            ),
          ),
        ),
      );
    } else {
      final allow = await PermissionDialogs.requestExternalViewerPermission(
        context,
        filename: filename,
        viewerType: 'PDF Document Reader',
      );
      if (!allow) return;

      final result = await OpenFilex.open(tempFile.path);
      if (result.type != ResultType.done && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Opened "$filename" (${result.message}).'),
            backgroundColor: theme.colorScheme.primary,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final semantics = AppSemanticColors.of(context);

    return AppScreenScaffold(
      title: 'Documents',
      useHorizontalPadding: false,
      actions: [
        IconButton(
          icon: const Icon(Icons.refresh_rounded),
          onPressed: () => _fetchVerificationData(showFullSpinner: false),
          tooltip: 'Refresh',
        ),
      ],
      body: _isLoading
          ? const DocumentVerificationSkeleton()
          : _loadError != null && _userDocuments.isEmpty
          ? ErrorState(
              message: _loadError!,
              onRetry: () => _fetchVerificationData(showFullSpinner: true),
            )
          : RefreshIndicator(
              onRefresh: () => _fetchVerificationData(showFullSpinner: false),
              child: ListView(
                padding: AppSpacing.screen(context),
                children: [
                  const SectionHeader(title: 'Academic documents'),
                  const SizedBox(height: AppSpacing.md),
                  _buildDocumentSlotCard(
                    isDark: isDark,
                    targetType: 'RESUME',
                    title: 'Resume / CV',
                    icon: Icons.description_rounded,
                    docRecord: _findDocForType('RESUME'),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _buildDocumentSlotCard(
                    isDark: isDark,
                    targetType: 'TENTH_MARKSHEET',
                    title: 'Class 10th marksheet',
                    icon: Icons.workspace_premium_rounded,
                    docRecord: _findDocForType('TENTH'),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _buildDocumentSlotCard(
                    isDark: isDark,
                    targetType: 'TWELFTH_OR_DIPLOMA',
                    title: 'Class 12th / Diploma marksheet',
                    icon: Icons.school_rounded,
                    docRecord: _findDocForType('TWELFTH_OR_DIPLOMA'),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _buildDocumentSlotCard(
                    isDark: isDark,
                    targetType: 'UG_MARKSHEET',
                    title: 'Current UG marksheet',
                    icon: Icons.analytics_rounded,
                    docRecord: _findDocForType('UG_MARKSHEET'),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  AppCard(
                    color: theme.colorScheme.surfaceContainerLow,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.lock_outline_rounded,
                          size: 18,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Text(
                            'Verified academic fields are locked from manual editing. Upload an updated document to request changes.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: semantics.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildDocumentSlotCard({
    required bool isDark,
    required String targetType,
    required String title,
    required IconData icon,
    required Map<String, dynamic>? docRecord,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final semantics = AppSemanticColors.of(context);

    final scanState = _scanningStates[targetType];
    final isProcessing = scanState?.status == DocumentScanStatus.processing;
    final isDeleting = _deletingSlots.contains(targetType);
    final status =
        docRecord?['processing_status']?.toString().toUpperCase() ??
        'NOT_UPLOADED';
    final filename = docRecord?['filename']?.toString();
    final confidence =
        (docRecord?['validation_confidence'] as num?)?.toDouble() ??
        (docRecord?['overall_confidence'] as num?)?.toDouble() ??
        95.0;

    Color statusColor;
    Color statusBg;
    String statusLabel;
    IconData? statusIcon;

    switch (status) {
      case 'VERIFIED':
        statusColor = semantics.success;
        statusBg = semantics.successBg;
        statusLabel = 'Verified (${confidence.toInt()}%)';
        statusIcon = Icons.check_circle_rounded;
        break;
      case 'REVIEW_REQUIRED':
        statusColor = semantics.warning;
        statusBg = semantics.warningBg;
        statusLabel = 'Review required';
        statusIcon = Icons.warning_amber_rounded;
        break;
      case 'MANUAL_REVIEW':
        statusColor = semantics.warning;
        statusBg = semantics.warningBg;
        statusLabel = 'Manual review';
        statusIcon = Icons.schedule_rounded;
        break;
      case 'FAILED':
        statusColor = scheme.error;
        statusBg = semantics.errorBg;
        statusLabel = 'Verification failed';
        statusIcon = Icons.error_outline_rounded;
        break;
      default:
        statusColor = semantics.textSecondary;
        statusBg = semantics.mutedSurface;
        statusLabel = '';
        statusIcon = null;
    }

    return ProcessingTile(
      isProcessing: isProcessing,
      statusLabel: scanState?.stageText,
      borderRadius: AppSpacing.cardRadius,
      child: Stack(
        children: [
          AppCard(
            borderColor: status == 'VERIFIED'
                ? semantics.success.withValues(alpha: 0.45)
                : null,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: status == 'VERIFIED'
                            ? semantics.successBg
                            : scheme.primaryContainer,
                        borderRadius: BorderRadius.circular(
                          AppSpacing.chipRadius,
                        ),
                      ),
                      child: Icon(
                        icon,
                        color: status == 'VERIFIED'
                            ? semantics.success
                            : scheme.primary,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: theme.textTheme.titleMedium,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (status != 'NOT_UPLOADED' &&
                              statusLabel.isNotEmpty) ...[
                            const SizedBox(height: AppSpacing.xs),
                            AppStatusBadge(
                              icon: statusIcon,
                              label: statusLabel,
                              foregroundColor: statusColor,
                              backgroundColor: statusBg,
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    if (isProcessing || isDeleting)
                      const SizedBox(
                        width: 48,
                        height: 48,
                        child: Center(
                          child: SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                      )
                    else if (status == 'NOT_UPLOADED')
                      IconButton(
                        onPressed: () =>
                            _pickAndUploadDocument(targetType, title),
                        icon: Icon(
                          Icons.cloud_upload_outlined,
                          color: scheme.primary,
                        ),
                        tooltip: 'Upload $title',
                        style: IconButton.styleFrom(
                          backgroundColor: scheme.primaryContainer,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(
                              AppSpacing.chipRadius,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                if (status != 'NOT_UPLOADED' &&
                    docRecord != null &&
                    filename != null) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: [
                      Icon(
                        Icons.attach_file_rounded,
                        size: 16,
                        color: scheme.primary,
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Expanded(
                        child: Text(
                          filename,
                          style: theme.textTheme.bodySmall,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
                if (status == 'REVIEW_REQUIRED' ||
                    status == 'MANUAL_REVIEW' ||
                    status == 'FAILED') ...[
                  const SizedBox(height: AppSpacing.sm),
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    decoration: BoxDecoration(
                      color: status == 'FAILED'
                          ? semantics.errorBg
                          : semantics.warningBg,
                      borderRadius: BorderRadius.circular(
                        AppSpacing.chipRadius,
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          status == 'FAILED'
                              ? Icons.error_outline_rounded
                              : Icons.info_outline_rounded,
                          size: 16,
                          color: status == 'FAILED'
                              ? scheme.error
                              : semantics.warning,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Text(
                            _issueSummary(docRecord, status),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: status == 'FAILED'
                                  ? scheme.error
                                  : semantics.warning,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (status != 'NOT_UPLOADED') ...[
                  const Divider(height: AppSpacing.xl),
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.xs,
                    children: [
                      _slotAction(
                        label: 'Show',
                        icon: Icons.visibility_outlined,
                        color: scheme.primary,
                        onPressed: (isProcessing || isDeleting)
                            ? null
                            : () => _showDocumentDetails(
                                docRecord,
                                title,
                                targetType,
                              ),
                      ),
                      _slotAction(
                        label: 'Replace',
                        icon: Icons.sync_rounded,
                        color: semantics.success,
                        onPressed: (isProcessing || isDeleting)
                            ? null
                            : () => _pickAndUploadDocument(targetType, title),
                      ),
                      if (status == 'REVIEW_REQUIRED' ||
                          status == 'MANUAL_REVIEW')
                        _slotAction(
                          label: 'Dispute',
                          icon: Icons.flag_outlined,
                          color: semantics.warning,
                          onPressed: (isProcessing || isDeleting)
                              ? null
                              : () => _showSlotDisputeDialog(targetType, title),
                        ),
                      _slotAction(
                        label: 'Remove',
                        icon: Icons.delete_outline_rounded,
                        color: scheme.error,
                        onPressed: (isProcessing || isDeleting)
                            ? null
                            : () => _confirmAndRemoveDocument(
                                docRecord,
                                targetType,
                                title,
                              ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (scanState != null &&
              (scanState.status == DocumentScanStatus.success ||
                  scanState.status == DocumentScanStatus.error))
            Positioned.fill(
              child: DocumentCardScanOverlay(
                status: scanState.status,
                stageText: scanState.stageText,
                errorMessage: scanState.errorMessage,
                onRetry: () => _retryUpload(targetType, title),
                onDismiss: () => _dismissScanError(targetType),
                isDark: isDark,
              ),
            ),
        ],
      ),
    );
  }

  String _issueSummary(Map<String, dynamic>? docRecord, String status) {
    final valErrors = docRecord?['validation_errors'] as List?;
    if (valErrors != null && valErrors.isNotEmpty) {
      return valErrors.join('\n');
    }
    final warnings = docRecord?['warnings'] as List?;
    if (warnings != null && warnings.isNotEmpty) {
      return warnings.join('\n');
    }
    final reasons = docRecord?['reasons'] as List?;
    if (reasons != null && reasons.isNotEmpty) {
      return reasons.join('\n');
    }
    final extConf = docRecord?['extraction_confidence'];
    if (extConf != null && (extConf as num) < 40.0) {
      return 'Low extraction confidence ($extConf%). Replace with a clearer file.';
    }
    final valConf = docRecord?['validation_confidence'];
    if (valConf != null && (valConf as num) < 70.0) {
      return 'Low verification confidence ($valConf%). Coordinator review required.';
    }
    if (status == 'FAILED') {
      return 'Could not verify automatically. Upload a clearer file.';
    }
    return 'Coordinator review required. You can replace the file or flag a dispute.';
  }

  Widget _slotAction({
    required String label,
    required IconData icon,
    required Color color,
    required VoidCallback? onPressed,
  }) {
    return TextButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 16, color: color),
      label: Text(label, style: TextStyle(color: color)),
      style: TextButton.styleFrom(
        minimumSize: const Size(0, AppSpacing.minTapTarget),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      ),
    );
  }

  void _showSlotDisputeDialog(String targetType, String title) {
    var fieldKey = 'CGPA';
    if (targetType == 'TENTH_MARKSHEET') {
      fieldKey = 'tenth_percentage';
    } else if (targetType == 'TWELFTH_MARKSHEET') {
      fieldKey = 'twelfth_percentage';
    } else if (targetType == 'DIPLOMA_CERTIFICATE') {
      fieldKey = 'diploma_cgpa';
    } else if (targetType == 'RESUME') {
      fieldKey = 'skills';
    }

    final reasonController = TextEditingController();
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);

    AppRoute.showDialog(
      context: context,
      builder: (dCtx) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.flag_rounded, color: semantics.warning),
            const SizedBox(width: AppSpacing.sm),
            Expanded(child: Text('Flag $title')),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Describe the issue so a placement coordinator can check the original document.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: semantics.textSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: reasonController,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Correction details',
                  hintText: 'e.g. Marksheet shows 85.4%',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              final reason = reasonController.text.trim();
              Navigator.pop(dCtx);
              try {
                await ApiClient.instance.dio.post(
                  '/documents/profile/verified-data/$fieldKey/flag',
                  data: {'reason': reason},
                );
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('$title flagged for review.'),
                      backgroundColor: semantics.success,
                    ),
                  );
                  _fetchVerificationData(showFullSpinner: false);
                }
              } catch (_) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: const Text('Could not submit request.'),
                      backgroundColor: theme.colorScheme.error,
                    ),
                  );
                }
              }
            },
            child: const Text('Submit'),
          ),
        ],
      ),
    ).whenComplete(reasonController.dispose);
  }
}
