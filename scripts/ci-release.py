#!/usr/bin/env python3
"""GitHub Release helper for the CircleCI deploy/rollback jobs (stdlib only; token from $GITHUB_TOKEN).

  ci-release.py preflight [--tag T]        token works, can push to the repo, (with --tag) tag is unused
  ci-release.py create --tag T --ipa F --commit SHA [--build-url U]
                                           DRAFT + prerelease, IPA attached, marked [CURRENT]
  ci-release.py verify --tag T             release exists and has a non-empty, fully uploaded .ipa asset
  ci-release.py download --tag T --out D   download that .ipa into D
  ci-release.py set-current --tag T        put the [CURRENT] marker on T's release name (and off the others)

Releases are always drafts: this repo is public and the IPA contains Spotify's app, so it must never become
a public download. GitHub cannot mark a draft "latest", so "current" is a [CURRENT] prefix on the name.
The token is never printed.
"""
import argparse, http.client, json, os, sys, urllib.error, urllib.parse, urllib.request

REPO = os.environ.get("GITHUB_REPOSITORY_SLUG", "dmanase2030/flytify")
API = "https://api.github.com"
CURRENT = "[CURRENT] "

def die(msg):
    print("error: " + msg, file=sys.stderr); sys.exit(1)

def token():
    t = os.environ.get("GITHUB_TOKEN", "").strip()
    if not t: die("GITHUB_TOKEN is not set (CircleCI Project Settings > Environment Variables)")
    return t

def hdrs(extra=None):
    h = {"Authorization": "Bearer " + token(), "Accept": "application/vnd.github+json",
         "X-GitHub-Api-Version": "2022-11-28", "User-Agent": "flytify-circleci"}
    h.update(extra or {}); return h

def api(method, path, body=None):
    req = urllib.request.Request(API + path if path.startswith("/") else path, method=method, headers=hdrs(),
                                 data=json.dumps(body).encode() if body is not None else None)
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            raw = r.read(); return json.loads(raw) if raw else None
    except urllib.error.HTTPError as e:
        detail = ""
        try: detail = json.loads(e.read()).get("message", "")
        except Exception: pass
        hint = " (GITHUB_TOKEN is invalid, expired or lacks access)" if e.code in (401, 403, 404) else ""
        die("GitHub API %s %s -> HTTP %s %s%s" % (method, path.split("?")[0], e.code, detail, hint))

def releases():
    out, page = [], 1
    while True:
        batch = api("GET", "/repos/%s/releases?per_page=100&page=%d" % (REPO, page))
        out += batch
        if len(batch) < 100: return out
        page += 1

def find(tag):
    hit = [r for r in releases() if r["tag_name"] == tag]
    if not hit: die("no release with tag %s on %s (drafts included)" % (tag, REPO))
    return hit[0]

def ipa_asset(rel):
    a = [x for x in rel["assets"] if x["name"].endswith(".ipa")]
    if not a: die("release %s has no .ipa asset" % rel["tag_name"])
    a = a[0]
    if a["state"] != "uploaded" or a["size"] <= 0: die("asset %s is not fully uploaded (state %s, %s bytes)" % (a["name"], a["state"], a["size"]))
    return a

def cmd_preflight(a):
    repo = api("GET", "/repos/" + REPO)
    if not repo.get("permissions", {}).get("push"): die("token cannot push to %s; it needs Contents: read and write" % REPO)
    print("token ok for %s (%s repo)" % (REPO, "private" if repo["private"] else "PUBLIC, so releases are kept as drafts"))
    if a.tag and any(r["tag_name"] == a.tag for r in releases()): die("release %s already exists" % a.tag)

def upload(rel, path):
    name = os.path.basename(path); size = os.path.getsize(path)
    c = http.client.HTTPSConnection("uploads.github.com", timeout=900)
    c.putrequest("POST", "/repos/%s/releases/%d/assets?name=%s" % (REPO, rel["id"], urllib.parse.quote(name)))
    for k, v in hdrs({"Content-Type": "application/octet-stream", "Content-Length": str(size)}).items(): c.putheader(k, v)
    c.endheaders()
    with open(path, "rb") as f:
        while True:
            b = f.read(1 << 20)
            if not b: break
            c.send(b)
    r = c.getresponse(); body = r.read()
    if r.status not in (200, 201): raise RuntimeError("upload failed: HTTP %s %s" % (r.status, body[:200].decode("utf-8", "replace")))
    asset = json.loads(body)
    if asset["size"] != size: raise RuntimeError("uploaded %s bytes but the file is %s" % (asset["size"], size))
    return asset

def cmd_create(a):
    ver = os.path.basename(a.ipa)[:-len(".ipa")]
    for prefix in ("flytify-", "vitrine-"):
        if ver.startswith(prefix): ver = ver[len(prefix):]; break
    body = ("Flytify %s, built by CircleCI from %s.\n\n"
            "**Personal sideloading build.** The IPA contains Spotify's app (from a decrypted IPA supplied by the owner) "
            "with the Flytify tweak injected. It is a DRAFT on purpose: do not publish it or share the file; build your own "
            "from your own Spotify IPA instead (see docs/ci.md).\n\n"
            "Passed release validation (scripts/validate-ipa.py)." % (ver, a.commit[:7]))
    if a.build_url: body += "\n\nBuild: " + a.build_url
    rel = api("POST", "/repos/%s/releases" % REPO, {"tag_name": a.tag, "target_commitish": a.commit, "name": "Flytify %s (%s)" % (ver, a.tag),
                                                    "body": body, "draft": True, "prerelease": True})
    try:
        print("uploading %s (%.1f MB) to draft %s" % (os.path.basename(a.ipa), os.path.getsize(a.ipa) / 1048576, a.tag))
        upload(rel, a.ipa)
    except Exception as e:
        api("DELETE", "/repos/%s/releases/%d" % (REPO, rel["id"]))  # leave no half-made release
        die("%s (draft removed)" % e)
    set_current(a.tag)
    print("draft prerelease ready: " + rel["html_url"])

def set_current(tag):
    found = False
    for r in releases():
        name = r["name"] or ""
        want = (CURRENT + name.replace(CURRENT, "")) if r["tag_name"] == tag else name.replace(CURRENT, "")
        found |= r["tag_name"] == tag
        if want != name: api("PATCH", "/repos/%s/releases/%d" % (REPO, r["id"]), {"name": want})
    if not found: die("no release with tag " + tag)
    print("current release is now " + tag)

def cmd_verify(a):
    rel = find(a.tag); x = ipa_asset(rel)
    print("release %s ok: %s, %.1f MB, draft=%s prerelease=%s" % (a.tag, x["name"], x["size"] / 1048576, rel["draft"], rel["prerelease"]))

class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *a, **k): return None

def cmd_download(a):
    x = ipa_asset(find(a.tag)); os.makedirs(a.out, exist_ok=True); dest = os.path.join(a.out, x["name"])
    req = urllib.request.Request("%s/repos/%s/releases/assets/%d" % (API, REPO, x["id"]), headers=hdrs({"Accept": "application/octet-stream"}))
    opener = urllib.request.build_opener(NoRedirect)
    try: r = opener.open(req, timeout=60)
    except urllib.error.HTTPError as e:
        if e.code not in (301, 302, 303, 307): die("download -> HTTP %s" % e.code)
        r = urllib.request.urlopen(urllib.request.Request(e.headers["Location"], headers={"User-Agent": "flytify-circleci"}), timeout=900)  # no auth header on the storage host
    with r, open(dest, "wb") as f:
        while True:
            b = r.read(1 << 20)
            if not b: break
            f.write(b)
    if os.path.getsize(dest) != x["size"]: die("downloaded %d bytes, expected %d" % (os.path.getsize(dest), x["size"]))
    print("downloaded " + dest)

def main():
    p = argparse.ArgumentParser(); s = p.add_subparsers(dest="cmd", required=True)
    for n in ("preflight", "create", "verify", "download", "set-current"):
        q = s.add_parser(n); q.add_argument("--tag", required=n != "preflight")
        if n == "create":
            q.add_argument("--ipa", required=True); q.add_argument("--commit", required=True); q.add_argument("--build-url", default="")
        if n == "download": q.add_argument("--out", required=True)
    a = p.parse_args()
    {"preflight": cmd_preflight, "create": cmd_create, "verify": cmd_verify, "download": cmd_download,
     "set-current": lambda a: set_current(a.tag)}[a.cmd](a)

if __name__ == "__main__":
    main()
