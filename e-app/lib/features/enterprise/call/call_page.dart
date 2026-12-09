import 'dart:async';

import 'package:flutter/material.dart';
import 'package:livekit_client/livekit_client.dart' as lk;

import '../conference/conference_room_engine.dart';
import '../notification/widgets/message_avatar.dart';
import 'data/call_data_source.dart';

/// 聊天一对一语音/视频通话页，不复用面试场次、录制和招聘流程。
class CallPage extends StatefulWidget {
  const CallPage({
    super.key,
    required this.call,
    required this.outgoing,
    this.source = const CallDataSource(),
    this.engineFactory,
  });

  final CallInfo call;
  final bool outgoing;
  final CallDataSource source;
  final ConferenceRoomEngine Function()? engineFactory;

  @override
  State<CallPage> createState() => _CallPageState();
}

class _CallPageState extends State<CallPage> {
  late CallInfo _info;
  late ConferenceRoomEngine _engine;
  Timer? _pollTimer, _clockTimer;
  bool _connected = false, _connecting = false, _ending = false;
  bool _checking = false, _micOn = true, _cameraOn = true, _speakerOn = true;
  int _elapsed = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _info = widget.call;
    _cameraOn = widget.call.video;
    _elapsed = widget.call.duration;
    _engine = (widget.engineFactory ?? LiveKitConferenceEngine.new)();
    _engine.addListener(_onEngineChanged);
    _pollTimer = Timer.periodic(
      const Duration(milliseconds: 1500),
      (_) => _refresh(),
    );
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  Future<void> _refresh() async {
    if (_ending || _checking) return;
    _checking = true;
    try {
      final info = await widget.source.getCall(_info.callId);
      if (!mounted) return;
      final wasActive = _info.active;
      setState(() {
        _info = info;
        if (info.duration > _elapsed) _elapsed = info.duration;
      });
      // 主叫在等待接听时也提前入会，让本地摄像头预览可见；
      // 被叫仍只在通话 active 后连接。
      final previewWhileRinging = widget.outgoing && info.video && info.ringing;
      if ((info.active || previewWhileRinging) && (!wasActive || !_connected)) {
        await _connect();
      } else if (!info.active && wasActive) {
        _finish(info.statusText);
      } else if (!info.active && !info.ringing) {
        _finish(info.statusText);
      }
    } catch (_) {
      // 单次轮询失败不打断当前通话，下一轮继续。
    } finally {
      _checking = false;
    }
  }

  Future<void> _connect() async {
    if (_connecting || _connected || _ending) return;
    _connecting = true;
    try {
      final credentials = await widget.source.token(_info.callId);
      await _engine.connect(
        url: credentials['url']?.toString() ?? '',
        token: credentials['token']?.toString() ?? '',
        canPublish: true,
        video: _info.video,
      );
      if (!mounted) return;
      setState(() {
        _connected = true;
        _error = null;
      });
      if (_info.video) {
        await _engine.setCameraEnabled(_cameraOn);
      }
    } catch (error) {
      if (mounted) {
        setState(() => _error = '通话连接失败：$error');
      }
    } finally {
      _connecting = false;
    }
  }

  void _onEngineChanged() {
    if (!mounted) return;
    final state = _engine.state;
    if (state.stage == ConferenceRoomStage.connected && !_connected) {
      setState(() => _connected = true);
    }
    if (state.stage == ConferenceRoomStage.failed &&
        _connected &&
        _error == null) {
      setState(() => _error = state.error ?? '通话连接已断开');
    }
  }

  void _tick() {
    if (!mounted || _ending) return;
    if (_connected && _info.active) {
      setState(() => _elapsed++);
    }
  }

  Future<void> _toggleMic() async {
    final next = !_micOn;
    setState(() => _micOn = next);
    try {
      await _engine.setMicrophoneEnabled(next);
    } catch (_) {}
  }

  Future<void> _toggleCamera() async {
    final next = !_cameraOn;
    setState(() => _cameraOn = next);
    try {
      await _engine.setCameraEnabled(next);
    } catch (_) {}
  }

  Future<void> _toggleSpeaker() async {
    final next = !_speakerOn;
    setState(() => _speakerOn = next);
    try {
      await lk.AudioManager.instance.setSpeakerOutputPreferred(next);
    } catch (_) {}
  }

  Future<void> _flip() async {
    try {
      await _engine.flipCamera();
    } catch (_) {}
  }

  Future<void> _hangup() async {
    if (_ending) return;
    setState(() => _ending = true);
    _pollTimer?.cancel();
    _clockTimer?.cancel();
    try {
      if (_info.active) {
        await widget.source.end(_info.callId);
      } else if (widget.outgoing) {
        await widget.source.cancel(_info.callId);
      } else {
        await widget.source.reject(_info.callId);
      }
    } catch (_) {}
    await _engine.disconnect();
    _engine.dispose();
    if (mounted) Navigator.of(context).pop();
  }

  void _finish(String message) {
    if (_ending) return;
    setState(() {
      _ending = true;
      _error = message;
    });
    _pollTimer?.cancel();
    _clockTimer?.cancel();
    _engine.disconnect();
    _engine.dispose();
    Future<void>.delayed(const Duration(milliseconds: 1800), () {
      if (mounted) Navigator.of(context).pop();
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _clockTimer?.cancel();
    _engine.removeListener(_onEngineChanged);
    if (!_ending) {
      _engine.disconnect();
      _engine.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final video = _info.video;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _hangup();
      },
      child: Scaffold(
        backgroundColor: const Color(0xff151515),
        body: SafeArea(child: video ? _videoView() : _voiceView()),
      ),
    );
  }

  Widget _videoView() {
    return AnimatedBuilder(
      animation: _engine,
      builder: (context, _) {
        final remote = _remoteVideo();
        return Stack(
          fit: StackFit.expand,
          children: [
            if (remote != null)
              lk.VideoTrackRenderer(remote, fit: lk.VideoViewFit.cover)
            else
              _centerIdentity(),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0x88000000),
                    Color(0x00000000),
                    Color(0x99000000),
                  ],
                  stops: [0, .35, 1],
                ),
              ),
            ),
            Positioned(top: 12, left: 20, right: 20, child: _callHeader()),
            Positioned(right: 16, top: 76, child: _localPreview()),
            Positioned(
              left: 20,
              right: 20,
              bottom: 26,
              child: _controls(video: true),
            ),
          ],
        );
      },
    );
  }

  Widget _voiceView() {
    return Stack(
      fit: StackFit.expand,
      children: [
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xff20252c), Color(0xff111317)],
            ),
          ),
        ),
        Column(
          children: [
            const Spacer(flex: 2),
            _avatar(size: 112),
            const SizedBox(height: 22),
            Text(
              _info.peerName,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 24,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 10),
            _statusText(),
            const Spacer(flex: 3),
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 0, 28, 34),
              child: _controls(video: false),
            ),
          ],
        ),
      ],
    );
  }

  Widget _callHeader() {
    return Column(
      children: [
        Text(
          _info.peerName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.w600,
            shadows: [Shadow(color: Colors.black54, blurRadius: 8)],
          ),
        ),
        const SizedBox(height: 4),
        _statusText(),
      ],
    );
  }

  Widget _statusText() {
    return Text(
      _error ?? (_info.active ? durationLabel(_elapsed) : _info.statusText),
      textAlign: TextAlign.center,
      style: TextStyle(
        color: _error == null ? Colors.white70 : const Color(0xffffb4ab),
        fontSize: 13,
        shadows: const [Shadow(color: Colors.black54, blurRadius: 8)],
      ),
    );
  }

  Widget _centerIdentity() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _avatar(size: 104),
          const SizedBox(height: 18),
          Text(
            _info.peerName,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _avatar({required double size}) {
    return MessageAvatar(
      name: _info.peerName,
      url: widget.source.avatarUrl(_info.peerAvatar),
      size: size,
    );
  }

  lk.VideoTrack? _remoteVideo() {
    for (final participant in _engine.state.remotes) {
      if (participant.videoTrack != null) return participant.videoTrack;
    }
    return null;
  }

  Widget _localPreview() {
    final track = _engine.state.localVideoTrack;
    final Widget placeholder;
    if (_cameraOn && _connecting) {
      placeholder = const Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: Colors.white54,
          ),
        ),
      );
    } else {
      placeholder = Icon(
        Icons.videocam_off_outlined,
        color: Colors.white.withValues(alpha: .45),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Container(
        width: 100,
        height: 140,
        color: const Color(0xff2a2d32),
        child: track == null
            ? placeholder
            : lk.VideoTrackRenderer(
                track,
                fit: lk.VideoViewFit.cover,
                mirrorMode: lk.VideoViewMirrorMode.mirror,
              ),
      ),
    );
  }

  Widget _controls({required bool video}) {
    final items = <Widget>[
      _control(
        key: const Key('call-mic'),
        icon: _micOn ? Icons.mic_rounded : Icons.mic_off_rounded,
        label: _micOn ? '麦克风' : '已静音',
        onTap: _toggleMic,
      ),
      _control(
        key: const Key('call-speaker'),
        icon: _speakerOn ? Icons.volume_up_rounded : Icons.volume_off_rounded,
        label: '扬声器',
        onTap: _toggleSpeaker,
      ),
      if (video)
        _control(
          key: const Key('call-camera'),
          icon: _cameraOn ? Icons.videocam_rounded : Icons.videocam_off_rounded,
          label: '摄像头',
          onTap: _toggleCamera,
        ),
      if (video)
        _control(
          key: const Key('call-flip'),
          icon: Icons.cameraswitch_outlined,
          label: '翻转',
          onTap: _flip,
        ),
      _control(
        key: const Key('call-hangup'),
        icon: Icons.call_end_rounded,
        label: '挂断',
        background: const Color(0xffee4c4c),
        onTap: _hangup,
      ),
    ];
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: items,
    );
  }

  Widget _control({
    required Key key,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    Color background = const Color(0x33ffffff),
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          key: key,
          onPressed: _ending ? null : onTap,
          icon: Icon(icon, size: 26),
          color: Colors.white,
          style: IconButton.styleFrom(
            backgroundColor: background,
            fixedSize: const Size(54, 54),
            shape: const CircleBorder(),
          ),
        ),
        const SizedBox(height: 5),
        Text(
          label,
          style: const TextStyle(color: Colors.white70, fontSize: 10),
        ),
      ],
    );
  }
}
