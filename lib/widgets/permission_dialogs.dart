import 'package:flutter/material.dart';
import '../core/navigation/app_route.dart';
import '../theme/app_spacing.dart';

/// Centralized confirmation dialogs for file access and external app launches.
class PermissionDialogs {
  static Future<bool> _showPermissionDialog(
    BuildContext context, {
    required IconData icon,
    required Color accentColor,
    required String title,
    required String message,
    required String confirmLabel,
    required IconData confirmIcon,
    String? supportingText,
    String? calloutText,
    IconData? calloutIcon,
    bool isUrlCallout = false,
  }) async {
    final theme = Theme.of(context);
    final result = await AppRoute.showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        titlePadding: const EdgeInsets.fromLTRB(
          AppSpacing.xl,
          AppSpacing.xl,
          AppSpacing.xl,
          AppSpacing.sm,
        ),
        contentPadding: const EdgeInsets.fromLTRB(
          AppSpacing.xl,
          AppSpacing.sm,
          AppSpacing.xl,
          AppSpacing.md,
        ),
        actionsPadding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          0,
          AppSpacing.lg,
          AppSpacing.lg,
        ),
        title: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: accentColor, size: 22),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Text(title, style: theme.textTheme.titleMedium),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                message,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurface,
                ),
              ),
              if (supportingText != null) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(supportingText, style: theme.textTheme.bodySmall),
              ],
              if (calloutText != null) ...[
                const SizedBox(height: AppSpacing.md),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(AppSpacing.chipRadius),
                    border: Border.all(color: theme.colorScheme.outlineVariant),
                  ),
                  child: isUrlCallout
                      ? SelectableText(
                          calloutText,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: accentColor,
                            fontFamily: 'monospace',
                          ),
                          maxLines: 2,
                        )
                      : Row(
                          children: [
                            if (calloutIcon != null) ...[
                              Icon(calloutIcon, size: 18, color: accentColor),
                              const SizedBox(width: AppSpacing.sm),
                            ],
                            Expanded(
                              child: Text(
                                calloutText,
                                style: theme.textTheme.bodySmall,
                              ),
                            ),
                          ],
                        ),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.of(ctx).pop(true),
            icon: Icon(confirmIcon, size: 18),
            label: Text(confirmLabel),
            style: FilledButton.styleFrom(
              backgroundColor: accentColor,
              foregroundColor: ThemeData.estimateBrightnessForColor(accentColor) == Brightness.dark
                  ? Colors.white
                  : Colors.black,
            ),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  /// Prompts permission before opening system file picker / gallery.
  static Future<bool> requestDocumentAccessPermission(
    BuildContext context, {
    required String documentTitle,
    String? fileTypesDesc,
  }) {
    final primary = Theme.of(context).colorScheme.primary;
    return _showPermissionDialog(
      context,
      icon: Icons.folder_open_rounded,
      accentColor: primary,
      title: 'Access files and photos',
      message: 'Allow TalentLOQ to choose your $documentTitle from your device.',
      supportingText:
          fileTypesDesc != null ? 'Supported formats: $fileTypesDesc' : null,
      calloutText:
          'Documents are encrypted and used only for verification.',
      calloutIcon: Icons.shield_outlined,
      confirmLabel: 'Choose file',
      confirmIcon: Icons.check_rounded,
    );
  }

  /// Prompts confirmation before leaving TalentLOQ to open an external app or link.
  static Future<bool> requestExternalAppPermission(
    BuildContext context, {
    required String appName,
    required String targetUrl,
    IconData? icon,
    Color? brandColor,
  }) {
    return _showPermissionDialog(
      context,
      icon: icon ?? Icons.open_in_new_rounded,
      accentColor: brandColor ?? Theme.of(context).colorScheme.primary,
      title: 'Open in $appName?',
      message: 'This opens the link in $appName:',
      calloutText: targetUrl,
      isUrlCallout: true,
      supportingText: 'Continue to $appName?',
      confirmLabel: 'Open $appName',
      confirmIcon: Icons.arrow_outward_rounded,
    );
  }

  /// Prompts confirmation before opening an external PDF or image viewer app.
  static Future<bool> requestExternalViewerPermission(
    BuildContext context, {
    required String filename,
    required String viewerType,
  }) {
    return _showPermissionDialog(
      context,
      icon: Icons.open_in_browser_rounded,
      accentColor: Theme.of(context).colorScheme.primary,
      title: 'Open in $viewerType?',
      message: 'Open "$filename" in your device $viewerType app?',
      confirmLabel: 'Open viewer',
      confirmIcon: Icons.check_rounded,
    );
  }
}
