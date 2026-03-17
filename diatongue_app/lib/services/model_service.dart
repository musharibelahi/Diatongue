import 'package:tflite_flutter/tflite_flutter.dart';

late Interpreter interpreter;

Future<void> loadModel() async {
  interpreter = await Interpreter.fromAsset(
    'assets/models/DiaTongue_Model.tflite',
  );
}