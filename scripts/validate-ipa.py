#!/usr/bin/env python3
"""Release validation for a built Vitrine IPA. Exits 1 if anything is wrong.

  scripts/validate-ipa.py path/to/vitrine-<version>.ipa [--version V] [--report out.json]
                          [--min-mb 20] [--max-mb 1900]

Checks (all of them run, so one log shows every problem):
  size       within --min-mb .. --max-mb (GitHub's per-asset limit is 2 GB)
  zip        valid zip, no absolute or ".." paths, no entry named like the removed Premium spoofer
  app        Payload/<Name>.app/ exists and its Info.plist parses (CFBundleIdentifier, CFBundleExecutable,
             CFBundleShortVersionString present, the executable exists)
  version    file name is vitrine-<version>.ipa, and the tweak dylib carries <version> (it is compiled in
             as SG_VERSION, which is what the About page shows). <version> is --version, else version.txt.
  injected   a *spotifyglass*.dylib is inside the app and the main executable has a load command for it
  premium    no "SGPremium" string anywhere in the app's binaries, and no "SPTPremiumService" in the files
             this project adds (Spotify's own binary legitimately names its own classes, so that string is
             only an error in the tweak's own dylibs/appex).
"""
import argparse, json, os, plistlib, re, struct, sys, zipfile

FORBIDDEN_EVERYWHERE = [b"SGPremium"]
FORBIDDEN_IN_TWEAK = [b"SGPremium", b"SPTPremiumService"]
LOAD_CMDS = {0xC, 0x80000018, 0x8000001F, 0x80000023}  # LOAD_DYLIB, LOAD_WEAK, REEXPORT, LOAD_UPWARD
MACHO_MAGICS = {b"\xcf\xfa\xed\xfe", b"\xce\xfa\xed\xfe", b"\xca\xfe\xba\xbe", b"\xbe\xba\xfe\xca"}

fails, notes = [], []
def ok(msg): notes.append(msg); print("ok   " + msg)
def bad(msg): fails.append(msg); print("FAIL " + msg)

def dylib_names(data):
    """Names in the load commands of a Mach-O (thin or fat); [] if it is not one."""
    magic = data[:4]
    if magic in (b"\xca\xfe\xba\xbe", b"\xbe\xba\xfe\xca"):
        e = ">" if magic == b"\xca\xfe\xba\xbe" else "<"
        n = struct.unpack(e + "I", data[4:8])[0]
        out = []
        for i in range(min(n, 8)):
            off, size = struct.unpack(e + "II", data[8 + 20 * i + 8: 8 + 20 * i + 16])
            out += dylib_names(data[off:off + size])
        return out
    if magic == b"\xcf\xfa\xed\xfe": hdr = 32
    elif magic == b"\xce\xfa\xed\xfe": hdr = 28
    else: return []
    ncmds = struct.unpack("<I", data[16:20])[0]
    pos, out = hdr, []
    for _ in range(ncmds):
        if pos + 8 > len(data): break
        cmd, size = struct.unpack("<II", data[pos:pos + 8])
        if size < 8: break
        if cmd in LOAD_CMDS:
            name_off = struct.unpack("<I", data[pos + 8:pos + 12])[0]
            out.append(data[pos + name_off:pos + size].split(b"\0")[0].decode("utf-8", "replace"))
        pos += size
    return out

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("ipa"); ap.add_argument("--version"); ap.add_argument("--report")
    ap.add_argument("--min-mb", type=float, default=20); ap.add_argument("--max-mb", type=float, default=1900)
    a = ap.parse_args()
    root = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
    version = a.version
    if not version:
        try: version = open(os.path.join(root, "version.txt")).read().strip()
        except OSError: version = ""
    if not version: bad("no version: pass --version or run from a checkout with version.txt")
    print("validating %s (expected version %s)" % (os.path.basename(a.ipa), version or "?"))

    if not os.path.isfile(a.ipa):
        bad("IPA not found: " + a.ipa); return finish(a, version)
    mb = os.path.getsize(a.ipa) / 1048576
    (ok if a.min_mb <= mb <= a.max_mb else bad)("size %.1f MB (allowed %g-%g MB)" % (mb, a.min_mb, a.max_mb))

    try: z = zipfile.ZipFile(a.ipa)
    except zipfile.BadZipFile as e:
        bad("not a valid zip: %s" % e); return finish(a, version)
    with z:
        names = z.namelist()
        broken = z.testzip()
        (ok if broken is None else bad)("zip integrity" + ("" if broken is None else ": first bad entry " + broken))
        unsafe = [n for n in names if n.startswith("/") or ".." in n.split("/")]
        (ok if not unsafe else bad)("no unsafe paths" + ("" if not unsafe else ": " + unsafe[0]))
        sneaky = [n for n in names if "sgpremium" in n.lower()]
        (ok if not sneaky else bad)("no SGPremium file names" + ("" if not sneaky else ": " + sneaky[0]))

        apps = sorted({m.group(0) for n in names for m in [re.match(r"^Payload/[^/]+\.app/", n)] if m})
        if len(apps) != 1:
            bad("expected exactly one Payload/*.app, found %d" % len(apps)); return finish(a, version)
        app = apps[0]; ok("app bundle " + app)

        exe = None
        try:
            info = plistlib.loads(z.read(app + "Info.plist"))
            missing = [k for k in ("CFBundleIdentifier", "CFBundleExecutable", "CFBundleShortVersionString") if not info.get(k)]
            if missing: bad("Info.plist missing " + ", ".join(missing))
            else: ok("Info.plist parses (id %s, Spotify %s)" % (info.get("CFBundleIdentifier"), info.get("CFBundleShortVersionString")))
            exe = info.get("CFBundleExecutable")
        except Exception as e:
            bad("Info.plist does not parse: %s" % e)
        main_bin = None
        if exe:
            if app + exe in names: main_bin = app + exe; ok("main executable " + exe)
            else: bad("main executable %s is not in the bundle" % exe)

        base = os.path.basename(a.ipa)
        if base.startswith("vitrine-"):
            (ok if base == "vitrine-%s.ipa" % version else bad)("file name %s %s vitrine-%s.ipa" % (base, "matches" if base == "vitrine-%s.ipa" % version else "should be", version))
        else:
            ok("file name check skipped (%s is not vitrine-*.ipa)" % base)

        tweak = [n for n in names if n.startswith(app) and not n.endswith("/") and re.search(r"spotifyglass", n, re.I)]
        dylibs = [n for n in tweak if n.lower().endswith(".dylib") and "/Frameworks/" in n]
        tweak_dylib = [n for n in dylibs if re.search(r"spotifyglass\.dylib$", n, re.I)]
        if not tweak_dylib:
            bad("tweak dylib (Frameworks/*spotifyglass.dylib) is not in the app")
        else:
            ok("tweak dylib " + tweak_dylib[0][len(app):])
            if main_bin:
                loads = dylib_names(z.read(main_bin))
                want = os.path.basename(tweak_dylib[0])
                hit = [l for l in loads if os.path.basename(l).lower() == want.lower()]
                (ok if hit else bad)("main executable loads the tweak (%s)" % (hit[0] if hit else "no load command for " + want))
            if version:
                data = z.read(tweak_dylib[0])
                (ok if version.encode() in data else bad)("tweak dylib carries version string %s" % version)

        # Premium check. Stream every file so big binaries are not held twice.
        hits = []
        longest = max(len(s) for s in FORBIDDEN_IN_TWEAK)
        for info_ in z.infolist():
            n = info_.filename
            if n.endswith("/") or not n.startswith(app) or info_.file_size < 16: continue
            ours = n in tweak or "/PlugIns/" in n and re.search(r"glass", n, re.I) is not None
            needles = FORBIDDEN_IN_TWEAK if ours else FORBIDDEN_EVERYWHERE
            tail = b""
            with z.open(info_) as f:
                first = True
                while True:
                    chunk = f.read(4 << 20)
                    if not chunk: break
                    if first:
                        first = False
                        if chunk[:4] not in MACHO_MAGICS and not ours and not n.endswith((".plist", ".json", ".strings")): break
                    buf = tail + chunk
                    for s in needles:
                        if s in buf: hits.append("%s contains %s" % (n[len(app):], s.decode()))
                    tail = buf[-longest:]
        hits = sorted(set(hits))
        (ok if not hits else bad)("no SGPremium / SPTPremiumService hook strings in binaries" + ("" if not hits else ": " + "; ".join(hits[:5])))
    finish(a, version)

def finish(a, version):
    if a.report:
        with open(a.report, "w") as f:
            json.dump({"ipa": os.path.basename(a.ipa), "version": version, "passed": not fails, "failures": fails, "checks": notes}, f, indent=2)
    print("\n%s: %d checks passed, %d failed" % ("VALID" if not fails else "INVALID", len(notes), len(fails)))
    sys.exit(1 if fails else 0)

main()
