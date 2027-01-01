import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

/// The MAX Orb: the same looping video the web chat shows in the welcome
/// screen and the top bar. Falls back to the MAX logo if video playback is
/// unavailable on the device.
class MaxOrb extends StatefulWidget {
  const MaxOrb({super.key, required this.size});

  final double size;

  @override
  State<MaxOrb> createState() => _MaxOrbState();
}

class _MaxOrbState extends State<MaxOrb> with WidgetsBindingObserver {
  VideoPlayerController? _controller;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _init();
  }

  Future<void> _init() async {
    try {
      final controller = VideoPlayerController.asset(
        'assets/max-orb.webm',
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
      );
      await controller.initialize();
      await controller.setLooping(true);
      await controller.setVolume(0);
      if (!mounted) {
        await controller.dispose();
        return;
      }
      _controller = controller;
      await controller.play();
      setState(() => _ready = true);
    } catch (_) {
      // Keep the static logo when the platform cannot decode the video.
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    if (state == AppLifecycleState.resumed) {
      controller.play();
    } else if (state == AppLifecycleState.paused) {
      controller.pause();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: ClipOval(
        child: _ready && controller != null
            ? FittedBox(
                fit: BoxFit.cover,
                child: SizedBox(
                  width: controller.value.size.width,
                  height: controller.value.size.height,
                  child: VideoPlayer(controller),
                ),
              )
            : Image.asset('assets/max-ai-icon.png', fit: BoxFit.cover),
      ),
    );
  }
}
