import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:tflite_flutter/tflite_flutter.dart';

Interpreter? detectorInterpreter;
Interpreter? classifierInterpreter;

Future<void>? _loadingFuture;

bool get modelsLoaded =>
    detectorInterpreter != null && classifierInterpreter != null;

// backward compatibility
Future<void> loadModels() async {
  await ensureModelsLoaded();
}

Future<void> ensureModelsLoaded() {
  _loadingFuture ??= _loadModelsInternal();
  return _loadingFuture!;
}

Future<void> _loadModelsInternal() async {
  try {
    if (modelsLoaded) return;

    detectorInterpreter = await _createInterpreterFromAsset(
      'assets/models/tongue_detector.tflite',
      modelName: 'Detector',
    );

    classifierInterpreter = await _createInterpreterFromAsset(
      'assets/models/DiaTongue_Model.tflite',
      modelName: 'Classifier',
    );

    debugPrint(
      'Detector input shape: ${detectorInterpreter!.getInputTensor(0).shape}',
    );
    debugPrint(
      'Detector output shape: ${detectorInterpreter!.getOutputTensor(0).shape}',
    );
    debugPrint(
      'Classifier input shape: ${classifierInterpreter!.getInputTensor(0).shape}',
    );
    debugPrint(
      'Classifier output shape: ${classifierInterpreter!.getOutputTensor(0).shape}',
    );
  } catch (e) {
    _loadingFuture = null; // retry allow karega
    rethrow;
  }
}

Future<Interpreter> _createInterpreterFromAsset(
  String assetPath, {
  required String modelName,
}) async {
  try {
    final ByteData data = await rootBundle.load(assetPath);
    final Uint8List bytes = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );

    debugPrint('$modelName asset loaded: $assetPath');
    debugPrint('$modelName bytes length: ${bytes.length}');

    if (bytes.isEmpty) {
      throw Exception('$modelName model file is empty.');
    }

    final options = InterpreterOptions()..threads = 4;

    final interpreter = Interpreter.fromBuffer(bytes, options: options);

    debugPrint('$modelName interpreter created successfully.');
    return interpreter;
  } catch (e) {
    throw Exception('$modelName model failed to load from $assetPath -> $e');
  }
}