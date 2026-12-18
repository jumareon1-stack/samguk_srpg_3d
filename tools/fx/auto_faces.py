"""Fill tools/fx/faces.json with find_face guesses for portraits that have no entry yet.  Usage: auto_faces.py <project> id ..."""
import json, sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).parent))
from find_face import find
root = Path(sys.argv[1])
fp = root / "tools/fx/faces.json"
spec = json.loads(fp.read_text(encoding="utf-8"))
n = 0
for pid in sys.argv[2:]:
    if pid in spec:
        continue
    f = find(root / f"assets/portraits/{pid}.png")
    spec[pid] = [round(v, 3) for v in (f or (0.5, 0.27, 0.36))]
    n += 1
fp.write_text(json.dumps(spec, ensure_ascii=False, indent=1), encoding="utf-8")
print("added", n)
