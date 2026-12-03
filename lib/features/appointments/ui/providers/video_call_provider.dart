import 'dart:async';

import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:curalink/features/appointments/services/agora_rtc_service.dart';
import 'package:flutter/foundation.dart';
import 'package:curalink/application/agora_config.dart';

class VideoCallProvider extends ChangeNotifier {
  final AgoraRtcService _agoraRtcService = AgoraRtcService();

  bool _micMuted = false;
  bool _isUpdatingMic = false;

  RtcEngine? _engine;
  RtcEngine? get engine => _engine;

  Object? _callOwner;
  Future<void> _lifecycle = Future<void>.value();

  RtcEngineEventHandler? _eventHandler;

  VideoViewController? _remoteController;
  VideoViewController? get remoteController => _remoteController;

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

  bool _isEnding = false;
  bool get isEnding => _isEnding;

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

  Future<RtcEngine> initializeEngine() async {
    if (_engine != null) {
      throw StateError('RTC engine already exists');
    }

    _engine = await _agoraRtcService.initialize();

    return _engine!;
  }

  Future<void> prepareVideo() async {
    final engine = _engine;

    if (engine == null) {
      throw StateError('RTC engine is not initialized');
    }

    final owner = _callOwner;

    bool isActive() =>
        owner != null &&
        identical(_callOwner, owner) &&
        identical(_engine, engine) &&
        _eventHandler != null;

    _eventHandler = RtcEngineEventHandler(
      onJoinChannelSuccess: (connection, elapsed) {
        if (!isActive()) return;

        onChannelJoined();
        syncSpeakerState();

        debugPrint('✅ Joined Agora channel: ${connection.channelId}');
      },

      onUserJoined: (connection, uid, elapsed) {
        if (!isActive()) return;

        onRemoteUserJoined(uid, engine, connection);
      },

      onUserOffline: (connection, uid, reason) {
        if (!isActive()) return;

        onRemoteUserOffline(uid);
      },

      onUserMuteVideo: (connection, uid, muted) {
        if (!isActive()) return;

        onRemoteUserMuteVideo(uid, muted);
      },

      onTokenPrivilegeWillExpire: (connection, token) {
        if (!isActive()) return;

        onTokenExpiring();
      },

      onError: (error, message) {
        if (!isActive()) return;

        debugPrint('Agora RTC error: $error - $message');
      },
    );

    await _agoraRtcService.prepareVideo(engine, _eventHandler!);
  }

  void unregisterRtcEvents() {
    final engine = _engine;
    final eventHandler = _eventHandler;

    _eventHandler = null;

    if (engine == null || eventHandler == null) return;

    _agoraRtcService.unregisterEventHandler(engine, eventHandler);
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

  void onRemoteUserJoined(int uid, RtcEngine engine, RtcConnection connection) {
    if (_remoteUid == uid && _remoteController != null) return;

    _disposeRemoteController();

    _remoteController = VideoViewController.remote(
      rtcEngine: engine,
      canvas: VideoCanvas(uid: uid),
      connection: connection,
    );

    _remoteUid = uid;
    _remoteCameraOff = false;

    _startCallTimer();
    notifyListeners();
  }

  Future<void> _remoteDisposal = Future<void>.value();

  void _disposeRemoteController() {
    final controller = _remoteController;
    _remoteController = null;

    if (controller == null) return;

    _remoteDisposal = _remoteDisposal
        .then((_) => controller.dispose())
        .catchError((Object error) {
          debugPrint('Remote controller disposal error: $error');
        });
  }

  Future<void> releaseRemoteController() async {
    _disposeRemoteController();
    notifyListeners();
    await _remoteDisposal;
  }

  void onRemoteUserOffline(int uid) {
    if (_remoteUid != uid) return;

    _disposeRemoteController();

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

  Future<void> startCall(Object owner) {
    _callOwner = owner;
    _isJoined = false;
    _isEnding = false;

    return _lifecycle = _lifecycle.then((_) async {
      if (!identical(_callOwner, owner)) return;

      String rtcStep = 'resetConnectionState';

      try {
        if (_engine != null) {
          await _releaseResources();
        }

        if (!identical(_callOwner, owner)) return;

        resetConnectionState();

        rtcStep = 'requestPermissions';

        await _agoraRtcService.requestPermissions();

        if (!identical(_callOwner, owner)) return;

        if (AgoraConfig.rtcToken.isEmpty) {
          throw StateError('Agora RTC token is missing');
        }

        rtcStep = 'initialize';

        final engine = await initializeEngine();

        if (!identical(_callOwner, owner)) return;

        rtcStep = 'prepareVideo';

        await prepareVideo();

        if (!identical(_callOwner, owner)) return;

        setLocalController(
          VideoViewController(
            rtcEngine: engine,
            canvas: const VideoCanvas(uid: 0),
          ),
        );

        rtcStep = 'joinChannel';

        await _agoraRtcService.joinChannel(engine);
      } catch (error, stackTrace) {
        debugPrint('🔴 RTC FAILED AT: $rtcStep');
        debugPrint('🔴 RTC ERROR: $error');
        debugPrintStack(stackTrace: stackTrace);

        if (identical(_callOwner, owner)) {
          setError(error.toString());
        }
      }
    });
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

  Future<void> toggleMicrophone() => _enqueueRtcOperation(_toggleMicrophone);
  Future<void> toggleCamera() => _enqueueRtcOperation(_toggleCamera);
  Future<void> switchCamera() => _enqueueRtcOperation(_switchCamera);
  Future<void> toggleSpeaker() => _enqueueRtcOperation(_toggleSpeaker);
  Future<void> syncSpeakerState() => _enqueueRtcOperation(_syncSpeakerState);

  Future<void> _toggleMicrophone() async {
    final engine = _engine;
    if (engine == null || !_isJoined || _isUpdatingMic) return;

    _isUpdatingMic = true;

    try {
      final muted = !_micMuted;

      await _agoraRtcService.muteMicrophone(engine, muted);
      if (_isEnding || !_isJoined || !identical(_engine, engine)) {
        return;
      }

      _micMuted = muted;
      notifyListeners();
    } catch (error) {
      debugPrint('Microphone error: $error');
    } finally {
      _isUpdatingMic = false;
    }
  }

  Future<void> _toggleCamera() async {
    final engine = _engine;
    if (engine == null || !_isJoined || _isUpdatingCamera) return;

    _isUpdatingCamera = true;

    try {
      final enabled = !_cameraEnabled;

      await _agoraRtcService.enableCamera(engine, enabled);
      if (_isEnding || !_isJoined || !identical(_engine, engine)) {
        return;
      }

      _cameraEnabled = enabled;
      notifyListeners();
    } catch (error) {
      debugPrint('Camera error: $error');
    } finally {
      _isUpdatingCamera = false;
    }
  }

  Future<void> _switchCamera() async {
    final engine = _engine;
    if (engine == null || !_isJoined || !_cameraEnabled || _isUpdatingCamera || _isSwitchingCamera) {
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

  Future<void> _syncSpeakerState() async {
    final engine = _engine;
    if (engine == null || !_isJoined) return;

    try {
      final enabled = await _agoraRtcService.isSpeakerEnabled(engine);

      if (_isEnding || !_isJoined || !identical(_engine, engine)) {
        return;
      }
      _speakerEnabled = enabled;
      notifyListeners();
    } catch (error) {
      debugPrint('🔴 Speaker state error: $error');
    }
  }

  Future<void> _toggleSpeaker() async {
    final engine = _engine;

    if (engine == null || !_isJoined || _isEnding || _isUpdatingSpeaker) {
      return;
    }

    _isUpdatingSpeaker = true;

    try {
      await _agoraRtcService.enableSpeaker(engine, !_speakerEnabled);

      final enabled = await _agoraRtcService.isSpeakerEnabled(engine);

      if (_isEnding || !_isJoined || !identical(_engine, engine)) {
        return;
      }

      _speakerEnabled = enabled;
      notifyListeners();
    } catch (error) {
      debugPrint('🔴 Speaker error: $error');
    } finally {
      _isUpdatingSpeaker = false;
    }
  }

  Future<void> releaseEngine() async {
    final engine = _engine;

    if (engine == null) return;

    try {
      await _agoraRtcService.releaseEngine(engine);
    } finally {
      _engine = null;
    }
  }

  Future<void> _releaseResources() async {
    stopCallTimer();

    try {
      unregisterRtcEvents();
    } finally {
      try {
        await releaseRemoteController();
      } finally {
        try {
          await releaseLocalController();
        } finally {
          await releaseEngine();
        }
      }
    }
  }

  Future<void> _enqueueRtcOperation(Future<void> Function() operation) {
    final owner = _callOwner;
    final engine = _engine;

    if (owner == null || engine == null || !_isJoined || _isEnding) {
      return Future<void>.value();
    }

    return _lifecycle = _lifecycle.then((_) async {
      if (!identical(_callOwner, owner) ||
          !identical(_engine, engine) ||
          !_isJoined ||
          _isEnding) {
        return;
      }

      try {
        await operation();
      } catch (error) {
        debugPrint('RTC operation error: $error');
      }
    });
  }

  Future<void> endCall(Object owner, {bool notifyImmediately = true}) {
    if (!identical(_callOwner, owner)) {
      return Future<void>.value();
    }

    _callOwner = null;
    _isJoined = false;
    _isEnding = true;

    if (notifyImmediately) {
      notifyListeners();
    }

    return _lifecycle = _lifecycle.then((_) async {
      try {
        await _releaseResources();
      } catch (error) {
        debugPrint('Agora cleanup error: $error');
      } finally {
        if (_callOwner == null) {
          resetConnectionState();
        }
      }
    });
  }

  @override
  void dispose() {
    stopCallTimer();
    super.dispose();
  }
}
