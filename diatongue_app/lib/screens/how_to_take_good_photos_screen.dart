import 'package:flutter/material.dart';

class HowToTakeGoodPhotosScreen extends StatelessWidget {
  const HowToTakeGoodPhotosScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF1F3F6),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF1F3F6),
        elevation: 0,
        centerTitle: true,
        title: const Text(
          "How to Take Good Photos",
          style: TextStyle(
            color: Colors.black,
            fontWeight: FontWeight.w700,
          ),
        ),
        iconTheme: const IconThemeData(color: Colors.black),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            _tipCard(
              icon: Icons.wb_sunny_outlined,
              title: "Use good lighting",
              content:
                  "Take the photo in bright and even lighting. Natural light works best. Avoid very dark or yellow lighting.",
            ),
            const SizedBox(height: 12),
            _tipCard(
              icon: Icons.center_focus_strong,
              title: "Keep the tongue centered",
              content:
                  "Make sure the tongue is clearly visible in the center of the frame so the scan can focus on the correct area.",
            ),
            const SizedBox(height: 12),
            _tipCard(
              icon: Icons.blur_on_outlined,
              title: "Avoid blurry images",
              content:
                  "Hold the camera steady while taking the picture. A blurred image may reduce the quality of the result.",
            ),
            const SizedBox(height: 12),
            _tipCard(
              icon: Icons.zoom_out_map,
              title: "Keep a proper distance",
              content:
                  "Do not keep the camera too close or too far. The tongue should be clear and fill a good portion of the image.",
            ),
            const SizedBox(height: 12),
            _tipCard(
              icon: Icons.crop_free,
              title: "Reduce extra background",
              content:
                  "Try to avoid too much face, beard, lips, or background in the image. Keep the main focus on the tongue.",
            ),
            const SizedBox(height: 12),
            _tipCard(
              icon: Icons.color_lens_outlined,
              title: "Keep natural colors",
              content:
                  "Avoid heavy filters or edited images. Use a normal photo so the tongue color appears as naturally as possible.",
            ),
            const SizedBox(height: 12),
            _tipCard(
              icon: Icons.no_photography_outlined,
              title: "Avoid shadows and obstruction",
              content:
                  "Do not let shadows cover the tongue. Make sure nothing is blocking the camera view.",
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFFEAF1FF),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: const Color(0xFF1E6BFF).withOpacity(0.12),
                ),
              ),
              child: const Text(
                "Tip: Better image quality can help improve the consistency of the scan result.",
                style: TextStyle(
                  fontSize: 14,
                  height: 1.4,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF1E3A5F),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tipCard({
    required IconData icon,
    required String title,
    required String content,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: const Color(0xFFEAF1FF),
            child: Icon(
              icon,
              color: const Color(0xFF1E6BFF),
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  content,
                  style: const TextStyle(
                    fontSize: 14,
                    height: 1.45,
                    color: Colors.black87,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}