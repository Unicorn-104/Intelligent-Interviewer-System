import 'dart:async';

import 'package:flutter/material.dart';

import '../config/app_config.dart';
import '../core/network/api_client.dart';
import '../core/network/api_exception.dart';
import '../features/auth/domain/auth_session.dart';
import '../features/ai/presentation/ai_chat_screen.dart';
import '../features/messages/data/message_api.dart';
import '../features/messages/domain/app_message.dart';
import '../features/messages/domain/interview_invitation.dart';
import '../theme/app_theme.dart';
import '../widgets/draggable_ai_assistant.dart';
import '../widgets/home_discovery.dart';
import '../widgets/inbox_header.dart';
import 'hr_chat_screen.dart';
import 'message_detail_screen.dart';

enum _InboxFilter { all, unread, company, interviews }

class MessagesScreen extends StatefulWidget {
  const MessagesScreen({
    super.key,
    required this.session,
    required this.onUnreadChanged,
    this.refreshVersion = 0,
    this.messageApi,
  });

  final AuthSession session;
  final ValueChanged<int> onUnreadChanged;
  final int refreshVersion;
  final MessageApi? messageApi;

  @override
  State<MessagesScreen> createState() => _MessagesScreenState();
}

class _MessagesScreenState extends State<MessagesScreen>
    with WidgetsBindingObserver {
  late final ApiClient _client;
  late final MessageApi _api;
  List<AppMessage>? _messages;
  String? _error;
  bool _openingAssistant = false;
  bool _markingAllRead = false;
  bool _loading = false, _openingMessage = false;
  int _mutationEpoch = 0;
  Timer? _refreshTimer;
  Map<String, int> _unreadCounts = {};
  bool _hasMore = false, _loadingMore = false;
  bool _loadedMore = false;
  final _searchController = TextEditingController();
  String _query = '';
  _InboxFilter _filter = _InboxFilter.all;

  @override
  void initState() {
    super.initState();
    _client = ApiClient();
    _api = widget.messageApi ?? MessageApi(_client);
    WidgetsBinding.instance.addObserver(this);
    _startPolling();
    _load();
  }

  void _startPolling() {
    _refreshTimer?.cancel();
    _refreshTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _load(silent: true),
    );
  }

  @override
  void didUpdateWidget(covariant MessagesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshVersion != widget.refreshVersion) _load();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _startPolling();
      _load(silent: true);
    } else {
      _refreshTimer?.cancel();
    }
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _searchController.dispose();
    _client.close();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (_loading || _loadingMore || _markingAllRead || _openingMessage) return;
    _loading = true;
    final epoch = _mutationEpoch;
    if (!silent) setState(() => _error = null);
    try {
      final page = await _api.fetchThreads(widget.session.token);
      if (!mounted || epoch != _mutationEpoch) {
        return;
      }
      setState(() {
        if (silent && _loadedMore && _messages != null) {
          final keys = page.items
              .map((item) => '${item.threadType}:${item.threadId}')
              .toSet();
          _messages = [
            ...page.items,
            ..._messages!.where(
              (item) => keys.add('${item.threadType}:${item.threadId}'),
            ),
          ];
        } else {
          _messages = page.items;
          _hasMore = page.hasMore;
          _loadedMore = false;
        }
        _unreadCounts = page.unreadCounts;
        _error = null;
      });
      _notifyUnread();
    } on ApiException catch (error) {
      if (mounted &&
          epoch == _mutationEpoch &&
          (!silent || _messages == null)) {
        setState(() => _error = error.message);
      }
    } finally {
      _loading = false;
    }
  }

  void _notifyUnread() {
    widget.onUnreadChanged(
      _unreadCounts.values.fold(0, (total, count) => total + count),
    );
  }

  Future<void> _loadMore() async {
    final messages = _messages;
    if (_loadingMore ||
        _loading ||
        _markingAllRead ||
        _openingMessage ||
        !_hasMore ||
        messages == null ||
        messages.isEmpty) {
      return;
    }
    setState(() => _loadingMore = true);
    try {
      final page = await _api.fetchThreads(
        widget.session.token,
        before: messages.last,
      );
      if (!mounted) return;
      final keys = messages
          .map((item) => '${item.threadType}:${item.threadId}')
          .toSet();
      setState(() {
        _messages = [
          ...messages,
          ...page.items.where(
            (item) => keys.add('${item.threadType}:${item.threadId}'),
          ),
        ];
        _hasMore = page.hasMore;
        _loadedMore = true;
        _unreadCounts = page.unreadCounts;
      });
      _notifyUnread();
    } on ApiException catch (error) {
      if (mounted) {
        _showSnackBar(error.message);
      }
    } finally {
      if (mounted) {
        setState(() => _loadingMore = false);
      }
    }
  }

  Future<void> _markAllRead() async {
    final messages = _messages;
    if (messages == null ||
        _loadingMore ||
        _markingAllRead ||
        _openingMessage) {
      return;
    }
    _mutationEpoch++;
    setState(() => _markingAllRead = true);
    try {
      await _api.markAllRead(widget.session.token);
      if (!mounted) return;
      final updated = messages
          .map((message) => message.copyWith(unreadCount: 0))
          .toList();
      setState(() => _messages = updated);
      final hadUnread = _unreadCounts.values.any((count) => count > 0);
      _unreadCounts = {for (final key in _unreadCounts.keys) key: 0};
      _notifyUnread();
      _showSnackBar(hadUnread ? '已将全部消息标记为已读' : '当前没有未读消息');
    } on ApiException catch (error) {
      if (mounted) _showSnackBar(error.message);
    } finally {
      if (mounted) setState(() => _markingAllRead = false);
    }
  }

  Future<void> _openMessage(AppMessage message) async {
    if (_openingMessage || _markingAllRead || _loadingMore) return;
    _openingMessage = true;
    _mutationEpoch++;
    try {
      await _openMessageDetails(message);
    } finally {
      _openingMessage = false;
      if (mounted) await _load();
    }
  }

  Future<void> _openMessageDetails(AppMessage message) async {
    if (message.category == AppMessageCategory.hr && message.unreadCount > 0) {
      try {
        await _api.markRead(widget.session.token, message);
        if (!mounted) return;
        final updated = _messages!
            .map(
              (item) =>
                  item.category == message.category &&
                      item.sourceId == message.sourceId
                  ? item.copyWith(unreadCount: 0)
                  : item,
            )
            .toList();
        setState(() => _messages = updated);
        _unreadCounts['HR'] = ((_unreadCounts['HR'] ?? 0) - message.unreadCount)
            .clamp(0, 1 << 30);
        _notifyUnread();
      } on ApiException catch (error) {
        if (mounted) _showSnackBar(error.message);
        return;
      }
    }
    if (!mounted) return;
    if (message.category == AppMessageCategory.hr) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) =>
              HrChatScreen(session: widget.session, conversation: message),
        ),
      );
      if (mounted) await _load();
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MessageDetailScreen(
          message: message,
          session: widget.session,
          messageApi: _api,
        ),
      ),
    );
    if (mounted) await _load();
  }

  void _showSnackBar(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  void _search(String value) => setState(() => _query = value.trim());

  void _clearSearch() {
    _searchController.clear();
    _search('');
  }

  List<AppMessage> _visibleMessages(List<AppMessage> messages) {
    final query = _query.toLowerCase();
    return messages
        .where((item) {
          if (_filter == _InboxFilter.unread && item.unreadCount <= 0) {
            return false;
          }
          if (_filter == _InboxFilter.company &&
              item.category != AppMessageCategory.company) {
            return false;
          }
          if (_filter == _InboxFilter.interviews && !_isInterview(item)) {
            return false;
          }
          return query.isEmpty ||
              '${item.title} ${_messagePreview(item)}'.toLowerCase().contains(
                query,
              );
        })
        .toList(growable: false);
  }

  Future<void> _openAssistant() async {
    if (_openingAssistant) return;
    _openingAssistant = true;
    try {
      await showModalBottomSheet<void>(
        context: context,
        useRootNavigator: true,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: Colors.transparent,
        barrierColor: AppColors.ink.withValues(alpha: 0.3),
        builder: (_) => FractionallySizedBox(
          heightFactor: 0.97,
          child: ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            child: AiChatScreen(
              session: widget.session,
              overlay: true,
              restoreLastConversation: true,
            ),
          ),
        ),
      );
    } finally {
      _openingAssistant = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: DraggableAiAssistant(
        onPressed: _openAssistant,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                AppColors.primarySoft.withValues(alpha: 0.55),
                AppColors.canvas,
                AppColors.background,
              ],
            ),
          ),
          child: Column(
            children: [
              const InboxHeader(),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
                child: Column(
                  children: [
                    _InboxSearch(
                      controller: _searchController,
                      onChanged: _search,
                      onSearch: () {
                        FocusScope.of(context).unfocus();
                        _search(_searchController.text);
                      },
                      onClear: _clearSearch,
                    ),
                    const SizedBox(height: 12),
                    Row(
                      key: const ValueKey('inbox-actions'),
                      children: [
                        Expanded(
                          child: SingleChildScrollView(
                            key: const ValueKey('inbox-filter-strip'),
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                for (final entry in const [
                                  (_InboxFilter.all, '全部'),
                                  (_InboxFilter.unread, '未读'),
                                  (_InboxFilter.company, '企业动态'),
                                  (_InboxFilter.interviews, '面试通知'),
                                ]) ...[
                                  if (entry.$1 != _InboxFilter.all)
                                    const SizedBox(width: 8),
                                  _InboxFilterPill(
                                    key: ValueKey(
                                      'inbox-filter-${entry.$1.name}',
                                    ),
                                    label: entry.$2,
                                    selected: _filter == entry.$1,
                                    onTap: () =>
                                        setState(() => _filter = entry.$1),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        TextButton.icon(
                          key: const ValueKey('inbox-mark-all-read'),
                          onPressed: _markingAllRead || _messages == null
                              ? null
                              : _markAllRead,
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.interactive,
                            textStyle: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 2),
                          ),
                          icon: _markingAllRead
                              ? const SizedBox.square(
                                  dimension: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 1.5,
                                  ),
                                )
                              : const Icon(Icons.done_all_rounded, size: 16),
                          label: const Text('全部已读'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Expanded(child: _buildMessageContent()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMessageContent() {
    if (_error != null) {
      return _MessageState(
        icon: Icons.wifi_off_rounded,
        title: '消息加载失败',
        message: _error!,
        action: '重新加载',
        onAction: _load,
      );
    }
    final messages = _messages;
    if (messages == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (messages.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            _MessageState(icon: Icons.chat_bubble_outline, title: '暂无消息'),
          ],
        ),
      );
    }
    final visible = _visibleMessages(messages);
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 104),
        children: [
          if (visible.isEmpty)
            _MessageState(
              icon: Icons.search_off_rounded,
              title: _query.isNotEmpty
                  ? '没有找到相关会话'
                  : switch (_filter) {
                      _InboxFilter.unread => '暂无未读信息',
                      _InboxFilter.company => '暂无企业动态',
                      _InboxFilter.interviews => '暂无面试通知',
                      _InboxFilter.all => '暂无消息',
                    },
            ),
          for (final message in visible)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _MessageRow(
                item: message,
                onTap: () => _openMessage(message),
              ),
            ),
          if (_hasMore)
            Padding(
              padding: const EdgeInsets.all(12),
              child: TextButton(
                onPressed: _loadingMore ? null : _loadMore,
                child: Text(_loadingMore ? '正在加载…' : '加载更多'),
              ),
            ),
        ],
      ),
    );
  }
}

class _InboxSearch extends StatelessWidget {
  const _InboxSearch({
    required this.controller,
    required this.onChanged,
    required this.onSearch,
    required this.onClear,
  });
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback onSearch;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    shape: const StadiumBorder(side: BorderSide(color: AppColors.interactive)),
    clipBehavior: Clip.antiAlias,
    child: SizedBox(
      height: 52,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
        child: Row(
          children: [
            const Icon(
              Icons.search_rounded,
              color: AppColors.bodySoft,
              size: 23,
            ),
            const SizedBox(width: 9),
            Expanded(
              child: TextField(
                controller: controller,
                onChanged: onChanged,
                onSubmitted: (_) => onSearch(),
                textInputAction: TextInputAction.search,
                style: const TextStyle(fontSize: 13, color: AppColors.body),
                decoration: const InputDecoration(
                  hintText: '搜索 HR、公司或最近消息',
                  hintStyle: TextStyle(fontSize: 12, color: AppColors.bodySoft),
                  filled: false,
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(vertical: 10),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                ),
              ),
            ),
            if (controller.text.isNotEmpty)
              IconButton(
                tooltip: '清空搜索',
                onPressed: onClear,
                constraints: const BoxConstraints.tightFor(
                  width: 36,
                  height: 44,
                ),
                padding: EdgeInsets.zero,
                icon: const Icon(Icons.close_rounded, size: 18),
              ),
            FilledButton(
              onPressed: onSearch,
              style: FilledButton.styleFrom(
                minimumSize: const Size(64, 44),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                shape: const StadiumBorder(),
                textStyle: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              child: const Text('搜索'),
            ),
          ],
        ),
      ),
    ),
  );
}

class _InboxFilterPill extends StatelessWidget {
  const _InboxFilterPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    button: true,
    child: Material(
      color: Colors.transparent,
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        splashFactory: NoSplash.splashFactory,
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Ink(
              decoration: ShapeDecoration(
                color: selected
                    ? AppColors.interactive
                    : Colors.white.withValues(alpha: 0.75),
                shape: const StadiumBorder(),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                child: Text(
                  label,
                  style: TextStyle(
                    color: selected ? Colors.white : AppColors.bodySoft,
                    fontSize: 12,
                    height: 1.2,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _MessageRow extends StatelessWidget {
  const _MessageRow({required this.item, required this.onTap});
  final AppMessage item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(HomeVisuals.radius),
      boxShadow: const [HomeVisuals.shadow],
    ),
    child: Material(
      color: AppColors.canvas,
      borderRadius: BorderRadius.circular(HomeVisuals.radius),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 90),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          child: Row(
            children: [
              SizedBox(
                width: 8,
                height: 8,
                child: item.unreadCount > 0
                    ? Tooltip(
                        message: '${item.unreadCount} 条未读信息',
                        child: Semantics(
                          label: '${item.unreadCount} 条未读信息',
                          child: const DecoratedBox(
                            decoration: BoxDecoration(
                              color: AppColors.interactive,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                      )
                    : null,
              ),
              const SizedBox(width: 8),
              _MessageAvatar(item: item),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: AppColors.ink,
                              fontSize: 15,
                              height: 1.3,
                              fontWeight: item.unreadCount > 0
                                  ? FontWeight.w700
                                  : FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _formatListTime(item.occurredAt),
                          maxLines: 1,
                          softWrap: false,
                          style: const TextStyle(
                            color: AppColors.muted,
                            fontSize: 11,
                            height: 1.3,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    _MessageTypeBadge(item: item),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            _messagePreview(item),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.bodySoft,
                              fontSize: 11.5,
                              height: 1.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _MessageTypeBadge extends StatelessWidget {
  const _MessageTypeBadge({required this.item});
  final AppMessage item;

  @override
  Widget build(BuildContext context) {
    final (label, icon, color) = _messageType(item);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.12)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 10,
              height: 1.2,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _MessageAvatar extends StatelessWidget {
  const _MessageAvatar({required this.item});
  final AppMessage item;

  @override
  Widget build(BuildContext context) {
    final color = _categoryColor(item.category);
    final fallback = Icon(_categoryIcon(item.category), color: color, size: 25);
    return Container(
      width: 46,
      height: 46,
      clipBehavior: Clip.antiAlias,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            color.withValues(alpha: 0.08),
            color.withValues(alpha: 0.19),
          ],
        ),
        borderRadius: BorderRadius.circular(14),
      ),
      child: item.avatarUrl == null
          ? fallback
          : Image.network(
              _resolveUrl(item.avatarUrl!),
              width: 46,
              height: 46,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => fallback,
            ),
    );
  }
}

class _MessageState extends StatelessWidget {
  const _MessageState({
    required this.icon,
    required this.title,
    this.message,
    this.action,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String? message;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 44, color: AppColors.muted),
            const SizedBox(height: 12),
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            if (message != null) ...[
              const SizedBox(height: 6),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            if (action != null) ...[
              const SizedBox(height: 10),
              TextButton(onPressed: onAction, child: Text(action!)),
            ],
          ],
        ),
      ),
    );
  }
}

Color _categoryColor(AppMessageCategory category) {
  return switch (category) {
    AppMessageCategory.hr => AppColors.interactive,
    AppMessageCategory.system => AppColors.purple,
    AppMessageCategory.company => AppColors.green,
  };
}

IconData _categoryIcon(AppMessageCategory category) {
  return switch (category) {
    AppMessageCategory.hr => Icons.person_outline,
    AppMessageCategory.system => Icons.notifications_none,
    AppMessageCategory.company => Icons.business_outlined,
  };
}

String _resolveUrl(String path) {
  if (path.startsWith('http://') || path.startsWith('https://')) return path;
  return '${AppConfig.apiBaseUrl}${path.startsWith('/') ? path : '/$path'}';
}

bool _isInterview(AppMessage item) =>
    item.threadType == 'INTERVIEW' ||
    InterviewInvitation.parse(item.content) != null;

(String, IconData, Color) _messageType(AppMessage item) {
  if (_isInterview(item)) {
    return ('面试通知', Icons.calendar_today_outlined, AppColors.interactive);
  }
  return switch (item.category) {
    AppMessageCategory.company => (
      '企业动态',
      Icons.business_outlined,
      AppColors.green,
    ),
    AppMessageCategory.hr => (
      'HR 沟通',
      Icons.chat_bubble_outline_rounded,
      AppColors.interactive,
    ),
    AppMessageCategory.system => (
      '系统通知',
      Icons.settings_outlined,
      AppColors.purple,
    ),
  };
}

String _messagePreview(AppMessage item) {
  final invitation = InterviewInvitation.parse(item.content);
  if (invitation != null) return '面试邀请 · ${invitation.title}';
  return [
    if (item.category != AppMessageCategory.hr && item.messageCount > 1)
      '共${item.messageCount}条',
    if (item.badge != null) item.badge!,
    item.content,
  ].join(' · ');
}

String _formatListTime(DateTime date) {
  if (date.millisecondsSinceEpoch == 0) return '';
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final messageDay = DateTime(date.year, date.month, date.day);
  final difference = today.difference(messageDay).inDays;
  final time =
      '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
  if (difference == 0) {
    return time;
  }
  if (difference == 1) return '昨天 $time';
  if (difference > 1 && difference < 7) {
    final weekday = const [
      '周一',
      '周二',
      '周三',
      '周四',
      '周五',
      '周六',
      '周日',
    ][date.weekday - 1];
    return '$weekday $time';
  }
  return '${date.month}月${date.day}日';
}
