#!/usr/bin/env python3
"""content/*.md -> content.js. Stops on any malformed question.
Format: "@ id | name | mock sessions", "## topic | title", then notes ("- " bullet, "! " key point, "| table |"),
"Q stem" (Q* ethics; Qw / Qp accounts in a wills / property context) + "+ right" + four "- wrong" + "> why",
and "R prompt = answer / other answer | why". Options are shuffled in the app."""
import glob, hashlib, html, json, re, sys
SPLIT = {"Enforcement method","Official copies: register","After completion","In unregistered land","Type","Specified activities include","Defective products","Type of right","Aid","Defence","Order","Event","Common intention","Exception","Interest","Property","Stranger's liability","Maintenance (1925 Act, s 31)","Mixed with","VAT on disbursements","Formula","Grounds of opposition (s 30)","VAT on property","Type of term","Clawback","Shareholding","Detention limit","Fraud Act 2006","Psychiatric harm","Attempt (Criminal Attempts Act 1981)","Qualifying trigger","Order where there is a will (NCPR 1987, r 20)","Landlord's remedy","Burglary (s 9)","Main remedy "}
SPLIT -= {"Qualifying trigger"}
def md(t):
    t = html.escape(t, quote=False)
    t = re.sub(r"\*\*\*(.+?)\*\*\*", r"<b><i>\1</i></b>", t)
    t = re.sub(r"\*\*(.+?)\*\*", r"<b>\1</b>", t)
    return re.sub(r"\*(.+?)\*", r"<i>\1</i>", t)
def notes(lines, tid=""):
    out, i = [], 0
    while i < len(lines):
        l = lines[i]
        if l.startswith("|"):
            rows = []
            while i < len(lines) and lines[i].startswith("|"):
                rows.append([c.strip() for c in lines[i].strip()[1:].rstrip("|").split("|")] if not lines[i].strip().endswith("| |") else [c.strip() for c in lines[i].strip()[1:-1].split("|")]); i += 1
            groups = []
            for r in rows:
                head = (r[0] in SPLIT and not (r[0] == "Property" and tid != "trust-constitute")) or (len(r) == 2 and r[0] and not r[1])
                if not groups or (head and len(groups[-1]) > 1): groups.append([r])
                else: groups[-1].append(r)
            for g in groups:
                n = max(map(len, g)); h = g[0]
                if len([c for c in h if c]) == 1 and h[0]: th = f'<th colspan="{n}">{md(h[0])}</th>'
                else: th = "".join(f"<th>{md(c)}</th>" for c in h + [""] * (n - len(h)))
                body = "".join("<tr>" + "".join(f"<td{' colspan=%d' % (n - len(r) + 1) if k == len(r) - 1 and len(r) < n else ''}>{md(c)}</td>" for k, c in enumerate(r)) + "</tr>" for r in g[1:])
                out.append(f'<div class="tw"><table class="c{n}"><thead><tr>{th}</tr></thead><tbody>{body}</tbody></table></div>')
        elif l.startswith("- "):
            it = []
            while i < len(lines) and lines[i].startswith("- "): it.append(f"<li>{md(lines[i][2:])}</li>"); i += 1
            out.append("<ul>" + "".join(it) + "</ul>")
        elif l.startswith("! "): out.append(f'<p class="key">{md(l[2:])}</p>'); i += 1
        else: sys.exit(f"Unknown line: {l}")
    return "".join(out)
subs, ids, bad, longest, nq = [], set(), [], 0, 0
OLD = dict(blp="meetings directors incorp meetings meetings finance insolvency insolvency insolvency insolvency", dr="start respond respond prelim prelim prelim costs interim interim interim enforce", ls="funding funding aml aml insurance", con="terms exclusion formation formation", tort="defences occupiers occupiers nuisance duty", sys="order review rights wales rights state", wills="admin gifts gifts iht admin grant valid", sa="control control control client", land="coown easement nature reg lease", trust="breach benefit trustee trustee", prop="complete complete complete complete title tenure lease complete", crim="homicide parties person theft person", cp="station station first sentence sentence bail sentence ident")
def norm(s):
    s = re.sub(r"[£,.'’\"()*]", "", s.lower()); s = re.sub(r"%", " percent", s).replace("-", " ")
    return " " + re.sub(r"\s+", " ", re.sub(r"\b(the|a|an|of)\b", " ", s)).strip()
def hit(text, kws): return any(norm(k) in norm(text) for k in kws)
def mk(prefix, text):
    k = prefix + "-" + hashlib.sha1(text.encode()).hexdigest()[:6]
    if k in ids: bad.append("duplicate " + text[:60])
    ids.add(k); return k
for f in sorted(glob.glob("content/*.md")) + sorted(glob.glob("more/*.md")):
    more = f.startswith("more"); sub = top = q = w = None; n_old = 0
    for raw in open(f, encoding="utf-8"):
        l = raw.rstrip()
        if not l: continue
        if more and l.startswith("@ "): sub = next(s for s in subs if s["id"] == l[2:].strip())
        elif more and l.startswith("## "): top = next(t for t in sub["topics"] if t["id"] == sub["id"] + "-" + l[3:].strip()); q = None
        elif l.startswith("W "): w = dict(id=mk(sub["id"] + "-w", l[2:]), t=top["id"], q=md(l[2:]), m="", p=[]); sub["rc"].append(w)
        elif w and l.startswith("= "): w["m"] = md(l[2:]); w["_"] = l[2:]
        elif w and l.startswith("* "):
            lab, k = l[2:].rsplit(": ", 1); k = [x.strip() for x in k.split(",")]; w["p"].append([lab, k])
            if not hit(w["_"], k): bad.append(f"model answer misses its own point: {w['q']} / {lab}")
        elif l.startswith("@ "):
            i, n, s = [x.strip() for x in l[2:].split("|")]
            sub = dict(id=i, name=n, ses=[int(x) for x in s.split()], topics=[], rc=[]); subs.append(sub)
        elif l.startswith("## "):
            i, n = [x.strip() for x in l[3:].split("|")]
            top = dict(id=sub["id"] + "-" + i, name=n, _n=[], qs=[]); sub["topics"].append(top); q = None
        elif m := re.match(r"Q([*wp]?) (.+)", l):
            q = dict(id=mk(top["id"], m[2]), s=md(m[2]), o=[], x=""); top["qs"].append(q)
            if m[1] == "*": q["e"] = 1
            if m[1] in ("w", "p"): q["m"] = 3 if m[1] == "w" else 4
        elif l.startswith("R "):
            a, x = l[2:].rsplit(" | ", 1); p, a = a.rsplit(" = ", 1)
            tp = top["id"]
            if not more: tp = sub["id"] + "-" + OLD[sub["id"]].split()[n_old]; n_old += 1
            sub["rc"].append(dict(id=mk(sub["id"] + "-r", p), t=tp, n=int(bool(re.match(r"[£\d]", a.strip()))), q=md(p), a=[y.strip() for y in a.split(" / ")], x=md(x)))
        elif q and l[:2] in ("+ ", "- "):
            if (l[0] == "+") != (not q["o"]): bad.append("option order: " + q["s"][:60])
            q["o"].append(md(l[2:]))
        elif q and l.startswith("> "):
            q["x"] = md(l[2:]); nq += 1
            if len(set(q["o"])) != 5: bad.append(f"{len(q['o'])} options: " + q["s"][:60])
            if len(q["o"][0]) >= max(map(len, q["o"])): longest += 1
            q = None
        else: top["_n"].append(l)
DEFS, used, echo = {}, set(), []
for l in open("more/defs.txt", encoding="utf-8"):
    f = l.rstrip("\n").split("|")
    if len(f) != 4: sys.exit("bad definition line: " + l)
    DEFS[f[0]] = f[1:]
# Terms already covered by a fuller "state the test" item.
DROP = {"land-r-8c8388", "trust-r-eae386", "trust-r-e6bd3a", "trust-r-a56fdc", "crim-r-d4aa49", "crim-r-f9953c", "crim-r-563b29"}
for s in subs:
    for t in s["topics"]:
        t["html"] = notes(t.pop("_n"), t["id"])
        if not t["qs"]: bad.append("no questions: " + t["id"])
        for q in t["qs"]:
            if not q["x"]: bad.append("no explanation: " + q["s"][:60])
    keep = []
    for r in s["rc"]:
        if r["id"] in DROP: used.add(r["id"]); continue
        if d := DEFS.get(r["id"]):
            used.add(r["id"]); pts = [x.rsplit(": ", 1) for x in d[2].split("; ")]
            pts = [[a.strip(), [w.strip() for w in k.split(",")]] for a, k in pts]
            if all(hit(d[0], k) for a, k in pts):  # don't let the term itself earn every point
                pts = [[a, [w for w in k if not hit(d[0], [w])] or k] for a, k in pts]
            for a, k in pts:
                if not hit(d[1], k): bad.append(f"model answer misses its own point: {d[0]} / {a}")
                if hit(d[0], k): echo.append((d[0], a))
            r = dict(id=mk(s["id"] + "-d", d[0]), t=r["t"], q=f"What is the definition of {md(d[0])}?", m=md(d[1]), p=pts)
        elif "p" not in r: r["n"] = 1
        elif r["q"].startswith("Define "): r["q"] = "What is the definition of " + r["q"][7:] + "?"
        keep.append(r)
    s["rc"] = keep
    for r in s["rc"]:
        r.pop("_", None)
        if r["t"] not in {t["id"] for t in s["topics"]}: bad.append("bad topic " + r["t"])
        if "p" in r and (not r["m"] or len(r["p"]) < 1): bad.append("incomplete: " + r["q"])
    for t in s["topics"]:
        if sum(r["t"] == t["id"] for r in s["rc"]) < 3: bad.append("under 3 typed: " + t["id"])
# Typed section = short facts (more/facts.txt: "question? = answer / alt | why | hint") plus the
# original R items in FACT_KEEP and the numbers, all with hints (more/hints.txt). The own-words
# definitions still build and validate above, but are not shipped.
HINTS = dict(l.strip().split(" | ", 1) for l in open("more/hints.txt", encoding="utf-8") if l.strip())
SUBOF = {t["id"]: s for s in subs for t in s["topics"]}
for s in subs:
    s["rc"] = [r for r in s["rc"] if "p" not in r]
    for r in s["rc"]:
        r["n"] = int(bool(re.match(r"[£\d]|over 50", r["a"][0]))); r["h"] = HINTS.pop(r["id"][-6:], "")
        if not r["h"]: bad.append("no hint: " + r["q"])
if HINTS: bad.append(f"unused hints: {HINTS}")
seen = {}
for f in ["more/facts.txt"] + sorted(glob.glob("more/cards-*.txt")):
    for l in open(f, encoding="utf-8"):
        l = l.strip()
        if l.startswith("## "): tid = l[3:]; continue
        if not l: continue
        if l.count(" | ") != 2 or " = " not in l: bad.append(f"bad card in {f}: {l[:80]}"); continue
        qa, x, h = l.split(" | "); p, a = qa.split(" = ", 1); a = [y.strip() for y in a.split(" / ")]
        if f != "more/facts.txt" and (not p.endswith("?") or re.match(r"(Is|Are|Does|Do|Did|Can|Could|Must|Will|Would|Has|Have|Should|May|Was|Were) ", p)): bad.append("not a fact question: " + p)
        SUBOF[tid]["rc"].append(dict(id=mk(SUBOF[tid]["id"] + "-f", p), t=tid, n=int(bool(re.match(r"[£\d]", a[0]))), q=md(p), a=a, x=md(x), h=md(h), _new=f != "more/facts.txt"))
MIN = 20
for s in subs:
    for t in s["topics"]:
        if (k := sum(r["t"] == t["id"] for r in s["rc"])) < MIN: (bad if "-w" not in sys.argv else []).append(f"only {k} flashcards: {t['id']}")
for s in subs:
    for r in s["rc"]:
        new = r.pop("_new", False)
        for y in r["a"]:
            if len(y) > 3 and re.search(r"\b" + re.escape(y.lower()) + r"\b", re.sub("<.*?>", "", r["h"]).lower()): bad.append(f"hint gives the answer: {r['q']} / {y}")
            if new and len(y) > 3 and re.search(r"\b" + re.escape(y.lower()) + r"\b", re.sub("<.*?>", "", r["q"]).lower()): bad.append(f"answer in question: {r['q']} / {y}")
if left := (set(DEFS) | DROP) - used: bad.append(f"unused: {left}")
if "-e" in sys.argv: print(*echo, sep="\n")
if bad: sys.exit("\n".join(bad))
open("content.js", "w", encoding="utf-8").write("window.SQE=[\n" + ",\n".join(json.dumps(s, ensure_ascii=False) for s in subs) + "\n];\n")
print(nq, "questions,", sum(len(s["rc"]) for s in subs), "recall,", sum(len(s["topics"]) for s in subs), "topics; right answer is longest in", f"{longest/nq:.0%}")
for n in range(1, 5): print("session", n, sum(1 for s in subs if n in s["ses"] for t in s["topics"] for q in t["qs"] if q.get("m", n) == n))
rc = [r for s in subs for r in s["rc"]]
print("typed:", sum("p" in r for r in rc), "in own words,", sum("p" not in r and not r["n"] for r in rc), "terms to name,", sum(r.get("n", 0) for r in rc), "numbers and facts; per topic", min(sum(r["t"] == t["id"] for r in rc) for s in subs for t in s["topics"]), "to", max(sum(r["t"] == t["id"] for r in rc) for s in subs for t in s["topics"]))
print("questions per topic", min(len(t["qs"]) for s in subs for t in s["topics"]), "to", max(len(t["qs"]) for s in subs for t in s["topics"]))
print("ethics", sum(q.get("e", 0) for s in subs for t in s["topics"] for q in t["qs"]))
if "-t" in sys.argv:
    for s in subs:
        for t in s["topics"]:
            for tb in re.findall(r"<table.*?</table>", t["html"]):
                print(t["id"], "::", " // ".join(re.sub("<.*?>", "", x)[:34] for x in re.findall(r"<tr>(?:<t[hd][^>]*>)(.*?)</t[hd]>", tb)))
page = open("template.html", encoding="utf-8").read().replace("/*CONTENT*/", open("content.js", encoding="utf-8").read())
open("index.html", "w", encoding="utf-8").write(page)
