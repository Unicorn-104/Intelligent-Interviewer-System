import 'dart:async';

import 'package:flutter/material.dart';

import '../notification/widgets/message_avatar.dart';
import '../conference/conference_room_engine.dart';
import '../../../theme/app_theme.dart';
import 'call_page.dart';
import 'data/call_data_source.dart';

/// 全应用顶部来电横幅：轮询被叫通话，接听后进入独立通话页。
///
/// 通话忙线由后端统一判定，本组件只负责展示与接听/拒绝。
class IncomingCallHost extends StatefulWidget {
  const IncomingCallHost({
    super.key,
    required this.child,
    this.source = const CallDataSource(),
    this.pollInterval = const Duration(seconds: 2),
    this.engineFactory,
  });

  final Widget child;
  final CallDataSource source;
  final Duration pollInterval;
  final ConferenceRoomEngine Function()? engineFactory;

  @override
  State<IncomingCallHost> createState() => _IncomingCallHostState();
}

class _IncomingCallHostState extends State<IncomingCallHost> {
  Timer? _timer;
  CallInfo? _incoming;
  bool _busy = false;
  bool _polling = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(widget.pollInterval, (_) => _poll());
    WidgetsBinding.instance.addPostFrameCallback((_) => _poll());
  }

  Future<void> _poll() async {
    if (!mounted || _busy || _polling) return;
    _polling = true;
    try {
      final call = await widget.source.incoming();
      if (!mounted) return;
      if (call?.callId != _incoming?.callId) {
        setState(() => _incoming = call);
      }
    } catch (_) {
      // 未登录、网络抖动时静默；下一次轮询继续。
    } finally {
      _polling = false;
    }
  }

  Future<void> _accept() async {
    final call = _incoming;
    if (call == null || _busy) return;
    setState(() => _busy = true);
    try {
      final accepted = await widget.source.accept(call.callId);
      if (!mounted) return;
      setState(() => _incoming = null);
      if (accepted.active) {
        await Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(
            builder: (_) => CallPage(
              call: accepted,
              outgoing: false,
              source: widget.source,
              engineFactory: widget.engineFactory,
            ),
          ),
        );
      } else {
        _showMessage(
          accepted.message?.isNotEmpty == true
              ? accepted.message!
              : accepted.statusText,
        );
      }
    } catch (error) {
      if (mounted) _showMessage('接听失败：$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reject() async {
    final call = _incoming;
    if (call == null || _busy) return;
    setState(() => _busy = true);
    try {
      await widget.source.reject(call.callId);
      if (mounted) setState(() => _incoming = null);
    } catch (error) {
      if (mounted) _showMessage('拒绝失败：$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final call = _incoming;
    return Stack(
      children: [
        widget.child,
        if (call != null)
          Positioned(
            top: MediaQuery.of(context).padding.top + 8,
            left: 12,
            right: 12,
            child: _banner(call),
          ),
      ],
    );
  }

  Widget _banner(CallInfo call) {
    return Material(
      color: Colors.white,
      elevation: 14,
      shadowColor: Colors.black26,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.hairline),
        ),
        padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
        child: Row(
          children: [
            MessageAvatar(
              name: call.peerName,
              url: widget.source.avatarUrl(call.peerAvatar),
              size: 44,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    call.peerName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '邀请你${call.video ? '视频' : '语音'}通话',
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              key: const Key('incoming-call-reject'),
              onPressed: _busy ? null : _reject,
              tooltip: '拒绝',
              icon: const Icon(Icons.call_end_rounded, size: 23),
              color: Colors.white,
              style: IconButton.styleFrom(
                backgroundColor: const Color(0xffe05a5a),
                fixedSize: const Size(42, 42),
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              key: const Key('incoming-call-accept'),
              onPressed: _busy ? null : _accept,
              tooltip: '接听',
              icon: const Icon(Icons.call_rounded, size: 23),
              color: Colors.white,
              style: IconButton.styleFrom(
                backgroundColor: const Color(0xff24a866),
                fixedSize: const Size(42, 42),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
