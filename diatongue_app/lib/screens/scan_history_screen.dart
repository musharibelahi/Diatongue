import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/api_service.dart';

class ScanHistoryScreen extends StatefulWidget {
  const ScanHistoryScreen({super.key});

  @override
  State<ScanHistoryScreen> createState() => _ScanHistoryScreenState();
}

class _ScanHistoryScreenState extends State<ScanHistoryScreen> {
  List<dynamic> scanHistory = [];
  bool isLoading = true;
  String errorText = "";

  @override
  void initState() {
    super.initState();
    fetchScanHistory();
  }

  Future<void> fetchScanHistory() async {
    try {
      setState(() {
        isLoading = true;
        errorText = "";
      });

      final data = await ApiService.getScanHistory();

      if (!mounted) return;

      setState(() {
        scanHistory = data;
        isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        errorText = e.toString();
        isLoading = false;
      });
    }
  }

  String formatDate(String? date) {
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

  String getRiskLabel(Map<String, dynamic> scan) {
    final result = (scan["result"] ?? "").toString().toLowerCase();
    final confidence =
        double.tryParse(scan["confidence"]?.toString() ?? "0") ?? 0;

    if (confidence < 65) {
      return "Medium Risk";
    }

    if (result == "diabetic") {
      return "High Risk";
    }

    return "Low Risk";
  }

  Color getRiskColor(Map<String, dynamic> scan) {
    final risk = getRiskLabel(scan);

    if (risk == "High Risk") {
      return const Color(0xFFD64545);
    }

    if (risk == "Medium Risk") {
      return const Color(0xFFE6A700);
    }

    return const Color(0xFF2E9E5B);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF1F3F6),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF1F3F6),
        elevation: 0,
        centerTitle: true,
        title: const Text(
          "Scan History",
          style: TextStyle(
            color: Colors.black,
            fontWeight: FontWeight.w700,
          ),
        ),
        iconTheme: const IconThemeData(color: Colors.black),
      ),
      body: RefreshIndicator(
        onRefresh: fetchScanHistory,
        child: Builder(
          builder: (context) {
            if (isLoading) {
              return const Center(
                child: CircularProgressIndicator(),
              );
            }

            if (errorText.isNotEmpty) {
              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Text(
                      errorText,
                      style: const TextStyle(
                        color: Color(0xFFD64545),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              );
            }

            if (scanHistory.isEmpty) {
              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Column(
                      children: [
                        Icon(
                          Icons.history,
                          size: 48,
                          color: Color(0xFF1E6BFF),
                        ),
                        SizedBox(height: 12),
                        Text(
                          "No scan history found",
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        SizedBox(height: 6),
                        Text(
                          "Your previous scan results will appear here.",
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14,
                            color: Colors.black54,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            }

            return ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: scanHistory.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final scan = scanHistory[index] as Map<String, dynamic>;
                final riskLabel = getRiskLabel(scan);
                final riskColor = getRiskColor(scan);

                return Container(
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
                            radius: 18,
                            backgroundColor: riskColor.withOpacity(0.12),
                            child: Icon(
                              riskLabel == "High Risk"
                                  ? Icons.warning_amber_rounded
                                  : Icons.check_circle_outline,
                              color: riskColor,
                              size: 18,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              riskLabel,
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                                color: riskColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        "Result: ${scan["result"] ?? "--"}",
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        "Confidence: ${formatConfidence(scan["confidence"])}%",
                        style: const TextStyle(fontSize: 14),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        "Date: ${formatDate(scan["createdAt"]?.toString())}",
                        style: const TextStyle(
                          fontSize: 13.5,
                          color: Colors.black54,
                        ),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}