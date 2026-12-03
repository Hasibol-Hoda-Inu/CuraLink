import 'dart:async';

import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:curalink/application/app_colors.dart';
import 'package:curalink/features/appointments/ui/providers/video_call_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

class VideoCallScreen extends StatefulWidget {
  const VideoCallScreen({super.key, this.doctorName});

  final String? doctorName;

  @override
  State<VideoCallScreen> createState() => _VideoCallScreenState();
}

class _VideoCallScreenState extends State<VideoCallScreen> {
  late final VideoCallProvider _videoCallProvider;
  final Object _callOwner = Object();
  bool get _isEnding => _videoCallProvider.isEnding;

  @override
  void initState() {
    super.initState();

    _videoCallProvider = context.read<VideoCallProvider>();

    unawaited(
      _videoCallProvider.startCall(_callOwner),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Selector<
        VideoCallProvider,
        ({String? error, bool isEnding})
    >(
      selector: (_, provider) => (
      error: provider.error,
      isEnding: provider.isEnding,
      ),
      builder: (context, state, child) {
        return _buildScreen(context, state.error);
      },
    );
  }

  Widget _buildScreen(BuildContext context, String? error) {
    if (error != null) {
      return Scaffold(
        appBar: AppBar(
          title: Text(
            'Video Consultation',
            style: TextStyle(fontSize: 16.sp, fontWeight: FontWeight.w700),
          ),
          centerTitle: true,
        ),
        body: Center(
          child: Padding(
            padding: EdgeInsets.all(24.w),
            child: Column(
              mainAxisSize: .min,
              spacing: 16.h,
              children: [
                Icon(Icons.error_outline, size: 48.sp, color: Colors.red),
                Text(error, textAlign: TextAlign.center),
                ElevatedButton(
                  onPressed: _endCall,
                  child: const Text('Go Back'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return Scaffold(
      backgroundColor: const Color(0xFF101827),
      body: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: Selector<
                VideoCallProvider,
                ({
                bool isJoined,
                int? remoteUid,
                bool remoteCameraOff,
                VideoViewController? controller,
                })
            >(
              selector: (_, provider) => (
              isJoined: provider.isJoined,
              remoteUid: provider.remoteUid,
              remoteCameraOff: provider.remoteCameraOff,
              controller: provider.remoteController,
              ),
              builder: (context, state, child) {
                if (state.controller != null &&
                    !state.remoteCameraOff) {
                  return AgoraVideoView(
                    controller: state.controller!,
                  );
                }

                return Center(
                  child: Column(
                    mainAxisSize: .min,
                    spacing: 12.h,
                    children: [
                      Icon(
                        Icons.person_outline,
                        color: Colors.white54,
                        size: 72.sp,
                      ),
                      Text(
                        !state.isJoined
                            ? 'Connecting...'
                            : state.remoteUid == null
                            ? 'Waiting for doctor to join'
                            : 'Doctor camera is off',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 14.sp,
                        ),
                      ),
                      if (!state.isJoined)
                        const CircularProgressIndicator(),
                    ],
                  ),
                );
              },
            ),
          ),
          SafeArea(
            child: Padding(
              padding: EdgeInsets.all(20.w),
              child: Column(
                mainAxisSize: .min,
                spacing: 4.h,
                children: [
                  Text(
                    widget.doctorName ?? "",
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18.sp,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Selector<
                      VideoCallProvider,
                      ({bool isJoined, int? remoteUid, String duration})
                  >(
                    selector: (_, provider) => (
                    isJoined: provider.isJoined,
                    remoteUid: provider.remoteUid,
                    duration: provider.callDuration,
                    ),
                    builder: (context, state, child) {
                      return Text(
                        state.remoteUid != null
                            ? state.duration
                            : state.isJoined
                            ? 'Waiting for participant'
                            : 'Connecting',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 12.sp,
                        ),
                      );
                    },
                  ),
                  Selector<VideoCallProvider, String?>(
                    selector: (_, provider) => provider.warning,
                    builder: (context, warning, child) {
                      if (warning == null) {
                        return const SizedBox.shrink();
                      }
                      return Text(
                        warning,
                        style: TextStyle(
                          color: Colors.orangeAccent,
                          fontSize: 11.sp,
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            top: 120.h,
            right: 16.w,
            child: Container(
              width: 110.w,
              height: 150.h,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: const Color(0xFF283448),
                borderRadius: BorderRadius.circular(12.r),
                border: Border.all(color: Colors.white24),
              ),
              child:
              Selector<
                  VideoCallProvider,
                  ({VideoViewController? controller, bool cameraEnabled})
              >(
                selector: (_, provider) => (
                controller: provider.localController,
                cameraEnabled: provider.cameraEnabled,
                ),
                builder: (context, state, child) {
                  return state.controller != null && state.cameraEnabled
                      ? AgoraVideoView(controller: state.controller!)
                      : const Center(
                    child: Icon(
                      Icons.videocam_off_outlined,
                      color: Colors.white,
                      size: 32,
                    ),
                  );
                },
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: _buildBottomControls(),
          ),
        ],
      ),
    );
  }

  SafeArea _buildBottomControls() {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.all(20.w),
        child: Wrap(
          alignment: WrapAlignment.center,
          spacing: 18.w,
          runSpacing: 14.h,
          children: [
            Selector<VideoCallProvider, bool>(
              selector: (_, provider) => provider.micMuted,
              builder: (context, micMuted, child) {
                return _callControl(
                  icon: micMuted ? Icons.mic_off : Icons.mic,
                  label: 'Microphone',
                  active: micMuted,
                  onPressed: () {
                    _videoCallProvider.toggleMicrophone;
                  },
                );
              },
            ),
            Selector<VideoCallProvider, bool>(
              selector: (_, provider) => provider.cameraEnabled,
              builder: (context, cameraEnabled, child) {
                return _callControl(
                  icon: cameraEnabled ? Icons.videocam : Icons.videocam_off,
                  label: 'Camera',
                  active: !cameraEnabled,
                  onPressed: () {
                    _videoCallProvider.toggleCamera;
                  },
                );
              },
            ),
            _callControl(
              icon: Icons.cameraswitch_outlined,
              label: 'Switch',
              onPressed: () {
                _videoCallProvider.switchCamera;
              },
            ),
            Selector<VideoCallProvider, bool>(
              selector: (_, provider) => provider.speakerEnabled,
              builder: (context, speakerEnabled, child) {
                return _callControl(
                  icon: speakerEnabled ? Icons.volume_up : Icons.hearing,
                  label: 'Speaker',
                  active: speakerEnabled,
                  onPressed: () {
                    _videoCallProvider.toggleSpeaker;
                  },
                );
              },
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 6.h,
              children: [
                IconButton.filled(
                  onPressed: _isEnding ? null : _endCall,
                  style: IconButton.styleFrom(
                    fixedSize: Size.square(50.w),
                    backgroundColor: Colors.red,
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.call_end),
                ),
                Text(
                  'End',
                  style: TextStyle(color: Colors.white, fontSize: 11.sp),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _callControl({required IconData icon, required String label, required VoidCallback onPressed, bool active = false}) {
    return Column(
      mainAxisSize: .min,
      spacing: 6.h,
      children: [
        IconButton.filledTonal(
          onPressed: _isEnding ? null : onPressed,
          style: IconButton.styleFrom(
            fixedSize: Size.square(50.w),
            backgroundColor: active
                ? AppColors.primaryColor
                : const Color(0xFF283448),
            foregroundColor: Colors.white,
          ),
          icon: Icon(icon, size: 22.sp),
        ),
        Text(
          label,
          style: TextStyle(color: Colors.white, fontSize: 11.sp),
        ),
      ],
    );
  }

  Future<void> _endCall() async {
    if (_isEnding) return;

    await _videoCallProvider.endCall(_callOwner);

    if (mounted) {
      context.pop();
    }
  }

  @override
  void dispose() {
    unawaited(
      _videoCallProvider.endCall(
        _callOwner,
        notifyImmediately: false,
      ),
    );

    super.dispose();
  }
}
