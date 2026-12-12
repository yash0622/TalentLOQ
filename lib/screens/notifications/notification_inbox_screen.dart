import 'package:flutter/material.dart';
import '../../core/motion/app_motion.dart';
import '../../services/notification_inbox_service.dart';
import '../../services/notification_service.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_ui.dart';
import '../../widgets/skeleton_widgets.dart';

class NotificationInboxScreen extends StatefulWidget {
  const NotificationInboxScreen({super.key});

  @override
  State<NotificationInboxScreen> createState() => _NotificationInboxScreenState();
}

class _NotificationInboxScreenState extends State<NotificationInboxScreen> {
  final NotificationInboxService _inboxService = NotificationInboxService.instance;
  final ScrollController _scrollController = ScrollController();

  List<NotificationInboxItem> _items = [];
  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _hasMore = false;
  String? _nextCursor;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _fetchInitial();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    if (_scrollController.position.pixels >=
            _scrollController.position.maxScrollExtent - 200 &&
        !_isLoadingMore &&
        _hasMore) {
      _fetchMore();
    }
  }

  Future<void> _fetchInitial() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final res = await _inboxService.getNotifications(limit: 20);
      if (mounted) {
        setState(() {
          _items = res.items;
          _nextCursor = res.nextCursor;
          _hasMore = res.hasMore;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Couldn\'t load notifications. Check your connection and try again.';
        });
      }
    }
  }

  Future<void> _fetchMore() async {
    if (_nextCursor == null || _isLoadingMore) return;
    setState(() => _isLoadingMore = true);
    try {
      final res = await _inboxService.getNotifications(cursor: _nextCursor, limit: 20);
      if (mounted) {
        setState(() {
          _items.addAll(res.items);
          _nextCursor = res.nextCursor;
          _hasMore = res.hasMore;
          _isLoadingMore = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoadingMore = false);
    }
  }

  Future<void> _markAllRead() async {
    final success = await _inboxService.markAllAsRead();
    if (success && mounted) {
      setState(() {
        _items = _items.map((item) => item.copyWith(read: true)).toList();
      });
    }
  }

  Future<void> _onItemTapped(NotificationInboxItem item) async {
    if (!item.read) {
      await _inboxService.markAsRead(item.id);
      if (mounted) {
        setState(() {
          final idx = _items.indexWhere((i) => i.id == item.id);
          if (idx != -1) {
            _items[idx] = _items[idx].copyWith(read: true);
          }
        });
      }
    }
    NotificationService.instance.handleDeepLink(item.data);
  }

  IconData _getTypeIcon(String type) {
    switch (type.toLowerCase()) {
      case 'drive_published':
      case 'company_published':
        return Icons.business_center_rounded;
      case 'deadline_reminder':
        return Icons.timer_outlined;
      case 'round_outcome':
      case 'applicant_shortlisted':
        return Icons.how_to_reg_rounded;
      case 'offer':
      case 'offer_recorded':
        return Icons.verified_rounded;
      case 'chat_message':
        return Icons.chat_bubble_outline_rounded;
      case 'document_status':
        return Icons.description_outlined;
      default:
        return Icons.notifications_none_rounded;
    }
  }

  Color _getTypeColor(BuildContext context, String type) {
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);
    switch (type.toLowerCase()) {
      case 'offer':
      case 'offer_recorded':
        return semantics.success;
      case 'deadline_reminder':
        return semantics.warning;
      case 'chat_message':
        return semantics.info;
      default:
        return theme.colorScheme.primary;
    }
  }

  String _formatTime(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return '${dt.day}/${dt.month}/${dt.year}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasUnread = _items.any((i) => !i.read);

    return AppScreenScaffold(
      title: 'Notifications',
      useHorizontalPadding: false,
      actions: [
        if (hasUnread)
          TextButton.icon(
            onPressed: _markAllRead,
            icon: const Icon(Icons.done_all_rounded, size: 18),
            label: const Text('Mark all read'),
          ),
      ],
      body: AppAnimatedSwitcher(
        duration: AppMotion.normal,
        child: _isLoading
            ? ListView.separated(
                key: const ValueKey('loading'),
                padding: const EdgeInsets.all(AppSpacing.lg),
                physics: const NeverScrollableScrollPhysics(),
                itemCount: 6,
                separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.md),
                itemBuilder: (_, _) => const ApplicantRowSkeleton(),
              )
            : _errorMessage != null && _items.isEmpty
                ? KeyedSubtree(
                    key: const ValueKey('error'),
                    child: ErrorState(
                      message: _errorMessage!,
                      onRetry: _fetchInitial,
                    ),
                  )
                : _items.isEmpty
                    ? RefreshIndicator(
                        key: const ValueKey('empty'),
                        onRefresh: _fetchInitial,
                        child: ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: const [
                            SizedBox(height: 80),
                            EmptyState(
                              icon: Icons.notifications_off_outlined,
                              message: 'No notifications yet',
                              subtitle: 'Updates on drives and interviews appear here.',
                            ),
                          ],
                        ),
                      )
                    : RefreshIndicator(
                        key: const ValueKey('list'),
                        onRefresh: _fetchInitial,
                        child: ListView.separated(
                          controller: _scrollController,
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                          itemCount: _items.length + (_isLoadingMore ? 1 : 0),
                          separatorBuilder: (_, _) => const Divider(height: 1),
                          itemBuilder: (context, index) {
                            if (index == _items.length) {
                              return const Padding(
                                padding: EdgeInsets.all(AppSpacing.md),
                                child: ApplicantRowSkeleton(),
                              );
                            }

                            final item = _items[index];
                            final icon = _getTypeIcon(item.type);
                            final color = _getTypeColor(context, item.type);

                            return ListTile(
                              onTap: () => _onItemTapped(item),
                              tileColor: item.read
                                  ? null
                                  : theme.colorScheme.primary.withValues(alpha: 0.04),
                              leading: CircleAvatar(
                                backgroundColor: color.withValues(alpha: 0.12),
                                foregroundColor: color,
                                radius: 20,
                                child: Icon(icon, size: 20),
                              ),
                              title: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      item.title,
                                      style: theme.textTheme.titleSmall?.copyWith(
                                        fontWeight:
                                            item.read ? FontWeight.w500 : FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: AppSpacing.sm),
                                  Text(
                                    _formatTime(item.createdAt),
                                    style: theme.textTheme.labelMedium,
                                  ),
                                ],
                              ),
                              subtitle: Padding(
                                padding: const EdgeInsets.only(top: AppSpacing.xs),
                                child: Text(
                                  item.body,
                                  style: theme.textTheme.bodySmall,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              trailing: item.read
                                  ? null
                                  : Container(
                                      width: AppSpacing.sm,
                                      height: AppSpacing.sm,
                                      decoration: BoxDecoration(
                                        color: theme.colorScheme.primary,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                            );
                          },
                        ),
                      ),
      ),
    );
  }
}
