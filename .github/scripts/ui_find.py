"""Finds something on an Android screen in a `uiautomator dump`.

ui_find.py ui.xml "Text"   prints the middle of the best match as "x y"
ui_find.py ui.xml --list   prints every label
"""

import re
import sys
import xml.etree.ElementTree as ET

path, wanted = sys.argv[1:]
labels = []
for node in ET.parse(path).iter("node"):
    label = node.get("text") or node.get("content-desc") or ""
    box = [int(n) for n in re.findall(r"-?\d+", node.get("bounds", ""))]
    if label and len(box) == 4 and box[2] > box[0] and box[3] > box[1]:
        labels.append((label, box))

if wanted == "--list":
    for label, box in labels:
        print(repr(label), box)
    sys.exit()

wanted = wanted.lower()
# The whole label first, then a line of it, then its start.
tests = (
    lambda s: s == wanted,
    lambda s: wanted in s.split("\n"),
    lambda s: s.startswith(wanted),
)
for test in tests:
    for label, (left, top, right, bottom) in labels:
        if test(label.lower()):
            print((left + right) // 2, (top + bottom) // 2)
            sys.exit()
sys.exit(1)
