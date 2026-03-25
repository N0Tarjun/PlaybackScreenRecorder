import 'package:flutter/material.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart';

class OverlayWidget extends StatelessWidget {
  const OverlayWidget({super.key});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      elevation: 0,
      child: GestureDetector(
        onTap: () async {
          // Send message to main isolate to trigger native saveClip
          await FlutterOverlayWindow.shareData("SAVE_CLIP");
        },
        child: Container(
          decoration: BoxDecoration(
            color: Colors.redAccent.withOpacity(0.8),
            shape: BoxShape.circle,
            boxShadow: const [
              BoxShadow(
                color: Colors.black45,
                blurRadius: 4,
                spreadRadius: 1,
              ),
            ],
          ),
          child: const Center(
            child: Icon(
              Icons.save_alt,
              color: Colors.white,
              size: 30,
            ),
          ),
        ),
      ),
    );
  }
}
