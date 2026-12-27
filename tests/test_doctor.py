import importlib.util
from pathlib import Path
from types import SimpleNamespace
import unittest
from unittest.mock import patch

spec = importlib.util.spec_from_file_location("doctor", Path(__file__).resolve().parents[1] / "tools/doctor.py")
doctor = importlib.util.module_from_spec(spec)
spec.loader.exec_module(doctor)

class DoctorTest(unittest.TestCase):
    def test_explicit_invalid_does_not_fall_back(self):
        with patch.object(doctor.shutil, "which", side_effect=lambda x: "/fallback" if x == "godot" else None):
            self.assertIsNone(doctor.find_executable("/invalid", "GODOT_BIN", ("godot",)))
    def test_version_timeout(self):
        with patch.object(doctor.subprocess, "run", side_effect=doctor.subprocess.TimeoutExpired("test", 8)):
            self.assertIsNone(doctor.version("/test", "--version"))
    def test_version_mismatch(self):
        with patch.object(doctor, "version", return_value=["4.7.0"]):
            row = doctor.probe("Godot", "/godot", ("--version",), "wanted", lambda s: s.startswith("4.8."))
            self.assertEqual("unverified", row["status"])
    def test_missing_optional_and_required(self):
        self.assertEqual("optional", doctor.probe("Lean", None, ("--version",), "wanted", optional=True)["status"])
        self.assertEqual("missing", doctor.probe("Lean", None, ("--version",), "wanted")["status"])
    def test_required_export_switch(self):
        with patch.object(doctor, "find_executable", return_value=None):
            self.assertEqual("optional", doctor.inspect(SimpleNamespace(godot=None, lean=None, ffmpeg=None, require_export=False))[2]["status"])
            self.assertEqual("missing", doctor.inspect(SimpleNamespace(godot=None, lean=None, ffmpeg=None, require_export=True))[2]["status"])

if __name__ == "__main__":
    unittest.main()
