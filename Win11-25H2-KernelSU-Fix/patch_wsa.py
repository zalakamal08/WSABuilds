#!/usr/bin/env python3
"""Patch an extracted WSABuilds 2407.40000.4.0 x64 folder for current Windows 11.

  python patch_wsa.py <WSA folder>           apply
  python patch_wsa.py <WSA folder> --check   report only

Shut WSA down first. Every location is verified before anything is written,
files that do not match are refused, and running it twice is harmless.
"""
import hashlib, mmap, pathlib, shutil, sys

PAGE, NOPS = 4096, b"\x90" * 6
# WsaClient.exe: name, file offset, original, patched (github.com/wesmar/WSAPatch, MIT)
CLIENT = [
    ("E_ACCESSDENIED dispatcher", 0xC93D, "81FB050007807519", "81FB05000780EB19"),
    ("GetResults() failure branch", 0x81EE5, "85C07826488B4D", "85C09090488B4D"),
]
# libhoudini expiry check: name, offset in its 4 KiB page, 16 bytes before the jump, the jump,
# sha256 of the page before / after (github.com/Vvamp/Libhoudini-hpe-14-timebomb-patch)
HOUDINI = [
    ("64-bit libhoudini", 0x085, "ffd0c7402000000000833dbfac760002", "0f83680d0000",
     "b3b6f77d4b537ba6ee336ebe9fbd399647acc7efc8bc77a3be35f74873de5a49",
     "77d0604c7333f287c709fe57e3c2fd3acb32692147d07d446433094514e719c6"),
    ("32-bit libhoudini", 0x29A, "2478c740100000000083ba50a3000002", "0f830b0d0000",
     "327026752d5c69171e287fbf922e042c451ea49576cce5662ab2fc2d6c3a66d6",
     "87807349b4eee941187264cad433a5391c9184deaa439a2b6d183cb2c0d0db6d"),
]


class PatchError(Exception):
    pass


def plan_client(data):
    plan = []
    for name, off, old, new in CLIENT:
        old, new = bytes.fromhex(old), bytes.fromhex(new)
        here = bytes(data[off:off + len(old)])
        if here == old:
            plan.append((name, off, new))
        elif here != new:
            raise PatchError(f"WsaClient.exe: {name}: unexpected bytes, unsupported version")
    return plan


def plan_vendor(image):
    plan = []
    for name, rel, ctx, jump, before, after in HOUDINI:
        ctx, hits, done, i = bytes.fromhex(ctx), [], 0, -1
        while (i := image.find(ctx, i + 1)) >= 0:
            pos = i + len(ctx)
            start = pos - rel
            if start < 0:
                continue
            digest = hashlib.sha256(image[start:start + PAGE]).hexdigest()
            if digest == before and image[pos:pos + 6] == bytes.fromhex(jump):
                hits.append(pos)
            elif digest == after:
                done += 1
        if len(hits) + done != 1:
            raise PatchError(f"vendor.vhdx: {name}: {len(hits) + done} matches, expected 1 "
                             "(different or already fixed libhoudini)")
        plan += [(name, pos, NOPS) for pos in hits]
    return plan


def main(argv):
    args = [a for a in argv if a != "--check"]
    if len(args) != 1:
        raise PatchError("usage: patch_wsa.py <WSA folder> [--check]")
    root, check = pathlib.Path(args[0]), "--check" in argv
    client, vendor = root / "WsaClient" / "WsaClient.exe", root / "vendor.vhdx"
    data = client.read_bytes()
    with open(vendor, "rb") as fh, mmap.mmap(fh.fileno(), 0, access=mmap.ACCESS_READ) as image:
        vendor_plan = plan_vendor(image)
    plans = [(client, plan_client(data)), (vendor, vendor_plan)]
    for path, plan in plans:
        for name, pos, _ in plan:
            print(f"{'needed ' if check else 'patching'} {path.name} @ {pos:#x}: {name}")
        if not plan:
            print(f"{path.name}: already patched")
    if check:
        return
    for path, plan in plans:
        if not plan:
            continue
        backup = path.with_name(path.name + ".bak")
        if not backup.exists():
            shutil.copy2(path, backup)
        with open(path, "r+b") as fh:
            for _, pos, new in plan:
                fh.seek(pos)
                fh.write(new)
    (root / "apex").mkdir(exist_ok=True)  # listed in filelist.txt but missing from some archives
    print("Done.")


if __name__ == "__main__":
    try:
        main(sys.argv[1:])
    except (PatchError, OSError) as e:
        sys.exit(f"ERROR: {e}")
