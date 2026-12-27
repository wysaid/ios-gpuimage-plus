"""Fail closed on missing or incorrect synthetic simulator smoke results."""
import json
import sys

CHECKS = (
    "context", "created", "initial", "updated", "invalid", "preserved",
    "feedback", "passthrough", "transfer", "borrowed", "invalidated",
    "orientation", "orientationSwap", "orientationBorrowed",
    "uniformGain", "uniformGainUpdate", "reservedSamplerUnits",
    "intVector", "intVectorUpdate",
)

try:
    with open(sys.argv[1], encoding="utf-8") as result:
        r = json.load(result)
except (OSError, ValueError) as exc:
    raise SystemExit("Cannot read smoke result: " + str(exc))

if not isinstance(r, dict):
    raise SystemExit("Expected JSON object")
failures = [key for key in CHECKS if r.get(key) is not True]
version = r.get("glVersion")
if not isinstance(version, str) or not version.startswith("OpenGL ES 2."):
    failures.append("glVersion")
if failures:
    raise SystemExit("Failed smoke checks: " + ", ".join(failures))
print("Multi-input pixel and ownership smoke passed on the default shared GLES2 context:", r)
