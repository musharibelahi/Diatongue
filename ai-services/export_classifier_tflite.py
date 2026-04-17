import shutil
from pathlib import Path

import tensorflow as tf
from tensorflow import keras
from tensorflow.keras import layers


ROOT = Path(__file__).resolve().parents[1]

KERAS_MODEL_PATH = ROOT / "ai-services" / "model" / "diatongue_model.keras"
TFLITE_MODEL_PATH = ROOT / "ai-services" / "model" / "diatongue_model.tflite"
APP_TFLITE_PATH = ROOT / "diatongue_app" / "assets" / "models" / "DiaTongue_Model.tflite"


def main():
    print("=== Exporting clean classifier TFLite ===")
    print("Loading keras model from:", KERAS_MODEL_PATH)

    model = keras.models.load_model(KERAS_MODEL_PATH, compile=False)

    print("\n=== Loaded model layers ===")
    for i, layer in enumerate(model.layers):
        print(i, layer.name, layer.__class__.__name__)

    # Base model dhoondo
    base_model = None
    for layer in model.layers:
        if isinstance(layer, keras.Model) and "mobilenet" in layer.name.lower():
            base_model = layer
            break

    if base_model is None:
        raise ValueError("Could not find MobileNet base model inside saved classifier.")

    # Dense layers
    output_dense = None
    hidden_dense = None
    for layer in model.layers:
        if isinstance(layer, layers.Dense):
            if layer.name == "prob_non_diabetic":
                output_dense = layer
            else:
                hidden_dense = layer

    if hidden_dense is None:
        raise ValueError("Could not find hidden Dense layer.")
    if output_dense is None:
        raise ValueError("Could not find output Dense layer 'prob_non_diabetic'.")

    # Dropout layers
    dropout_layers = [layer for layer in model.layers if isinstance(layer, layers.Dropout)]
    dropout_layers = sorted(dropout_layers, key=lambda x: x.name)

    if len(dropout_layers) < 2:
        raise ValueError("Expected at least 2 Dropout layers in classifier model.")

    dropout1 = dropout_layers[0]
    dropout2 = dropout_layers[1]

    print("\nUsing layers:")
    print("Base model   :", base_model.name)
    print("Hidden dense :", hidden_dense.name)
    print("Output dense :", output_dense.name)
    print("Dropout 1    :", dropout1.name)
    print("Dropout 2    :", dropout2.name)

    # CLEAN inference-only model
    # augmentation layer intentionally hata di gayi hai
    inputs = keras.Input(shape=(224, 224, 3), name="image")
    x = layers.Rescaling(1.0 / 255.0, name="export_rescale_0_1")(inputs)
    x = base_model(x, training=False)
    x = dropout1(x, training=False)
    x = hidden_dense(x)
    x = dropout2(x, training=False)
    outputs = output_dense(x)

    inference_model = keras.Model(
        inputs,
        outputs,
        name="DiaTongueClassifierInference",
    )

    print("\n=== Inference model summary ===")
    inference_model.summary()

    print("\n=== Converting to TFLite ===")
    converter = tf.lite.TFLiteConverter.from_keras_model(inference_model)

    # Maximum compatibility
    # No optimization for now
    tflite_model = converter.convert()

    TFLITE_MODEL_PATH.write_bytes(tflite_model)
    print("Saved:", TFLITE_MODEL_PATH)

    print("\n=== Verifying TFLite model on desktop ===")
    interpreter = tf.lite.Interpreter(model_path=str(TFLITE_MODEL_PATH))
    interpreter.allocate_tensors()

    input_details = interpreter.get_input_details()
    output_details = interpreter.get_output_details()

    print("Input shape:", input_details[0]["shape"])
    print("Input dtype:", input_details[0]["dtype"])
    print("Output shape:", output_details[0]["shape"])
    print("Output dtype:", output_details[0]["dtype"])

    APP_TFLITE_PATH.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(TFLITE_MODEL_PATH, APP_TFLITE_PATH)
    print("Copied to app assets:", APP_TFLITE_PATH)

    print("\nClassifier TFLite export complete.")


if __name__ == "__main__":
    main()