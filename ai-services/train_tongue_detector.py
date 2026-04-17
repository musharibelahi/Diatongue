from pathlib import Path
import shutil
import tensorflow as tf

IMG_SIZE = (224, 224)
BATCH_SIZE = 32
SEED = 42
EPOCHS_STAGE_1 = 12
EPOCHS_STAGE_2 = 8

ROOT = Path(__file__).resolve().parents[1]
SCRIPT_DIR = Path(__file__).resolve().parent
DATA_DIR = ROOT / "dataset_split" / "detector"
MODEL_DIR = SCRIPT_DIR / "model"
APP_MODEL_DIR = ROOT / "diatongue_app" / "assets" / "models"

MODEL_DIR.mkdir(parents=True, exist_ok=True)
APP_MODEL_DIR.mkdir(parents=True, exist_ok=True)

KERAS_PATH = MODEL_DIR / "tongue_detector.keras"
H5_PATH = MODEL_DIR / "tongue_detector.h5"
TFLITE_PATH = MODEL_DIR / "tongue_detector.tflite"
APP_TFLITE_PATH = APP_MODEL_DIR / "tongue_detector.tflite"


def load_ds(split_name: str, shuffle: bool):
    return tf.keras.utils.image_dataset_from_directory(
        DATA_DIR / split_name,
        image_size=IMG_SIZE,
        batch_size=BATCH_SIZE,
        label_mode="binary",
        shuffle=shuffle,
        seed=SEED,
    )


train_ds = load_ds("train", shuffle=True)
val_ds = load_ds("val", shuffle=False)
test_ds = load_ds("test", shuffle=False)

print("Detector class names:", train_ds.class_names)
print("IMPORTANT: expected order -> ['no_tongue', 'tongue']")

AUTOTUNE = tf.data.AUTOTUNE
train_ds = train_ds.prefetch(AUTOTUNE)
val_ds = val_ds.prefetch(AUTOTUNE)
test_ds = test_ds.prefetch(AUTOTUNE)

data_augmentation = tf.keras.Sequential(
    [
        tf.keras.layers.RandomFlip("horizontal"),
        tf.keras.layers.RandomRotation(0.08),
        tf.keras.layers.RandomZoom(0.10),
        tf.keras.layers.RandomContrast(0.10),
        tf.keras.layers.RandomTranslation(0.05, 0.05),
    ],
    name="data_augmentation",
)

base_model = tf.keras.applications.MobileNetV2(
    input_shape=(224, 224, 3),
    include_top=False,
    weights="imagenet",
)
base_model.trainable = False

inputs = tf.keras.Input(shape=(224, 224, 3))
x = tf.keras.layers.Rescaling(1.0 / 255.0)(inputs)
x = data_augmentation(x)
x = base_model(x, training=False)
x = tf.keras.layers.GlobalAveragePooling2D()(x)
x = tf.keras.layers.Dropout(0.25)(x)
outputs = tf.keras.layers.Dense(1, activation="sigmoid")(x)

model = tf.keras.Model(inputs, outputs, name="tongue_detector")

model.compile(
    optimizer=tf.keras.optimizers.Adam(1e-3),
    loss="binary_crossentropy",
    metrics=[
        "accuracy",
        tf.keras.metrics.Precision(name="precision"),
        tf.keras.metrics.Recall(name="recall"),
        tf.keras.metrics.AUC(name="auc"),
    ],
)

callbacks = [
    tf.keras.callbacks.EarlyStopping(
        monitor="val_loss",
        patience=4,
        restore_best_weights=True,
    ),
    tf.keras.callbacks.ReduceLROnPlateau(
        monitor="val_loss",
        factor=0.3,
        patience=2,
        min_lr=1e-6,
    ),
]

print("\n=== Stage 1: frozen base ===")
model.fit(
    train_ds,
    validation_data=val_ds,
    epochs=EPOCHS_STAGE_1,
    callbacks=callbacks,
)

print("\n=== Stage 2: fine-tuning ===")
base_model.trainable = True

for layer in base_model.layers[:-30]:
    layer.trainable = False

for layer in base_model.layers[-30:]:
    if isinstance(layer, tf.keras.layers.BatchNormalization):
        layer.trainable = False

model.compile(
    optimizer=tf.keras.optimizers.Adam(1e-5),
    loss="binary_crossentropy",
    metrics=[
        "accuracy",
        tf.keras.metrics.Precision(name="precision"),
        tf.keras.metrics.Recall(name="recall"),
        tf.keras.metrics.AUC(name="auc"),
    ],
)

model.fit(
    train_ds,
    validation_data=val_ds,
    epochs=EPOCHS_STAGE_2,
    callbacks=callbacks,
)

print("\n=== Test evaluation ===")
results = model.evaluate(test_ds, return_dict=True)
print(results)

print("\n=== Saving models ===")
model.save(KERAS_PATH)
model.save(H5_PATH)

converter = tf.lite.TFLiteConverter.from_keras_model(model)
tflite_model = converter.convert()

with open(TFLITE_PATH, "wb") as f:
    f.write(tflite_model)

shutil.copy2(TFLITE_PATH, APP_TFLITE_PATH)

print(f"Saved: {KERAS_PATH}")
print(f"Saved: {H5_PATH}")
print(f"Saved: {TFLITE_PATH}")
print(f"Copied to app assets: {APP_TFLITE_PATH}")
print("\nDetector training complete.")