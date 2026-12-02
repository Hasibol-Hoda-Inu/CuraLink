import 'dart:async';

import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:curalink/features/appointments/services/agora_rtc_service.dart';
import 'package:flutter/foundation.dart';

class VideoCallProvider extends ChangeNotifier {

  final AgoraRtcService _agoraRtcService = AgoraRtcService();

  bool _micMuted = false;
  bool _isUpdatingMic = false;

  bool _cameraEnabled = true;
  bool _isUpdatingCamera = false;

  bool get cameraEnabled => _cameraEnabled;
  bool _isSwitchingCamera = false;

  bool get micMuted => _micMuted;

  bool _isJoined = false;
  String? _warning;
  String? _error;

  int? _remoteUid;
  bool _remoteCameraOff = false;

  VideoViewController? _localController;

  Timer? _callTimer;
  Duration _elapsed = Duration.zero;

  bool _speakerEnabled = false;
  bool _isUpdatingSpeaker = false;

  bool get speakerEnabled => _speakerEnabled;
  bool get isJoined => _isJoined;
  String? get warning => _warning;
  String? get error => _error;

  int? get remoteUid => _remoteUid;
  bool get remoteCameraOff => _remoteCameraOff;

  VideoViewController? get localController => _localController;

  String get callDuration {
    final minutes = _elapsed.inMinutes.toString().padLeft(2, '0');
    final seconds = (_elapsed.inSeconds % 60).toString().padLeft(2, '0');

    return '$minutes:$seconds';
  }

  void onChannelJoined() {
    _isJoined = true;
    notifyListeners();
  }

  void onTokenExpiring() {
    _warning = 'Session token is expiring soon';
    notifyListeners();
  }

  void setError(String error) {
    _error = error;
    notifyListeners();
  }

  void setLocalController(VideoViewController controller) {
    _localController = controller;
    notifyListeners();
  }

  void onRemoteUserJoined(int uid) {
    _remoteUid = uid;
    _remoteCameraOff = false;

    _startCallTimer();
    notifyListeners();
  }

  void onRemoteUserOffline() {
    _remoteUid = null;
    _remoteCameraOff = false;

    stopCallTimer();
    _elapsed = Duration.zero;

    notifyListeners();
  }

  void onRemoteUserMuteVideo(int uid, bool muted) {
    if (_remoteUid != uid) return;

    _remoteCameraOff = muted;
    notifyListeners();
  }

  void _startCallTimer() {
    if (_callTimer != null) return;

    final startedAt = DateTime.now();

    _callTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      _elapsed = DateTime.now().difference(startedAt);
      notifyListeners();
    });
  }

  void stopCallTimer() {
    _callTimer?.cancel();
    _callTimer = null;
  }

  Future<void> releaseLocalController() async {
    final controller = _localController;
    _localController = null;

    notifyListeners();

    await controller?.dispose();
  }

  void resetConnectionState() {
    stopCallTimer();

    _isJoined = false;
    _warning = null;
    _error = null;
    _remoteUid = null;
    _remoteCameraOff = false;
    _micMuted = false;
    _cameraEnabled = true;
    _speakerEnabled = false;
    _elapsed = Duration.zero;

    notifyListeners();
  }

  Future<void> toggleMicrophone(RtcEngine? engine) async {
    if (engine == null || !_isJoined || _isUpdatingMic) return;

    _isUpdatingMic = true;

    try {
      final muted = !_micMuted;

      await _agoraRtcService.muteMicrophone(engine, muted);

      _micMuted = muted;
      notifyListeners();
    } catch (error) {
      debugPrint('Microphone error: $error');
    } finally {
      _isUpdatingMic = false;
    }
  }

  Future<void> toggleCamera(RtcEngine? engine) async {
    if (engine == null || !_isJoined || _isUpdatingCamera) return;

    _isUpdatingCamera = true;

    try {
      final enabled = !_cameraEnabled;

      await _agoraRtcService.enableCamera(engine, enabled);

      _cameraEnabled = enabled;
      notifyListeners();
    } catch (error) {
      debugPrint('Camera error: $error');
    } finally {
      _isUpdatingCamera = false;
    }
  }

  Future<void> switchCamera(RtcEngine? engine) async {
    if (engine == null ||
        !_isJoined ||
        !_cameraEnabled ||
        _isUpdatingCamera ||
        _isSwitchingCamera) {
      return;
    }

    _isSwitchingCamera = true;

    try {
      await _agoraRtcService.switchCamera(engine);
    } catch (error) {
      debugPrint('Camera switching error: $error');
    } finally {
      _isSwitchingCamera = false;
    }
  }

  Future<void> syncSpeakerState(RtcEngine engine) async {
    if (!_isJoined) return;

    try {
      _speakerEnabled =
      await _agoraRtcService.isSpeakerEnabled(engine);

      notifyListeners();
    } catch (error) {
      debugPrint('🔴 Speaker state error: $error');
    }
  }

  Future<void> toggleSpeaker(RtcEngine? engine) async {
    if (engine == null ||
        !_isJoined ||
        _isUpdatingSpeaker) {
      return;
    }

    _isUpdatingSpeaker = true;

    try {
      await _agoraRtcService.enableSpeaker(
        engine,
        !_speakerEnabled,
      );

      _speakerEnabled =
      await _agoraRtcService.isSpeakerEnabled(engine);

      notifyListeners();
    } catch (error) {
      debugPrint('🔴 Speaker error: $error');
    } finally {
      _isUpdatingSpeaker = false;
    }
  }

  @override
  void dispose() {
    stopCallTimer();
    super.dispose();
  }
}
