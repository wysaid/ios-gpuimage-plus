"""Exercise the runner validator with and without Python optimization."""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

VALIDATOR = Path(__file__).with_name("validate-result.py")
VALID = dict.fromkeys((
    "context", "created", "initial", "updated", "invalid", "preserved",
    "feedback", "passthrough", "transfer", "borrowed", "invalidated",
    "orientation", "orientationSwap", "orientationBorrowed",
    "uniformGain", "uniformGainUpdate", "reservedSamplerUnits",
    "intVector", "intVectorUpdate",
), True)
VALID["glVersion"] = "OpenGL ES 2.0 QA"


class ValidatorTest(unittest.TestCase):
    def test_results(self):
        cases = {
            "valid": (json.dumps(VALID), True),
            "false": (json.dumps(dict(VALID, passthrough=False)), False),
            "missing": (json.dumps({"context": True}), False),
            "numeric": (json.dumps(dict(VALID, uniformGain=1)), False),
            "wrong-version": (json.dumps(dict(VALID, glVersion="OpenGL ES 3.0")), False),
            "wrong-type": ("[]", False),
            "malformed": ("{", False),
        }
        with tempfile.TemporaryDirectory() as tmp:
            result = Path(tmp) / "result.json"
            for optimize in ("", "1"):
                for name, (payload, success) in cases.items():
                    with self.subTest(optimize=optimize, case=name):
                        result.write_text(payload, encoding="utf-8")
                        run = subprocess.run(
                            [sys.executable, str(VALIDATOR), str(result)],
                            env=dict(os.environ, PYTHONOPTIMIZE=optimize),
                            capture_output=True, text=True, check=False,
                        )
                        self.assertEqual(run.returncode == 0, success, run.stdout + run.stderr)


if __name__ == "__main__":
    unittest.main()
