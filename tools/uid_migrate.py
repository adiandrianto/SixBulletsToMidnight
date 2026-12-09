"""Godot 4 UID migration for a project directory.

1. Collects every resource's UID (.uid sidecars, .import files, .tscn/.tres headers).
2. Creates UIDs for resources that have none (sidecar for scripts/shaders,
   header attribute for .tscn/.tres).
3. Adds uid="..." to every [ext_resource] that lacks one.
4. Rewrites preload("res://x") / load("res://x") literals in .gd files to
   preload("uid://...") with a trailing "# res://x" comment for readability.
5. Rewrites run/main_scene in project.godot.

Usage: python3 -I uid_migrate.py <project_dir> [--dry-run]
"""
import os
import re
import secrets
import sys

ROOT = os.path.abspath(sys.argv[1])
DRY = "--dry-run" in sys.argv
SKIP_DIRS = {".git", ".godot", "sim_results"}
SIDECAR_EXT = (".gd", ".gdshader", ".gdshaderinc", ".cs")
TEXT_RES_EXT = (".tscn", ".tres")

# Godot ResourceUID::id_to_text alphabet: a-y then 0-8 (base 34).
ALPHABET = "abcdefghijklmnopqrstuvwxy012345678"


def new_uid(existing: set) -> str:
    while True:
        n = secrets.randbits(63)
        s = ""
        while True:
            s = ALPHABET[n % 34] + s
            n //= 34
            if n == 0:
                break
        uid = "uid://" + s
        if uid not in existing:
            existing.add(uid)
            return uid


def res_path(abs_path: str) -> str:
    return "res://" + os.path.relpath(abs_path, ROOT).replace(os.sep, "/")


def walk():
    for d, dirs, files in os.walk(ROOT):
        dirs[:] = [x for x in dirs if x not in SKIP_DIRS]
        for f in files:
            yield os.path.join(d, f)


def read(p):
    with open(p, encoding="utf-8") as fh:
        return fh.read()


def write(p, text):
    if not DRY:
        with open(p, "w", encoding="utf-8", newline="") as fh:
            fh.write(text)


uids: dict = {}          # res:// path -> uid://
all_uids: set = set()
created = []

HEADER_RE = re.compile(r'^\[(gd_scene|gd_resource)([^\]]*)\]', re.M)
UID_ATTR_RE = re.compile(r'\buid="(uid://[^"]+)"')

files = list(walk())

# Pass 1: collect existing UIDs.
for p in files:
    if p.endswith(".uid"):
        src = p[:-4]
        uid = read(p).strip()
        if uid.startswith("uid://"):
            uids[res_path(src)] = uid
            all_uids.add(uid)
    elif p.endswith(".import"):
        m = re.search(r'^uid="(uid://[^"]+)"', read(p), re.M)
        if m:
            uids[res_path(p[:-7])] = m.group(1)
            all_uids.add(m.group(1))
    elif p.endswith(TEXT_RES_EXT):
        m = HEADER_RE.search(read(p))
        if m:
            u = UID_ATTR_RE.search(m.group(2))
            if u:
                uids[res_path(p)] = u.group(1)
                all_uids.add(u.group(1))

# Pass 2: create missing UIDs.
for p in files:
    rp = res_path(p)
    if p.endswith(SIDECAR_EXT) and rp not in uids:
        uid = new_uid(all_uids)
        uids[rp] = uid
        write(p + ".uid", uid + "\n")
        created.append((rp, uid))
    elif p.endswith(TEXT_RES_EXT) and rp not in uids:
        text = read(p)
        m = HEADER_RE.search(text)
        if not m:
            continue
        uid = new_uid(all_uids)
        uids[rp] = uid
        header = m.group(0)[:-1] + f' uid="{uid}"]'
        write(p, text[:m.start()] + header + text[m.end():])
        created.append((rp, uid))

# Pass 3: ext_resource lines without uid.
EXT_RE = re.compile(r'^\[ext_resource ([^\]]*)\]', re.M)
ext_fixed = []
unresolved = []
for p in files:
    if not p.endswith(TEXT_RES_EXT):
        continue
    text = read(p)

    def fix(m):
        attrs = m.group(1)
        if "uid=" in attrs:
            return m.group(0)
        pm = re.search(r'path="([^"]+)"', attrs)
        if not pm:
            return m.group(0)
        uid = uids.get(pm.group(1))
        if not uid:
            unresolved.append((res_path(p), pm.group(1)))
            return m.group(0)
        ext_fixed.append((res_path(p), pm.group(1)))
        new_attrs = attrs.replace("path=", 'uid="' + uid + '" path=', 1)
        return "[ext_resource " + new_attrs + "]"

    new = EXT_RE.sub(fix, text)
    if new != text:
        write(p, new)

# Pass 4: preload/load literals in scripts.
LOAD_RE = re.compile(r'\b(preload|load|ResourceLoader\.load)\("(res://[^"%]+)"\)')
script_fixed = []
for p in files:
    if not p.endswith(".gd"):
        continue
    text = read(p)
    out_lines = []
    changed = False
    for line in text.split("\n"):
        paths = []

        def sub(m):
            uid = uids.get(m.group(2))
            if not uid:
                unresolved.append((res_path(p), m.group(2)))
                return m.group(0)
            paths.append(m.group(2))
            return f'{m.group(1)}("{uid}")'

        new_line = LOAD_RE.sub(sub, line)
        if paths:
            changed = True
            script_fixed.extend((res_path(p), x) for x in paths)
            if "#" not in new_line.split('"uid://')[-1]:
                new_line = new_line.rstrip() + "  # " + ", ".join(paths)
        out_lines.append(new_line)
    if changed:
        write(p, "\n".join(out_lines))

# Pass 5: main scene.
proj = os.path.join(ROOT, "project.godot")
ptext = read(proj)
m = re.search(r'^run/main_scene="(res://[^"]+)"', ptext, re.M)
if m and m.group(1) in uids:
    ptext = ptext.replace(m.group(0), f'run/main_scene="{uids[m.group(1)]}"')
    write(proj, ptext)

print(f"UIDs created: {len(created)}")
for rp, uid in created:
    print(f"  {uid}  {rp}")
print(f"ext_resource uids added: {len(ext_fixed)}")
print(f"script load/preload rewritten: {len(script_fixed)}")
print(f"unresolved: {len(unresolved)}")
for f, t in unresolved:
    print(f"  {f} -> {t}")
