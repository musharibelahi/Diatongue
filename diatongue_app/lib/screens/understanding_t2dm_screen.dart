import 'package:flutter/material.dart';

class UnderstandingT2DMScreen extends StatelessWidget {
  const UnderstandingT2DMScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF1F3F6),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF1F3F6),
        elevation: 0,
        centerTitle: true,
        title: const Text(
          "Understanding T2DM",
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
            _sectionCard(
              title: "What is Type 2 Diabetes?",
              content:
                  "Type 2 diabetes is a condition in which the body does not use insulin properly. As a result, blood sugar levels can rise over time.",
              icon: Icons.menu_book_outlined,
            ),
            const SizedBox(height: 12),
            _sectionCard(
              title: "What happens in the body?",
              content:
                  "Normally, insulin helps sugar move from the blood into the body’s cells. In Type 2 diabetes, the body becomes resistant to insulin or does not make enough of it.",
              icon: Icons.favorite_border,
            ),
            const SizedBox(height: 12),
            _sectionCard(
              title: "Common symptoms",
              bulletPoints: const [
                "Feeling very thirsty",
                "Frequent urination",
                "Feeling tired",
                "Blurred vision",
                "Slow wound healing",
                "Unexplained weight changes",
              ],
              icon: Icons.warning_amber_rounded,
            ),
            const SizedBox(height: 12),
            _sectionCard(
              title: "Risk factors",
              bulletPoints: const [
                "Family history of diabetes",
                "Unhealthy diet",
                "Low physical activity",
                "Being overweight",
                "High blood pressure",
                "Poor sleep and stress",
              ],
              icon: Icons.analytics_outlined,
            ),
            const SizedBox(height: 12),
            _sectionCard(
              title: "Daily care tips",
              bulletPoints: const [
                "Eat balanced meals",
                "Reduce sugary drinks and junk food",
                "Stay physically active",
                "Drink enough water",
                "Monitor your health regularly",
                "Follow doctor’s advice if diagnosed",
              ],
              icon: Icons.health_and_safety_outlined,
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
                "Note: This app is for awareness and screening support only. It does not replace professional medical advice or diagnosis.",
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

  Widget _sectionCard({
    required String title,
    String? content,
    List<String>? bulletPoints,
    required IconData icon,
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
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
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (content != null)
            Text(
              content,
              style: const TextStyle(
                fontSize: 14,
                height: 1.5,
                color: Colors.black87,
              ),
            ),
          if (bulletPoints != null)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: bulletPoints
                  .map(
                    (point) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            "• ",
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Expanded(
                            child: Text(
                              point,
                              style: const TextStyle(
                                fontSize: 14,
                                height: 1.4,
                                color: Colors.black87,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                  .toList(),
            ),
        ],
      ),
    );
  }
}