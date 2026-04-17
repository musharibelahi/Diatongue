import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image/image.dart' as img;
import '../services/model_service.dart';

class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  static const double detectorThreshold = 0.50;
  static const double classifierThreshold = 0.91;

  final ImagePicker picker = ImagePicker();

  File? _imageFile;
  bool _loading = false;
  bool _modelsReady = false;
  String? _modelError;

  String? _resultText;
  String? _errorText;
  double? _confidencePercent;

  double? _tongueProb;
  double? _classifierProb;

  bool get _isNoTongue => _resultText == "No Tongue Detected";
  bool get _isNonDiabetic => _resultText == "Non-Diabetic";

  @override
  void initState() {
    super.initState();
    _prepareModels();
  }

  Future<void> _prepareModels() async {
    try {
      await ensureModelsLoaded();
      if (!mounted) return;
      setState(() {
        _modelsReady = true;
        _modelError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _modelsReady = false;
        _modelError = "Model load error: $e";
      });
    }
  }

  Future<void> pickFromGallery() async {
    final XFile? picked = await picker.pickImage(source: ImageSource.gallery);
    if (picked == null) return;

    final file = File(picked.path);

    setState(() {
      _imageFile = file;
      _resultText = null;
      _errorText = null;
      _confidencePercent = null;
      _tongueProb = null;
      _classifierProb = null;
    });

    await _predict(file);
  }

  Future<void> pickFromCamera() async {
    final XFile? picked = await picker.pickImage(source: ImageSource.camera);
    if (picked == null) return;

    final file = File(picked.path);

    setState(() {
      _imageFile = file;
      _resultText = null;
      _errorText = null;
      _confidencePercent = null;
      _tongueProb = null;
      _classifierProb = null;
    });

    await _predict(file);
  }

  List<List<List<List<double>>>> _imageToInput(img.Image image) {
    const int w = 224;
    const int h = 224;

    final resized = img.copyResize(image, width: w, height: h);

    return [
      List.generate(h, (y) {
        return List.generate(w, (x) {
          final pixel = resized.getPixel(x, y);
          return [
            pixel.r.toDouble(),
            pixel.g.toDouble(),
            pixel.b.toDouble(),
          ];
        });
      }),
    ];
  }

  Future<void> _predict(File file) async {
    if (!_modelsReady) {
      await _prepareModels();
      if (!_modelsReady) return;
    }

    setState(() {
      _loading = true;
      _resultText = null;
      _errorText = null;
      _confidencePercent = null;
      _tongueProb = null;
      _classifierProb = null;
    });

    try {
      final bytes = await file.readAsBytes();
      final decoded = img.decodeImage(bytes);

      if (decoded == null) {
        setState(() {
          _loading = false;
          _errorText = "Could not read image.";
        });
        return;
      }

      final inputTensor = _imageToInput(decoded);

      // Stage 1: Tongue Detector
      final detectorOutput = List.generate(1, (_) => List.filled(1, 0.0));
      detectorInterpreter!.run(inputTensor, detectorOutput);

      final double tongueProb = (detectorOutput[0][0] as num).toDouble();

      if (tongueProb < detectorThreshold) {
        setState(() {
          _tongueProb = tongueProb;
          _classifierProb = null;
          _resultText = "No Tongue Detected";
          _confidencePercent = ((1.0 - tongueProb).clamp(0.0, 1.0)) * 100.0;
          _loading = false;
        });
        return;
      }

      // Stage 2: Diabetes Classifier
      final classifierOutput = List.generate(1, (_) => List.filled(1, 0.0));
      classifierInterpreter!.run(inputTensor, classifierOutput);

      final double p = (classifierOutput[0][0] as num).toDouble();

      final String label =
          p >= classifierThreshold ? "Non-Diabetic" : "Diabetic";

      final double conf = p >= classifierThreshold ? p : (1.0 - p);

      setState(() {
        _tongueProb = tongueProb;
        _classifierProb = p;
        _resultText = label;
        _confidencePercent = conf * 100.0;
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _loading = false;
        _errorText = "Error: $e";
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_errorText ?? "Prediction failed")),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final confValue = (_confidencePercent ?? 0.0) / 100.0;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFFF8F5FB),
        elevation: 0,
        centerTitle: true,
        title: const Text("New Scan"),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            Navigator.pop(context, true);
          },
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildInstructionCard(),
              const SizedBox(height: 14),

              if (!_modelsReady) ...[
                _buildModelLoadingCard(),
                const SizedBox(height: 14),
              ],

              if (_modelError != null) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFEFEF),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: const Color(0xFFD64545).withOpacity(0.2),
                    ),
                  ),
                  child: Text(
                    _modelError!,
                    style: const TextStyle(
                      color: Color(0xFFD64545),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
              ],

              _buildImageSection(),
              const SizedBox(height: 14),

              if (_loading) ...[
                const LinearProgressIndicator(),
                const SizedBox(height: 12),
              ],

              if (_resultText != null && _confidencePercent != null) ...[
                _buildResultCard(confValue),
                const SizedBox(height: 14),
              ],

              if (_errorText != null) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFEFEF),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: const Color(0xFFD64545).withOpacity(0.2),
                    ),
                  ),
                  child: Text(
                    _errorText!,
                    style: const TextStyle(
                      color: Color(0xFFD64545),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
              ],

              Row(
                children: [
                  Expanded(
                    child: _buildActionButton(
                      icon: Icons.photo_library_outlined,
                      label: "Gallery",
                      onTap: (_loading || !_modelsReady) ? null : pickFromGallery,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _buildActionButton(
                      icon: Icons.camera_alt_outlined,
                      label: "Camera",
                      onTap: (_loading || !_modelsReady) ? null : pickFromCamera,
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 16),
              _buildTipsCard(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInstructionCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, size: 20),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              "Capture or select a clear tongue image in good lighting. Try to keep the tongue centered and reduce extra background.",
              style: TextStyle(fontSize: 13.5, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildModelLoadingCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            "Preparing AI models...",
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          SizedBox(height: 10),
          LinearProgressIndicator(),
        ],
      ),
    );
  }

  Widget _buildImageSection() {
    return Container(
      width: double.infinity,
      height: 270,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFE6DFF2)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: _imageFile == null
          ? Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.add_photo_alternate_outlined,
                  size: 52,
                  color: Colors.grey,
                ),
                const SizedBox(height: 12),
                Text(
                  "Select a tongue image",
                  style: TextStyle(
                    fontSize: 15,
                    color: Colors.grey.shade700,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            )
          : ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: Image.file(
                _imageFile!,
                fit: BoxFit.cover,
                width: double.infinity,
                height: double.infinity,
              ),
            ),
    );
  }

  Widget _buildResultCard(double conf) {
    Color cardColor;
    Color accentColor;
    IconData icon;

    if (_isNoTongue) {
      cardColor = const Color(0xFFFFF4E8);
      accentColor = const Color(0xFFE38B1A);
      icon = Icons.info_outline;
    } else if (_isNonDiabetic) {
      cardColor = const Color(0xFFEAF8EE);
      accentColor = const Color(0xFF2E9E5B);
      icon = Icons.check_circle_outline;
    } else {
      cardColor = const Color(0xFFFFEFEF);
      accentColor = const Color(0xFFD64545);
      icon = Icons.warning_amber_rounded;
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: accentColor.withOpacity(0.18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 16,
                backgroundColor: accentColor.withOpacity(0.12),
                child: Icon(
                  icon,
                  color: accentColor,
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _resultText ?? "",
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: accentColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            "Confidence: ${(_confidencePercent ?? 0).toStringAsFixed(1)}%",
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(100),
            child: LinearProgressIndicator(
              value: conf,
              minHeight: 9,
              backgroundColor: Colors.white,
              valueColor: AlwaysStoppedAnimation<Color>(accentColor),
            ),
          ),
          const SizedBox(height: 10),
          if (_tongueProb != null)
            Text(
              "Tongue score: ${(_tongueProb! * 100).toStringAsFixed(1)}%",
              style: TextStyle(
                fontSize: 12.5,
                color: Colors.grey.shade700,
              ),
            ),
          if (_classifierProb != null)
            Text(
              "Classifier score (Non-Diabetic): ${(_classifierProb! * 100).toStringAsFixed(1)}%",
              style: TextStyle(
                fontSize: 12.5,
                color: Colors.grey.shade700,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildActionButton({
    required IconData icon,
    required String label,
    required VoidCallback? onTap,
  }) {
    return SizedBox(
      height: 52,
      child: ElevatedButton.icon(
        onPressed: onTap,
        icon: Icon(icon, size: 20),
        label: Text(
          label,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        style: ElevatedButton.styleFrom(
          elevation: 0,
          backgroundColor: Colors.white,
          foregroundColor: const Color(0xFF1E6BFF),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(28),
            side: const BorderSide(color: Color(0xFFD5E2FF)),
          ),
        ),
      ),
    );
  }

  Widget _buildTipsCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            "Tips for better results",
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          SizedBox(height: 8),
          Text("• Keep the tongue centered in the frame"),
          SizedBox(height: 4),
          Text("• Use clear lighting"),
          SizedBox(height: 4),
          Text("• Avoid too much face, beard, or background"),
          SizedBox(height: 4),
          Text("• Capture the tongue clearly and closely"),
        ],
      ),
    );
  }
}