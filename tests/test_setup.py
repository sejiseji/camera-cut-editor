import hashlib
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

ROOT=Path(__file__).resolve().parents[1]
class SetupTest(unittest.TestCase):
    def test_existing_directory_and_symlink_refused_without_modification(self):
        with tempfile.TemporaryDirectory() as td:
            base=Path(td)
            (base/"tools").mkdir();shutil.copy2(ROOT/"tools/setup.py",base/"tools/setup.py")
            (base/"runtime").mkdir()
            sentinel=base/"runtime"/"keep.txt";sentinel.write_text("unchanged")
            proc=subprocess.run([sys.executable,str(base/"tools/setup.py"),"--sample"],capture_output=True,text=True)
            self.assertNotEqual(0,proc.returncode);self.assertEqual("unchanged",sentinel.read_text())
            shutil.rmtree(base/"runtime")
            target=base/"outside";target.mkdir();(target/"keep").write_text("unchanged")
            (base/"runtime").symlink_to(target,target_is_directory=True)
            proc=subprocess.run([sys.executable,str(base/"tools/setup.py"),"--sample"],capture_output=True,text=True)
            self.assertNotEqual(0,proc.returncode);self.assertEqual("unchanged",(target/"keep").read_text())
if __name__=="__main__":
    unittest.main()
