import importlib.util
from pathlib import Path
import tempfile
import unittest

spec = importlib.util.spec_from_file_location("preview_encode", Path(__file__).resolve().parents[1]/"tools/preview_encode.py")
enc = importlib.util.module_from_spec(spec)
spec.loader.exec_module(enc)

class PreviewEncodeTest(unittest.TestCase):
    def test_missing_slots_hold_real_frames_and_source_is_unchanged(self):
        with tempfile.TemporaryDirectory() as base:
            root = Path(base)
            src, dst = root/"src", root/"dst"
            src.mkdir(); dst.mkdir()
            (src/"frame_000001.jpg").write_bytes(b"actual first")
            (src/"frame_000003.jpg").write_bytes(b"actual second")
            self.assertEqual(enc.fill_slots(src,dst,5),2)
            self.assertEqual([p.read_bytes() for p in sorted(dst.glob("*.jpg"))],
                             [b"actual first"]*3+[b"actual second"]*2)
            self.assertEqual(len(list(src.glob("*.jpg"))),2)
    def test_invalid_slot_range_or_empty_is_rejected(self):
        with tempfile.TemporaryDirectory() as base:
            root = Path(base)
            src,dst=root/"src",root/"dst";src.mkdir();dst.mkdir()
            for n in (0,1201,1):
                with self.assertRaises(ValueError):enc.fill_slots(src,dst,n)
            (src/"frame_000002.jpg").write_bytes(b"image")
            with self.assertRaises(ValueError):enc.fill_slots(src,dst,2)
    def test_no_overwrite_even_before_encoder_dependency(self):
        with tempfile.TemporaryDirectory() as base:
            root=Path(base);src=root/"src";src.mkdir();dest=root/"clip.mp4"
            dest.write_bytes(b"keep")
            with self.assertRaises(FileExistsError):enc.encode(src,dest,1)
            self.assertEqual(dest.read_bytes(),b"keep")

if __name__ == "__main__":unittest.main()
