import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../theme/app_theme.dart';
import '../../../widgets/skeleton_list.dart';
import 'data/message_data_source.dart';
import 'models/message_view_data.dart';
import 'system_notifications_page.dart';
import 'conversation_page.dart';
import 'widgets/message_center_visuals.dart';
import 'widgets/message_session_tile.dart';
import '../assistant/enterprise_ai_launcher.dart';
import '../assistant/enterprise_ai_page.dart';
import '../assistant/enterprise_ai_data_source.dart';
import '../conference/interview_modes.dart';

// 保留旧聊天页导入入口，运行时仅使用真实接口。
export 'conversation_page.dart' show ChatPage;

class MessageCenterPage extends StatefulWidget {
  const MessageCenterPage({
    super.key,
    this.source = const MessageDataSource(),
    this.assistantSource,
  });
  final MessageDataSource source;
  final EnterpriseAiDataSource? assistantSource;
  @override
  State<MessageCenterPage> createState() => MessageCenterPageState();
}

class MessageCenterPageState extends State<MessageCenterPage>
    with WidgetsBindingObserver {
  // 消息列表滚动控制器，用于 Tab 重新选中时回到顶部
  final ScrollController _scrollController = ScrollController();
  // 回到顶部请求标志（列表加载骨架时 controller 无 client，需延迟执行）
  bool _scrollTopRequested = false;
  List<MessageSession> _sessions = [];
  NotificationSlice? _notifications;
  bool _loading = true, _action = false;
  int _request = 0;
  bool _assistantOpen = false;
  Timer? _refreshTimer;
  String? _sessionsError, _notificationsError;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    _startPolling();
  }

  void _startPolling() {
    _refreshTimer?.cancel();
    _refreshTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (ModalRoute.of(context)?.isCurrent == true) _load(silent: true);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _startPolling();
      _load();
    } else {
      _refreshTimer?.cancel();
    }
  }

  Future<void> _load({bool silent = false}) async {
    if (_action) return;
    final request = ++_request;
    if (!silent) setState(() => _loading = true);
    await Future.wait([
      () async {
        try {
          final rows = await widget.source.loadSessions();
          if (mounted && request == _request) {
            setState(() {
              _sessions = rows;
              _sessionsError = null;
            });
          }
        } catch (error) {
          if (mounted && request == _request) {
            setState(() => _sessionsError = messageError(error));
          }
        }
      }(),
      () async {
        try {
          final rows = await widget.source.loadNotifications();
          if (mounted && request == _request) {
            setState(() {
              _notifications = rows;
              _notificationsError = null;
            });
          }
        } catch (error) {
          if (mounted && request == _request) {
            setState(() => _notificationsError = messageError(error));
          }
        }
      }(),
    ]);
    if (mounted && request == _request) setState(() => _loading = false);
  }

  Future<void> _readAll() async {
    if (_action ||
        _loading ||
        _sessionsError != null ||
        _notificationsError != null) {
      return;
    }
    setState(() => _action = true);
    String? failure;
    try {
      await widget.source.readAllSessions();
      await widget.source.readAllNotifications();
    } catch (error) {
      failure = messageError(error);
    }
    if (!mounted) return;
    setState(() => _action = false);
    await _load();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          duration: const Duration(milliseconds: 1500),
          content: Text(failure ?? '消息已全部标为已读'),
        ),
      );
    }
  }

  Future<void> _openSession(MessageSession item) async {
    if (_action) return;
    setState(() => _action = true);
    try {
      await Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => ChatPage(session: item.raw, source: widget.source),
        ),
      );
    } finally {
      if (mounted) setState(() => _action = false);
    }
    if (mounted) await _load();
  }

  Future<void> _openSystem() async {
    if (_action) return;
    setState(() => _action = true);
    try {
      await Navigator.of(context, rootNavigator: true).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => SystemNotificationsPage(source: widget.source),
        ),
      );
    } finally {
      if (mounted) setState(() => _action = false);
    }
    if (mounted) await _load();
  }

  Future<void> _openAssistant() async {
    if (_assistantOpen) return;
    _assistantOpen = true;
    try {
      await Navigator.of(context, rootNavigator: true).push<void>(
        MaterialPageRoute(
          builder: (_) => EnterpriseAiPage(
            source:
                widget.assistantSource ??
                EnterpriseAiDataSource(client: widget.source.client),
          ),
        ),
      );
    } finally {
      _assistantOpen = false;
    }
  }

  int get _unread =>
      _sessions.fold(0, (sum, item) => sum + item.unread) +
      (_notifications?.unreadCount ?? 0);
  @override
  void dispose() {
    _scrollController.dispose();
    _refreshTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// 由 Shell 在消息 Tab 被选中时调用：滚动到消息列表顶部。
  Future<void> scrollToTop() async {
    _scrollTopRequested = true;
    _applyScrollTop();
  }

  /// 实际执行回顶；若列表尚未挂载（加载骨架），下一帧继续尝试。
  void _applyScrollTop() {
    if (!_scrollTopRequested) return;
    if (!_scrollController.hasClients) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _applyScrollTop());
      return;
    }
    _scrollTopRequested = false;
    if (_scrollController.offset <= 0) return;
    _scrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      statusBarBrightness: Brightness.light,
    ),
    child: Scaffold(
      backgroundColor: AppColors.messagesBackground,
      body: MessageCenterBackdrop(
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              MessageCenterHeader(
                onReadAll:
                    _action ||
                        _loading ||
                        _unread == 0 ||
                        _sessionsError != null ||
                        _notificationsError != null
                    ? null
                    : _readAll,
              ),
              Expanded(
                child: EnterpriseAiLauncher(
                  onPressed: _openAssistant,
                  child: _list(),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  Widget _list() {
    if (_loading) return const SkeletonList(rows: 5);
    final notifications = _notifications;
    final latest = notifications?.items.firstOrNull;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 104),
        children: [
          if (_sessionsError != null || _notificationsError != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        _sessionsError != null
                            ? '会话加载失败：$_sessionsError'
                            : '系统通知加载失败：$_notificationsError',
                        style: const TextStyle(
                          color: AppColors.error,
                          fontSize: 13,
                        ),
                      ),
                      TextButton(onPressed: _load, child: const Text('重试加载消息')),
                    ],
                  ),
                ),
              ),
            ),
          Container(
            key: const ValueKey('messages-conversation-card'),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: AppColors.homeBlueDeep.withValues(alpha: .045),
                  blurRadius: 24,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Material(
              color: AppColors.canvas.withValues(alpha: .94),
              borderRadius: BorderRadius.circular(20),
              clipBehavior: Clip.antiAlias,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Column(
                  children: [
                    MessageSessionTile(
                      key: const Key('messages-system'),
                      name: '系统消息',
                      preview: _notificationsError != null
                          ? '通知暂时无法读取，点击重试'
                          : latest == null
                          ? '面试提醒、投递动态、报告通知'
                          : latest.title,
                      time: latest?.time,
                      unread: notifications?.unreadCount ?? 0,
                      system: true,
                      onTap: _action ? null : _openSystem,
                    ),
                    for (final item in _sessions) ...[
                      const Divider(
                        height: 1,
                        indent: 76,
                        endIndent: 14,
                        color: AppColors.messagesDivider,
                      ),
                      MessageSessionTile(
                        key: ValueKey('message-session-${item.id}'),
                        name: item.name,
                        preview: cleanInterviewTitle(item.preview),
                        time: item.time,
                        unread: item.unread,
                        avatar: widget.source.avatarUrl(item.avatar),
                        onTap: _action ? null : () => _openSession(item),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          if (_sessions.isEmpty && _sessionsError == null)
            const MessageCenterEmpty(),
        ],
      ),
    );
  }
}
