#!/usr/bin/env python3
"""Offline manifest, Lua 5.1 syntax, bindings XML, texture and safety checks."""
import argparse
from pathlib import Path
import re
import struct
import subprocess
import xml.etree.ElementTree as ET
from package import texture_sizes
from release import manifest_scripts, read_release

parser = argparse.ArgumentParser()
parser.add_argument("--luac", default="luac5.1")
args = parser.parse_args()
version = subprocess.run([args.luac, "-v"], check=True, capture_output=True, text=True)
assert "Lua 5.1" in version.stdout + version.stderr, "Use a Lua 5.1 compiler"
root = Path(__file__).resolve().parents[1]
toc = (root / "BagMarks.toc").read_text()
assert "## Interface: 16001" in toc
assert "## SavedVariables: BagMarksDB" in toc
assert "## SavedVariablesPerCharacter: BagMarksCharDB" in toc
addon_version, _ = read_release(root)
runtime = [root / name for name in manifest_scripts(toc)]
assert set(runtime) == set((root / "src").rglob("*.lua")), "Every src/ Lua file must appear in the TOC"
assert not list(root.glob("*.lua")), "Keep runtime Lua files under src/"
code = "\n".join(path.read_text() for path in runtime)
for callback in re.findall(r"^## AddonCompartment\w*: (\w+)$", toc, re.MULTILINE):
    assert f"function {callback}(" in code, callback
for path in runtime + sorted((root / "tests").glob("*.lua")):
    subprocess.run([args.luac, "-p", str(path)], check=True)
    source = path.read_text()
    if path in runtime:
        assert not re.search(r"\b(?:SendMail|DeleteCursorItem|RunMacroText|AcceptTrade)\s*\(", source), path
        assert not re.search(r"\bC_Item\.(?:DeleteItem|ConfirmDeleteItem)\s*\(", source), path
        assert not re.search(r"(?:C_Container\.\w+|C_Item\.\w+|ContainerFrameItemButton_OnClick)\s*=", source), path
        assert "SetOverrideBinding" not in source
for path in runtime + list(root.rglob("*.md")):
    assert chr(0x2014) not in path.read_text(), path
bindings = ET.parse(root / "Bindings.xml").getroot()
assert bindings.tag == "Bindings"
registered = {binding.attrib["name"]: binding for binding in bindings.findall("Binding")}
expected = {"BAGMARKS_TOGGLE_MODE": "BagMarks_ToggleMarkingMode",
            "BAGMARKS_CYCLE_HOVERED": "BagMarks_MarkHoveredItem"}
assert len(bindings) == len(registered) == len(expected)
assert registered.keys() == expected.keys()
for name, callback in expected.items():
    binding = registered[name]
    assert f"{callback}();" in binding.text
    assert f"function {callback}(" in code
    assert f"BINDING_NAME_{name}" in code
    assert "key" not in binding.attrib, "Shortcuts must start unbound"
for name, (expected_width, expected_height) in texture_sizes(addon_version).items():
    data = (root / "Media" / f"{name}.tga").read_bytes()
    width, height, depth = struct.unpack_from("<HHB", data, 12)
    assert (width, height, depth) == (expected_width, expected_height, 32)
    assert data[2] == 2, "Textures must be uncompressed true-color TGA"
    alpha = data[18 + 3:18 + width * height * 4:4]
    assert min(alpha) == 0 and max(alpha) == 255, "Texture needs transparent and opaque pixels"
    if name == "Border":
        assert alpha[16 * width + 16] == 0 and alpha[16 * width] == 255, "Border must frame a clear center"
        assert alpha[16 * width + 4] > 200, "Border needs its thicker five-pixel band"
    if name == "Circles":
        assert alpha[16 * width + 16] == 255 and alpha[0] == 0, "Circles must have a solid center and clear corners"
icon_path = re.search(r"^## IconTexture: (.+)$", toc, re.MULTILINE)[1]
assert icon_path.startswith("Interface\\AddOns\\BagMarks\\")
assert (root / icon_path.removeprefix("Interface\\AddOns\\BagMarks\\").replace("\\", "/")).is_file()
for document in (root / "README.md", root / "docs" / "GUIDE.md"):
    for link in re.findall(r'\]\(([^)]+)\)|src="([^"]+)"', document.read_text()):
        target = next(part for part in link if part)
        if not target.startswith(("https://", "http://", "#")):
            assert (document.parent / target.split("#", 1)[0]).is_file(), (document, target)
print("Static checks passed: manifest, Lua 5.1 syntax, XML, textures, and safety rules.")
