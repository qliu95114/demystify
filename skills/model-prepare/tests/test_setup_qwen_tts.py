import importlib.util
from pathlib import Path
import sys
import tempfile
import unittest
from types import SimpleNamespace
from unittest.mock import patch


SCRIPT = Path(__file__).resolve().parents[1] / "scripts" / "setup_qwen_tts.py"
SPEC = importlib.util.spec_from_file_location("setup_qwen_tts", SCRIPT)
setup = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(setup)


class QwenTtsSetupTests(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        self.runtime = Path(self.directory.name)

    def make_model(self, repo):
        folder = self.runtime / "models" / repo.split("/")[-1]
        folder.mkdir(parents=True)
        model_type = "qwen3_tts_tokenizer_12hz" if repo == setup.TOKENIZER_ID else "qwen3_tts"
        (folder / "config.json").write_text(
            '{"model_type":"' + model_type + '"}', encoding="utf-8")
        (folder / "model.safetensors").write_bytes(b"fixture")
        return folder

    def test_requires_explicit_download_permission(self):
        with self.assertRaises(FileNotFoundError):
            setup.provision(self.runtime, "customvoice")

    def test_rejects_non_allowlisted_model(self):
        with self.assertRaisesRegex(ValueError, "Unsupported Qwen3-TTS model"):
            setup.resolve_model(self.runtime / "models", "arbitrary/repository")

    def test_cached_checkpoint_and_tokenizer_need_no_download(self):
        model = self.make_model(setup.MODEL_IDS["customvoice-0.6b"])
        tokenizer = model / "speech_tokenizer"
        tokenizer.mkdir()
        (tokenizer / "config.json").write_text(
            '{"model_type":"qwen3_tts_tokenizer_12hz"}', encoding="utf-8")
        (tokenizer / "model.safetensors").write_bytes(b"fixture tokenizer")
        fake_hub = SimpleNamespace(
            snapshot_download=lambda **kwargs: self.fail("unexpected download"))
        with patch.dict(sys.modules, {"huggingface_hub": fake_hub}):
            result = setup.provision(self.runtime, "auto")
        self.assertEqual(result, (model, tokenizer))

    def test_downloads_selected_checkpoint_and_embeds_tokenizer(self):
        calls = []

        def fake_download(repo_id, repo_type, revision, local_dir, force_download=False):
            calls.append((repo_id, force_download))
            directory = Path(local_dir)
            directory.mkdir(parents=True, exist_ok=True)
            model_type = ("qwen3_tts_tokenizer_12hz"
                          if repo_id == setup.TOKENIZER_ID else "qwen3_tts")
            (directory / "config.json").write_text(
                '{"model_type":"' + model_type + '"}', encoding="utf-8")
            (directory / "model.safetensors").write_bytes(b"fixture")
            return str(directory)

        fake_hub = SimpleNamespace(snapshot_download=fake_download)
        with patch.dict(sys.modules, {"huggingface_hub": fake_hub}):
            model, tokenizer = setup.provision(self.runtime, "customvoice", allow_download=True)
            self.assertEqual(tokenizer, model / "speech_tokenizer")
            model, tokenizer = setup.provision(self.runtime, "voicedesign", allow_download=True)
            self.assertEqual(tokenizer, model / "speech_tokenizer")
        self.assertEqual(calls, [
            (setup.MODEL_IDS["customvoice"], False), (setup.TOKENIZER_ID, False),
            (setup.MODEL_IDS["voicedesign"], False), (setup.TOKENIZER_ID, False),
        ])

    def test_update_stages_and_replaces_only_selected_checkpoint(self):
        model = self.make_model(setup.MODEL_IDS["customvoice-0.6b"])
        tokenizer = model / "speech_tokenizer"
        tokenizer.mkdir()
        (tokenizer / "config.json").write_text(
            '{"model_type":"qwen3_tts_tokenizer_12hz"}', encoding="utf-8")
        (tokenizer / "model.safetensors").write_bytes(b"old tokenizer")
        (model / "model.safetensors").write_bytes(b"old model")
        calls = []

        def fake_download(repo_id, repo_type, revision, local_dir, force_download=False):
            calls.append((repo_id, force_download, Path(local_dir)))
            directory = Path(local_dir)
            directory.mkdir(parents=True, exist_ok=True)
            model_type = ("qwen3_tts_tokenizer_12hz"
                          if repo_id == setup.TOKENIZER_ID else "qwen3_tts")
            (directory / "config.json").write_text(
                '{"model_type":"' + model_type + '"}', encoding="utf-8")
            (directory / "model.safetensors").write_bytes(b"updated")
            return str(directory)

        fake_hub = SimpleNamespace(snapshot_download=fake_download)
        with patch.dict(sys.modules, {"huggingface_hub": fake_hub}):
            updated_model, updated_tokenizer = setup.provision(
                self.runtime, "customvoice-0.6b", update_model=True)
        self.assertEqual(updated_model, model)
        self.assertEqual(updated_tokenizer, model / "speech_tokenizer")
        self.assertEqual((model / "model.safetensors").read_bytes(), b"updated")
        self.assertEqual((updated_tokenizer / "model.safetensors").read_bytes(), b"updated")
        self.assertEqual([call[:2] for call in calls], [
            (setup.MODEL_IDS["customvoice-0.6b"], True),
            (setup.TOKENIZER_ID, True),
        ])
        self.assertFalse(any(self.runtime.glob("models/.qwen-model-stage-*")))

    def test_failed_update_preserves_existing_checkpoint(self):
        model = self.make_model(setup.MODEL_IDS["customvoice-0.6b"])
        original = (model / "model.safetensors").read_bytes()

        def fake_download(repo_id, repo_type, revision, local_dir, force_download=False):
            directory = Path(local_dir)
            directory.mkdir(parents=True, exist_ok=True)
            (directory / "config.json").write_text('{"model_type":"qwen3_tts"}', encoding="utf-8")
            (directory / "model.safetensors").write_bytes(b"partial")
            return str(directory)

        with patch.dict(sys.modules, {"huggingface_hub": SimpleNamespace(
                snapshot_download=fake_download)}), self.assertRaises(ValueError):
            setup.provision(self.runtime, "customvoice-0.6b", update_model=True)
        self.assertEqual((model / "model.safetensors").read_bytes(), original)
        self.assertFalse(any(self.runtime.glob("models/.qwen-model-stage-*")))

    def test_update_all_installed_updates_each_present_checkpoint_only(self):
        installed = [
            self.make_model(setup.MODEL_IDS["customvoice-0.6b"]),
            self.make_model(setup.MODEL_IDS["voicedesign"]),
        ]
        calls = []

        def fake_download(repo_id, repo_type, revision, local_dir, force_download=False):
            calls.append(repo_id)
            directory = Path(local_dir)
            directory.mkdir(parents=True, exist_ok=True)
            model_type = ("qwen3_tts_tokenizer_12hz"
                          if repo_id == setup.TOKENIZER_ID else "qwen3_tts")
            (directory / "config.json").write_text(
                '{"model_type":"' + model_type + '"}', encoding="utf-8")
            (directory / "model.safetensors").write_bytes(b"updated")
            return str(directory)

        with patch.dict(sys.modules, {"huggingface_hub": SimpleNamespace(
                snapshot_download=fake_download)}):
            results = setup.update_all_installed(self.runtime)
        self.assertEqual([result[0] for result in results], installed)
        self.assertEqual(calls, [
            setup.MODEL_IDS["customvoice-0.6b"], setup.TOKENIZER_ID,
            setup.MODEL_IDS["voicedesign"], setup.TOKENIZER_ID,
        ])
        self.assertNotIn(setup.MODEL_IDS["base"], calls)

    def test_reuses_preexisting_model_root_and_tokenizer_without_download(self):
        model = self.make_model(setup.MODEL_IDS["customvoice-0.6b"])
        tokenizer = model / "speech_tokenizer"
        tokenizer.mkdir()
        (tokenizer / "config.json").write_text(
            '{"model_type":"qwen3_tts_tokenizer_12hz"}', encoding="utf-8")
        (tokenizer / "model.safetensors").write_bytes(b"fixture tokenizer")
        with patch.dict(sys.modules, {"huggingface_hub": SimpleNamespace(
                snapshot_download=lambda **kwargs: self.fail("unexpected download"))}):
            self.assertEqual(setup.provision(self.runtime, "auto"), (model, tokenizer))


if __name__ == "__main__":
    unittest.main()
