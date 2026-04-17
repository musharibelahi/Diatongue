import sys
import numpy as np
import tensorflow as tf
from tensorflow.keras.utils import load_img, img_to_array

MODEL_PATH = r"C:\Users\GNG\Desktop\Diatongue\ai-services\model\diatongue_model.tflite"

def load_and_resize(image_path, size=(224, 224)):
    img = load_img(image_path, target_size=size)
    arr = img_to_array(img)
    return arr

def dequantize_output(output_array, output_details):
    dtype = output_details['dtype']
    quant = output_details.get('quantization', (0.0, 0))
    scale, zero_point = quant

    if dtype in [np.uint8, np.int8] and scale not in [0, 0.0]:
        return (output_array.astype(np.float32) - zero_point) * scale

    return output_array.astype(np.float32)

def prepare_input(arr, mode, input_details):
    dtype = input_details['dtype']
    quant = input_details.get('quantization', (0.0, 0))
    scale, zero_point = quant

    if mode == "raw":
        x = arr.copy()
    elif mode == "0_1":
        x = arr / 255.0
    elif mode == "minus1_1":
        x = (arr / 127.5) - 1.0
    else:
        raise ValueError("Unknown mode")

    if dtype == np.float32:
        x = x.astype(np.float32)
    elif dtype in [np.uint8, np.int8]:
        if scale in [0, 0.0]:
            raise ValueError(f"Quantized model has invalid scale: {scale}")
        x = np.round(x / scale + zero_point)

        if dtype == np.uint8:
            x = np.clip(x, 0, 255).astype(np.uint8)
        else:
            x = np.clip(x, -128, 127).astype(np.int8)
    else:
        raise ValueError(f"Unsupported input dtype: {dtype}")

    return np.expand_dims(x, axis=0)

def run_once(interpreter, input_details, output_details, image_arr, mode):
    x = prepare_input(image_arr, mode, input_details)
    interpreter.set_tensor(input_details['index'], x)
    interpreter.invoke()
    out = interpreter.get_tensor(output_details['index'])
    out = dequantize_output(out, output_details)
    return out

def main():
    if len(sys.argv) < 2:
        print("Usage:")
        print(r'python ai-services\check_classifier.py "C:\path\to\image.jpg"')
        sys.exit(1)

    image_path = sys.argv[1]

    interpreter = tf.lite.Interpreter(model_path=MODEL_PATH)
    interpreter.allocate_tensors()

    input_details = interpreter.get_input_details()[0]
    output_details = interpreter.get_output_details()[0]

    print("\n=== MODEL INFO ===")
    print("Input shape:", input_details["shape"])
    print("Input dtype:", input_details["dtype"])
    print("Input quantization:", input_details.get("quantization"))
    print("Output shape:", output_details["shape"])
    print("Output dtype:", output_details["dtype"])
    print("Output quantization:", output_details.get("quantization"))

    image_arr = load_and_resize(image_path)

    print("\n=== TESTING PREPROCESS MODES ===")
    for mode in ["raw", "0_1", "minus1_1"]:
        try:
            out = run_once(interpreter, input_details, output_details, image_arr, mode)
            print(f"{mode}: output = {out}")
        except Exception as e:
            print(f"{mode}: ERROR -> {e}")

if __name__ == "__main__":
    main()