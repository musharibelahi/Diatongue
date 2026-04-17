import json
import shutil
from pathlib import Path

import numpy as np
import tensorflow as tf
from tensorflow import keras
from tensorflow.keras import layers

# =========================
# CONFIG
# =========================
SEED = 42
IMG_SIZE = (224, 224)
BATCH_SIZE = 32

STAGE1_EPOCHS = 12
STAGE2_EPOCHS = 10

ROOT = Path(__file__).resolve().parents[1]
DATA_ROOT = ROOT / "dataset_split" / "classifier"
TRAIN_DIR = DATA_ROOT / "train"
VAL_DIR = DATA_ROOT / "val"
TEST_DIR = DATA_ROOT / "test"

MODEL_DIR = ROOT / "ai-services" / "model"
APP_MODEL_DIR = ROOT / "diatongue_app" / "assets" / "models"

BEST_MODEL_PATH = MODEL_DIR / "diatongue_model.keras"
H5_MODEL_PATH = MODEL_DIR / "diatongue_model.h5"
TFLITE_MODEL_PATH = MODEL_DIR / "diatongue_model.tflite"
APP_TFLITE_PATH = APP_MODEL_DIR / "DiaTongue_Model.tflite"
META_PATH = MODEL_DIR / "diatongue_classifier_meta.json"

AUTOTUNE = tf.data.AUTOTUNE

tf.random.set_seed(SEED)
np.random.seed(SEED)


# =========================
# HELPERS
# =========================
def check_directories():
    for path in [TRAIN_DIR, VAL_DIR, TEST_DIR]:
        if not path.exists():
            raise FileNotFoundError(f"Missing dataset folder: {path}")

    print("Datasets found:")
    print("Train:", TRAIN_DIR)
    print("Val  :", VAL_DIR)
    print("Test :", TEST_DIR)


def count_files(class_dir: Path):
    count = 0
    for ext in ["*.jpg", "*.jpeg", "*.png", "*.bmp", "*.webp"]:
        count += len(list(class_dir.glob(ext)))
    return count


def get_class_counts(split_dir: Path):
    diabetic_count = count_files(split_dir / "diabetic")
    non_diabetic_count = count_files(split_dir / "non_diabetic")
    return diabetic_count, non_diabetic_count


def make_datasets():
    train_ds = keras.utils.image_dataset_from_directory(
        TRAIN_DIR,
        labels="inferred",
        label_mode="binary",
        image_size=IMG_SIZE,
        batch_size=BATCH_SIZE,
        shuffle=True,
        seed=SEED,
    )

    val_ds = keras.utils.image_dataset_from_directory(
        VAL_DIR,
        labels="inferred",
        label_mode="binary",
        image_size=IMG_SIZE,
        batch_size=BATCH_SIZE,
        shuffle=False,
    )

    test_ds = keras.utils.image_dataset_from_directory(
        TEST_DIR,
        labels="inferred",
        label_mode="binary",
        image_size=IMG_SIZE,
        batch_size=BATCH_SIZE,
        shuffle=False,
    )

    class_names = train_ds.class_names
    print("\nClassifier class names:", class_names)
    print("IMPORTANT: expected order -> ['diabetic', 'non_diabetic']")

    if class_names != ["diabetic", "non_diabetic"]:
        raise ValueError(
            f"Unexpected class order: {class_names}. "
            f"Please ensure folders are exactly ['diabetic', 'non_diabetic']"
        )

    train_ds = train_ds.prefetch(AUTOTUNE)
    val_ds = val_ds.prefetch(AUTOTUNE)
    test_ds = test_ds.prefetch(AUTOTUNE)

    return train_ds, val_ds, test_ds, class_names


def build_model():
    data_augmentation = keras.Sequential(
        [
            layers.RandomFlip("horizontal"),
            layers.RandomRotation(0.05),
            layers.RandomZoom(0.10),
            layers.RandomContrast(0.10),
            layers.RandomTranslation(0.05, 0.05),
        ],
        name="augmentation",
    )

    # Raw pixels app se aayenge.
    # Rescaling model ke andar hi hai.
    base_model = keras.applications.MobileNetV2(
        input_shape=(IMG_SIZE[0], IMG_SIZE[1], 3),
        include_top=False,
        weights="imagenet",
        pooling="avg",
    )
    base_model.trainable = False

    inputs = keras.Input(shape=(IMG_SIZE[0], IMG_SIZE[1], 3), name="image")
    x = layers.Rescaling(1.0 / 255.0, name="rescale_0_1")(inputs)
    x = data_augmentation(x)
    x = base_model(x, training=False)
    x = layers.Dropout(0.35)(x)
    x = layers.Dense(
        128,
        activation="relu",
        kernel_regularizer=keras.regularizers.l2(1e-4),
    )(x)
    x = layers.Dropout(0.25)(x)
    outputs = layers.Dense(1, activation="sigmoid", name="prob_non_diabetic")(x)

    model = keras.Model(inputs, outputs, name="DiaTongueClassifier")
    return model, base_model


def compile_model(model, lr):
    model.compile(
        optimizer=keras.optimizers.Adam(learning_rate=lr),
        loss="binary_crossentropy",
        metrics=[
            keras.metrics.BinaryAccuracy(name="accuracy"),
            keras.metrics.AUC(name="auc"),
            keras.metrics.Precision(name="precision"),
            keras.metrics.Recall(name="recall"),
        ],
    )


def get_callbacks():
    MODEL_DIR.mkdir(parents=True, exist_ok=True)

    return [
        keras.callbacks.ModelCheckpoint(
            filepath=str(BEST_MODEL_PATH),
            monitor="val_auc",
            mode="max",
            save_best_only=True,
            verbose=1,
        ),
        keras.callbacks.EarlyStopping(
            monitor="val_auc",
            mode="max",
            patience=4,
            restore_best_weights=True,
            verbose=1,
        ),
        keras.callbacks.ReduceLROnPlateau(
            monitor="val_auc",
            mode="max",
            factor=0.3,
            patience=2,
            min_lr=1e-6,
            verbose=1,
        ),
    ]


def make_class_weights():
    diabetic_count, non_diabetic_count = get_class_counts(TRAIN_DIR)
    total = diabetic_count + non_diabetic_count

    print("\nTrain class counts:")
    print("diabetic     :", diabetic_count)
    print("non_diabetic :", non_diabetic_count)

    # label 0 -> diabetic
    # label 1 -> non_diabetic
    class_weight = {
        0: total / (2.0 * diabetic_count),
        1: total / (2.0 * non_diabetic_count),
    }

    print("Class weights:", class_weight)
    return class_weight


def collect_probs_and_labels(model, dataset):
    probs = []
    labels = []

    for batch_x, batch_y in dataset:
        pred = model.predict(batch_x, verbose=0).reshape(-1)
        probs.extend(pred.tolist())
        labels.extend(batch_y.numpy().reshape(-1).astype(int).tolist())

    return np.array(labels), np.array(probs)


def compute_metrics_from_threshold(y_true, probs, threshold):
    # prob >= threshold => non_diabetic (class 1)
    y_pred = (probs >= threshold).astype(int)

    tp_non = np.sum((y_true == 1) & (y_pred == 1))
    tn_non = np.sum((y_true == 0) & (y_pred == 0))
    fp_non = np.sum((y_true == 0) & (y_pred == 1))
    fn_non = np.sum((y_true == 1) & (y_pred == 0))

    recall_diabetic = tn_non / max((tn_non + fp_non), 1)
    recall_non_diabetic = tp_non / max((tp_non + fn_non), 1)

    precision_diabetic = tn_non / max((tn_non + fn_non), 1)
    precision_non_diabetic = tp_non / max((tp_non + fp_non), 1)

    f1_diabetic = (
        2 * precision_diabetic * recall_diabetic /
        max((precision_diabetic + recall_diabetic), 1e-8)
    )
    f1_non_diabetic = (
        2 * precision_non_diabetic * recall_non_diabetic /
        max((precision_non_diabetic + recall_non_diabetic), 1e-8)
    )

    accuracy = np.mean(y_true == y_pred)
    balanced_accuracy = (recall_diabetic + recall_non_diabetic) / 2.0
    macro_f1 = (f1_diabetic + f1_non_diabetic) / 2.0

    return {
        "threshold": float(threshold),
        "accuracy": float(accuracy),
        "balanced_accuracy": float(balanced_accuracy),
        "macro_f1": float(macro_f1),
        "diabetic_recall": float(recall_diabetic),
        "non_diabetic_recall": float(recall_non_diabetic),
        "diabetic_precision": float(precision_diabetic),
        "non_diabetic_precision": float(precision_non_diabetic),
        "f1_diabetic": float(f1_diabetic),
        "f1_non_diabetic": float(f1_non_diabetic),
        "tp_non_diabetic": int(tp_non),
        "tn_diabetic": int(tn_non),
        "fp_non_diabetic": int(fp_non),
        "fn_non_diabetic": int(fn_non),
    }


def find_best_threshold(y_true, probs):
    best = None

    for t in np.arange(0.35, 0.91, 0.01):
        metrics = compute_metrics_from_threshold(y_true, probs, threshold=t)

        if best is None:
            best = metrics
            continue

        if (
            metrics["balanced_accuracy"] > best["balanced_accuracy"]
            or (
                np.isclose(metrics["balanced_accuracy"], best["balanced_accuracy"])
                and metrics["diabetic_recall"] > best["diabetic_recall"]
            )
            or (
                np.isclose(metrics["balanced_accuracy"], best["balanced_accuracy"])
                and np.isclose(metrics["diabetic_recall"], best["diabetic_recall"])
                and metrics["threshold"] > best["threshold"]
            )
        ):
            best = metrics

    return best


def save_meta(best_val_metrics, test_metrics_at_best_threshold, class_names):
    meta = {
        "class_names": class_names,
        "label_0": "diabetic",
        "label_1": "non_diabetic",
        "recommended_threshold_for_non_diabetic": best_val_metrics["threshold"],
        "val_metrics_at_recommended_threshold": best_val_metrics,
        "test_metrics_at_recommended_threshold": test_metrics_at_best_threshold,
        "input_note": "Model expects raw RGB image tensor shaped [1,224,224,3]. Rescaling(1/255) is inside the model.",
    }

    with open(META_PATH, "w", encoding="utf-8") as f:
        json.dump(meta, f, indent=2)

    print(f"\nSaved meta: {META_PATH}")


def convert_to_tflite(model):
    converter = tf.lite.TFLiteConverter.from_keras_model(model)
    converter.optimizations = [tf.lite.Optimize.DEFAULT]
    tflite_model = converter.convert()
    TFLITE_MODEL_PATH.write_bytes(tflite_model)
    print(f"Saved: {TFLITE_MODEL_PATH}")


def copy_to_app():
    APP_MODEL_DIR.mkdir(parents=True, exist_ok=True)
    shutil.copy2(TFLITE_MODEL_PATH, APP_TFLITE_PATH)
    print(f"Copied to app assets: {APP_TFLITE_PATH}")


# =========================
# MAIN
# =========================
def main():
    print("=== DiaTongue Classifier Retraining ===")
    check_directories()

    train_ds, val_ds, test_ds, class_names = make_datasets()
    class_weight = make_class_weights()

    model, base_model = build_model()
    compile_model(model, lr=1e-3)

    model.summary()

    callbacks = get_callbacks()

    print("\n=== Stage 1: frozen base ===")
    model.fit(
        train_ds,
        validation_data=val_ds,
        epochs=STAGE1_EPOCHS,
        class_weight=class_weight,
        callbacks=callbacks,
        verbose=1,
    )

    print("\n=== Stage 2: fine-tuning ===")
    base_model.trainable = True

    for layer in base_model.layers[:-40]:
        layer.trainable = False

    for layer in base_model.layers:
        if isinstance(layer, layers.BatchNormalization):
            layer.trainable = False

    compile_model(model, lr=1e-5)

    model.fit(
        train_ds,
        validation_data=val_ds,
        epochs=STAGE2_EPOCHS,
        class_weight=class_weight,
        callbacks=callbacks,
        verbose=1,
    )

    print("\n=== Loading best checkpoint ===")
    best_model = keras.models.load_model(BEST_MODEL_PATH)

    print("\n=== Test evaluation @ default threshold (keras evaluate) ===")
    test_eval = best_model.evaluate(test_ds, verbose=1, return_dict=True)
    print(test_eval)

    print("\n=== Threshold tuning on validation set ===")
    y_val, p_val = collect_probs_and_labels(best_model, val_ds)
    best_val_metrics = find_best_threshold(y_val, p_val)

    print("Best validation threshold metrics:")
    for k, v in best_val_metrics.items():
        print(f"{k}: {v}")

    print("\n=== Test metrics at recommended threshold ===")
    y_test, p_test = collect_probs_and_labels(best_model, test_ds)
    test_metrics = compute_metrics_from_threshold(
        y_test,
        p_test,
        best_val_metrics["threshold"],
    )

    for k, v in test_metrics.items():
        print(f"{k}: {v}")

    print("\n=== Saving models ===")
    best_model.save(BEST_MODEL_PATH)
    print(f"Saved: {BEST_MODEL_PATH}")

    try:
        best_model.save(H5_MODEL_PATH)
        print(f"Saved: {H5_MODEL_PATH}")
    except Exception as e:
        print(f"Skipping legacy H5 save due to error: {e}")

    convert_to_tflite(best_model)
    copy_to_app()
    save_meta(best_val_metrics, test_metrics, class_names)

    print("\nClassifier training complete.")


if __name__ == "__main__":
    main()