"""Verify or download allowlisted Qwen3-TTS checkpoints and tokenizer."""

import argparse
import json
from pathlib import Path
import tempfile


MODEL_IDS = {
    "customvoice-0.6b": "Qwen/Qwen3-TTS-12Hz-0.6B-CustomVoice",
    "customvoice": "Qwen/Qwen3-TTS-12Hz-1.7B-CustomVoice",
    "voicedesign": "Qwen/Qwen3-TTS-12Hz-1.7B-VoiceDesign",
    "base": "Qwen/Qwen3-TTS-12Hz-1.7B-Base",
}
TOKENIZER_ID = "Qwen/Qwen3-TTS-Tokenizer-12Hz"


def has_weights(directory):
    return any(path.is_file() and not path.is_symlink()
               and path.stat().st_size > 0
               for path in directory.glob("*.safetensors"))


def valid_weights(directory):
    config = directory / "config.json"
    return (directory.is_dir() and not directory.is_symlink()
            and config.is_file() and not config.is_symlink()
            and config.stat().st_size > 0 and has_weights(directory))


def valid_tokenizer(directory):
    config = directory / "config.json"
    if not valid_weights(directory) or not config.is_file():
        return False
    try:
        return json.loads(config.read_text(encoding="utf-8")).get("model_type") == "qwen3_tts_tokenizer_12hz"
    except (OSError, ValueError):
        return False


def model_locations(models_dir, repo_id):
    name = repo_id.split("/")[-1]
    return (models_dir / name, models_dir / "qwen3-tts" / name)


def resolve_model(models_dir, model):
    if model == "auto":
        candidates = ("customvoice", "customvoice-0.6b")
    elif model in MODEL_IDS:
        candidates = (model,)
    else:
        raise ValueError(f"Unsupported Qwen3-TTS model: {model}")

    for candidate in candidates:
        repo_id = MODEL_IDS[candidate]
        for directory in model_locations(models_dir, repo_id):
            if valid_weights(directory):
                return candidate, repo_id, directory
    candidate = candidates[0]
    repo_id = MODEL_IDS[candidate]
    return candidate, repo_id, model_locations(models_dir, repo_id)[1]


def find_tokenizer(model_dir):
    embedded = model_dir / "speech_tokenizer"
    return embedded if valid_tokenizer(embedded) else None


def installed_models(models_dir):
    installed = []
    for model, repo_id in MODEL_IDS.items():
        locations = model_locations(models_dir, repo_id)
        existing = [directory for directory in locations
                    if directory.is_dir() and not directory.is_symlink()]
        if existing:
            directory = next(
                (candidate for candidate in existing if valid_weights(candidate)),
                existing[0])
            installed.append((model, directory))
    return installed


def provision(runtime_dir, model, allow_download=False, update_model=False,
              model_dir_override=None):
    models_dir = Path(runtime_dir) / "models"
    model, model_id, model_dir = resolve_model(models_dir, model)
    if model_dir_override is not None:
        model_dir = Path(model_dir_override)
    if not valid_weights(model_dir) and not allow_download and not update_model:
        raise FileNotFoundError(
            f"Missing or incomplete Qwen3-TTS checkpoint {model_id}. Rerun with -InstallMissing.")

    tokenizer_dir = find_tokenizer(model_dir)
    if tokenizer_dir is None and not allow_download and not update_model:
        raise FileNotFoundError(
            f"Missing Qwen3-TTS speech tokenizer for {model_id}. Rerun with -InstallMissing.")

    should_download = update_model or not valid_weights(model_dir) or tokenizer_dir is None

    if should_download:
        try:
            from huggingface_hub import snapshot_download
        except ImportError as error:
            raise RuntimeError("huggingface_hub is required to download Qwen3-TTS models.") from error
        model_dir.parent.mkdir(parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory(prefix=".qwen-model-stage-", dir=model_dir.parent) as work:
            staged_model = Path(work) / "checkpoint"
            print(f"{'Updating' if update_model else 'Downloading'} {model_id} from Hugging Face...", flush=True)
            snapshot_download(
                repo_id=model_id,
                repo_type="model",
                revision="main",
                local_dir=str(staged_model),
                force_download=update_model,
            )
            if not valid_weights(staged_model):
                raise ValueError(f"Downloaded repository is missing valid config.json or safetensors weights: {model_id}")
            staged_tokenizer = staged_model / "speech_tokenizer"
            if not valid_tokenizer(staged_tokenizer):
                print(f"Downloading {TOKENIZER_ID} from Hugging Face...", flush=True)
                snapshot_download(
                    repo_id=TOKENIZER_ID,
                    repo_type="model",
                    revision="main",
                    local_dir=str(staged_tokenizer),
                    force_download=update_model,
                )
            if not valid_tokenizer(staged_tokenizer):
                raise ValueError(f"Downloaded tokenizer is missing valid config.json or safetensors weights: {TOKENIZER_ID}")

            backup = Path(work) / "previous-checkpoint"
            if model_dir.exists():
                model_dir.replace(backup)
            try:
                staged_model.replace(model_dir)
            except OSError:
                if backup.exists() and not model_dir.exists():
                    backup.replace(model_dir)
                raise
            tokenizer_dir = model_dir / "speech_tokenizer"
            print(f"Verified local model files: {model_dir}", flush=True)

    print(f"Using Qwen3-TTS {model}: {model_dir}", flush=True)
    print(f"Using speech tokenizer: {tokenizer_dir}", flush=True)
    return model_dir, tokenizer_dir


def update_all_installed(runtime_dir):
    models_dir = Path(runtime_dir) / "models"
    models = installed_models(models_dir)
    if not models:
        print("No installed Qwen3-TTS models found; nothing to update.", flush=True)
        return []
    return [
        provision(runtime_dir, model, update_model=True, model_dir_override=directory)
        for model, directory in models
    ]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--runtime-dir", type=Path, required=True)
    parser.add_argument("--model", choices=("auto", *MODEL_IDS), default="auto")
    parser.add_argument("--download", action="store_true")
    parser.add_argument("--update-model", action="store_true")
    parser.add_argument("--update-installed-models", action="store_true")
    args = parser.parse_args()
    if args.update_installed_models:
        update_all_installed(args.runtime_dir)
        return 0
    model_dir, tokenizer_dir = provision(
        args.runtime_dir, args.model, args.download, args.update_model)
    print(f"Model: {model_dir}")
    print(f"Tokenizer: {tokenizer_dir}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
