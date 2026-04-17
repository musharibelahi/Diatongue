import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/api_service.dart';
import 'scan_screen.dart';
import 'scan_history_screen.dart';
import 'understanding_t2dm_screen.dart';
import 'how_to_take_good_photos_screen.dart';
import 'chat_screen.dart';

class HomeScreen extends StatefulWidget {
  final String userName;

  const HomeScreen({
    super.key,
    required this.userName,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Map<String, dynamic>? latestScan;
  bool isLatestScanLoading = true;
  String latestScanError = "";
  Timer? _greetingTimer;

  @override
  void initState() {
    super.initState();
    fetchLatestScan();
    _startGreetingTimer();
  }

  @override
  void dispose() {
    _greetingTimer?.cancel();
    super.dispose();
  }

  void _startGreetingTimer() {
    _greetingTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) {
        setState(() {});
      }
    });
  }

  String getGreeting() {
    final hour = DateTime.now().hour;

    if (hour < 12) {
      return "Good morning";
    } else if (hour < 17) {
      return "Good afternoon";
    } else {
      return "Good evening";
    }
  }

  Future<void> fetchLatestScan() async {
    try {
      setState(() {
        isLatestScanLoading = true;
        latestScanError = "";
      });

      final data = await ApiService.getLatestScan();

      if (!mounted) return;

      setState(() {
        latestScan = data;
        isLatestScanLoading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        latestScanError = e.toString();
        isLatestScanLoading = false;
      });
    }
  }

  Future<void> handleLogout() async {
    final shouldLogout = await showDialog<bool>(
          context: context,
          builder: (context) {
            return AlertDialog(
              title: const Text("Logout"),
              content: const Text("Are you sure you want to logout?"),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text("Cancel"),
                ),
                ElevatedButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text("Logout"),
                ),
              ],
            );
          },
        ) ??
        false;

    if (!shouldLogout) return;

    await ApiService.logout();

    if (!mounted) return;

    setState(() {
      latestScan = null;
      latestScanError = "";
      isLatestScanLoading = false;
    });

    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  String formatScanDate(String? date) {
    if (date == null || date.isEmpty) return "--";

    try {
      final parsedDate = DateTime.parse(date).toLocal();
      return DateFormat('MMMM d, y').format(parsedDate);
    } catch (e) {
      return "--";
    }
  }

  String formatConfidence(dynamic value) {
    if (value == null) return "--";

    final number = double.tryParse(value.toString());
    if (number == null) return "--";

    if (number % 1 == 0) {
      return number.toInt().toString();
    }

    return number.toStringAsFixed(2);
  }

  String getRiskLabel() {
    if (isLatestScanLoading) return "Loading...";
    if (latestScanError.isNotEmpty) return "Unable to load";
    if (latestScan == null) return "No Scan Yet";

    final result = (latestScan?["result"] ?? "").toString().toLowerCase();
    final confidence =
        double.tryParse(latestScan?["confidence"]?.toString() ?? "0") ?? 0;

    if (confidence < 65) {
      return "Medium Risk";
    }

    if (result == "diabetic") {
      return "High Risk";
    }

    return "Low Risk";
  }

  String getLatestConfidenceText() {
    if (isLatestScanLoading) return "Confidence: --";
    if (latestScan == null) return "Confidence: --";
    return "Confidence: ${formatConfidence(latestScan?["confidence"])}%";
  }

  String getLatestDateText() {
    if (isLatestScanLoading) return "Date: --";
    if (latestScan == null) return "Date: --";
    return "Date: ${formatScanDate(latestScan?["createdAt"]?.toString())}";
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF1F3F6),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: fetchLatestScan,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildTopHeader(),
                const SizedBox(height: 18),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: _buildLatestScanCard(context),
                ),
                const SizedBox(height: 18),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    "Health Overview",
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    children: [
                      _overviewCard(
                        icon: Icons.history,
                        title: "Scan History",
                        subtitle: "View all previous scans and results",
                        onTap: () async {
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const ScanHistoryScreen(),
                            ),
                          );

                          await fetchLatestScan();
                        },
                      ),
                      const SizedBox(height: 12),
                      _overviewCard(
                        icon: Icons.menu_book_outlined,
                        title: "Understanding T2DM",
                        subtitle: "Basic education and awareness content",
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  const UnderstandingT2DMScreen(),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 12),
                      _overviewCard(
                        icon: Icons.camera_alt_outlined,
                        title: "How to Take Good Photos",
                        subtitle: "Get better scan quality with useful tips",
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  const HowToTakeGoodPhotosScreen(),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 12),
                      _overviewCard(
                        icon: Icons.smart_toy_outlined,
                        title: "AI Chat Assistant",
                        subtitle:
                            "Ask questions about scans, T2DM, and photo guidance",
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => ChatScreen(
                                latestScan: latestScan,
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTopHeader() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 28),
      decoration: const BoxDecoration(
        color: Color(0xFF1E6BFF),
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(28),
          bottomRight: Radius.circular(28),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "${getGreeting()}, ${widget.userName}",
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  "How are you feeling today?",
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 16,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Row(
            children: [
              _headerActionButton(
                icon: Icons.refresh_rounded,
                onTap: fetchLatestScan,
              ),
              const SizedBox(width: 8),
              _headerActionButton(
                icon: Icons.logout_rounded,
                onTap: handleLogout,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _headerActionButton({
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.white.withOpacity(0.16),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: SizedBox(
          height: 42,
          width: 42,
          child: Icon(
            icon,
            color: Colors.white,
            size: 20,
          ),
        ),
      ),
    );
  }

  Widget _buildLatestScanCard(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFF1E6BFF),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.08),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            "Latest Scan Result",
            style: TextStyle(
              color: Colors.white70,
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            getRiskLabel(),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 26,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            getLatestConfidenceText(),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 15,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            getLatestDateText(),
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 13,
            ),
          ),
          if (latestScanError.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              latestScanError,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 12,
              ),
            ),
          ],
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton.icon(
              onPressed: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const ScanScreen()),
                );

                await fetchLatestScan();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: const Color(0xFF1E6BFF),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              icon: const Icon(Icons.add_a_photo_outlined),
              label: const Text(
                "New Scan",
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _overviewCard({
    required IconData icon,
    required String title,
    required String subtitle,
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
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
          children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: const Color(0xFFEAF1FF),
              child: Icon(
                icon,
                color: const Color(0xFF1E6BFF),
              ),
            ),
            const SizedBox(width: 14),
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
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 13.5,
                      color: Colors.grey.shade700,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.arrow_forward_ios_rounded, size: 16),
          ],
        ),
      ),
    );
  }
}