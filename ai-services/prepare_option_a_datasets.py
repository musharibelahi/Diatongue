from pathlib import Path
import random
import shutil

SEED = 42
TRAIN_RATIO = 0.70
VAL_RATIO = 0.15
TEST_RATIO = 0.15

ROOT = Path(__file__).resolve().parents[1]
RAW_ROOT = ROOT / "dataset"
SPLIT_ROOT = ROOT / "dataset_split"

TASKS = {
    "detector": ["tongue", "no_tongue"],
    "classifier": ["diabetic", "non_diabetic"],
}

random.seed(SEED)


def reset_dir(path: Path):
    if path.exists():
        shutil.rmtree(path)
    path.mkdir(parents=True, exist_ok=True)


def split_files(files):
    random.shuffle(files)
    n = len(files)

    n_train = int(n * TRAIN_RATIO)
    n_val = int(n * VAL_RATIO)

    train_files = files[:n_train]
    val_files = files[n_train:n_train + n_val]
    test_files = files[n_train + n_val:]

    return train_files, val_files, test_files


def copy_files(file_list, dst_dir: Path):
    dst_dir.mkdir(parents=True, exist_ok=True)
    for src in file_list:
        shutil.copy2(src, dst_dir / src.name)


def process_task(task_name: str, class_names: list[str]):
    print(f"\n=== Preparing {task_name} dataset ===")

    task_raw_root = RAW_ROOT / task_name
    task_split_root = SPLIT_ROOT / task_name

    reset_dir(task_split_root)

    for split_name in ["train", "val", "test"]:
        for class_name in class_names:
            (task_split_root / split_name / class_name).mkdir(parents=True, exist_ok=True)

    for class_name in class_names:
        class_dir = task_raw_root / class_name

        if not class_dir.exists():
            raise FileNotFoundError(f"Missing folder: {class_dir}")

        files = []
        for ext in ["*.jpg", "*.jpeg", "*.png", "*.bmp", "*.webp"]:
            files.extend(class_dir.glob(ext))

        if len(files) < 10:
            raise ValueError(f"Not enough images in {class_dir}. Found: {len(files)}")

        train_files, val_files, test_files = split_files(files)

        copy_files(train_files, task_split_root / "train" / class_name)
        copy_files(val_files, task_split_root / "val" / class_name)
        copy_files(test_files, task_split_root / "test" / class_name)

        print(
            f"{class_name}: total={len(files)} | "
            f"train={len(train_files)} | val={len(val_files)} | test={len(test_files)}"
        )


def main():
    for task_name, class_names in TASKS.items():
        process_task(task_name, class_names)

    print("\nAll datasets prepared successfully.")
    print(f"Split datasets saved in: {SPLIT_ROOT}")


if __name__ == "__main__":
    main()