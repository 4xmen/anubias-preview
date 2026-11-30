import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';

class FakeStatusBar extends StatelessWidget {
  final Color backgroundColor;
  final Color contentColor;
  final double height;

  const FakeStatusBar({
    super.key,
    this.backgroundColor = Colors.black,
    this.contentColor = Colors.white,
    this.height = 44, // Status Bar + Dynamic Island standard
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      width: double.infinity,
      color: backgroundColor,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: SafeArea(
        bottom: false,
        child: Row(
          children: [
            // iOS style clock
            Text(
              _getCurrentTime(),
              style: TextStyle(
                color: contentColor,
                fontSize: 15,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.3,
              ),
            ),

            const Spacer(),

            // right signal icons
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // anten icon
                Icon(CupertinoIcons.antenna_radiowaves_left_right,
                    size: 16, color: contentColor),
                const SizedBox(width: 6),

                // wifi
                Icon(CupertinoIcons.wifi, size: 16, color: contentColor),
                const SizedBox(width: 6),

                // battery
                _buildBatteryIcon(),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _getCurrentTime() {
    final now = DateTime.now();
    return '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
  }

  Widget _buildBatteryIcon() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '100',
          style: TextStyle(
            color: contentColor,
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(width: 3),
        // battery icon
        Icon(
          CupertinoIcons.battery_100,
          size: 22,
          color: contentColor,
        ),
      ],
    );
  }
}