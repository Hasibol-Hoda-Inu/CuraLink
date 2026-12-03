import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:curalink/application/agora_config.dart';
import 'package:permission_handler/permission_handler.dart';

class AgoraRtcService {
  Future<void> requestPermissions() async {
    final permissions = await [
      Permission.camera,
      Permission.microphone,
    ].request();

    if (permissions.values.any((status) => !status.isGranted)) {
      throw StateError('Camera and microphone permissions are required');
    }
  }

  Future<RtcEngine> initialize() async {
    final engine = createAgoraRtcEngine();

    try {
      await engine.initialize(
        const RtcEngineContext(
          appId: AgoraConfig.appId,
          channelProfile: ChannelProfileType.channelProfileCommunication,
        ),
      );

      return engine;
    } catch (_) {
      try {
        await engine.release();
      } catch (_) {
        // Preserve the original initialization error.
      }
      rethrow;
    }
  }

  Future<void> releaseEngine(RtcEngine engine) async {
    try {
      await engine.leaveChannel();
    } finally {
      await engine.release();
    }
  }

  Future<void> prepareVideo(RtcEngine engine, RtcEngineEventHandler eventHandler) async {
    engine.registerEventHandler(eventHandler);
    await engine.enableVideo();
    await engine.startPreview();
  }

  Future<void> joinChannel(RtcEngine engine) async {
    await engine.joinChannel(
      token: AgoraConfig.rtcToken,
      channelId: AgoraConfig.channelName,
      uid: AgoraConfig.rtcUid,
      options: const ChannelMediaOptions(
        channelProfile: ChannelProfileType.channelProfileCommunication,
        clientRoleType: ClientRoleType.clientRoleBroadcaster,
        publishCameraTrack: true,
        publishMicrophoneTrack: true,
        autoSubscribeVideo: true,
        autoSubscribeAudio: true,
      ),
    );
  }

  Future<void> muteMicrophone(RtcEngine engine, bool muted) async {
    await engine.muteLocalAudioStream(muted);
  }

  Future<void> enableCamera(
      RtcEngine engine,
      bool enabled,
      ) async {
    await engine.enableLocalVideo(enabled);
  }

  Future<void> switchCamera(RtcEngine engine) async {
    await engine.switchCamera();
  }

  Future<void> enableSpeaker(
      RtcEngine engine,
      bool enabled,
      ) async {
    await engine.setEnableSpeakerphone(enabled);
  }

  Future<bool> isSpeakerEnabled(RtcEngine engine) async {
    return await engine.isSpeakerphoneEnabled();
  }

  void unregisterEventHandler(
      RtcEngine engine,
      RtcEngineEventHandler eventHandler,
      ) {
    engine.unregisterEventHandler(eventHandler);
  }
}
