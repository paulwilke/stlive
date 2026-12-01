"""server_src.py SRC DEST: copy the StLive server sources (the list in StlSources class >> fileNames, read from
SRC/StLiveControl/StlSources.class.st) from SRC (the checkout's smalltalk/src) into DEST, in the same relative
paths."""
import re, sys, shutil, pathlib
src, dest = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
spec = src / "StLiveControl/StlSources.class.st"
m = re.search(r"StlSources class >> fileNames \[\s*\^\s*#\(([^)]*)\)", spec.read_text())
files = re.findall(r"'([^']+)'", m.group(1)) if m else []
if not files:
    sys.exit(f"server_src: no file names found in {spec} (StlSources class >> fileNames)")
for rel in files:
    (dest / rel).parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(src / rel, dest / rel)
