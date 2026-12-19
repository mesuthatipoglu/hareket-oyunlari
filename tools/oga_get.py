"""Fetch audio files + license/author from OpenGameArt content pages.
usage: oga_get.py outdir slug [slug...]   -> outdir/<slug>/<files>, outdir/<slug>/meta.json"""
import json, os, re, sys, urllib.request, html
out = sys.argv[1]
for slug in sys.argv[2:]:
    url = f"https://opengameart.org/content/{slug}"
    try:
        page = urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"}), timeout=30).read().decode("utf-8", "replace")
    except Exception as e:
        print("FAIL", slug, e); continue
    lic = re.findall(r'class="license-name"[^>]*>([^<]+)<', page) or re.findall(r'(CC0|CC-BY[\w\. -]*|OGA-BY[\w\. -]*|GPL[\w\. -]*)', page)[:3]
    author = re.findall(r'field-name-author-submitter.*?<a[^>]*>([^<]+)</a>', page, re.S)
    title = re.findall(r'<h2>([^<]+)</h2>', page)
    files = re.findall(r'href="(https://opengameart.org/sites/default/files/[^"]+\.(?:ogg|mp3|wav|zip|flac))"', page)
    d = os.path.join(out, slug); os.makedirs(d, exist_ok=True)
    got = []
    for f in dict.fromkeys(files):
        fn = os.path.join(d, html.unescape(os.path.basename(f)).replace("%20", " "))
        try:
            urllib.request.urlretrieve(f, fn); got.append(os.path.basename(fn))
        except Exception as e:
            print("  file fail", f, e)
    meta = {"slug": slug, "url": url, "title": html.unescape(title[0]) if title else slug,
            "author": html.unescape(author[0]) if author else "?", "license": sorted(set(lic)), "files": got}
    json.dump(meta, open(os.path.join(d, "meta.json"), "w"), ensure_ascii=False, indent=1)
    print(slug, "|", meta["license"], "|", meta["author"], "|", got)
