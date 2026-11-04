"""Scores transcriptions against gt.py. Usage: score.py results.json [--detail]
results.json: {crop: {"blocks": [...], "seconds": float}} (app block format; optional `row`)."""
import json, re, sys, difflib
from gt import GT

SYM = [(r"\\Omega", "Ω"), (r"\\pi", "π"), (r"\\leq?|\\le\b", "≤"), (r"\\geq?|\\ge\b", "≥"), (r"\\infty", "∞"), (r"\\in\b", "∈"),
       (r"\\mathbb\{R\}", "ℝ"), (r"\\mathbb\{C\}", "ℂ"), (r"\\sqrt", "√"), (r"\\cdot", "·"), (r"\\times", "×"),
       (r"\\Leftrightarrow|\\iff", "⇔"), (r"\\Rightarrow", "⇒"), (r"\\lbrack|\\rbrack", "")]

def flat(s, keep_structure=False):
    """Markup-free comparison form. keep_structure keeps ^ _ and fraction slashes."""
    s = s.replace("$", "")
    s = re.sub(r"\\(?:left|right|big|Big|,|;|!|:|quad|qquad|displaystyle|mathbf|mathrm|mathit|mathsf|boldsymbol|bf|rm|operatorname|text|textbf|mbox|mathtt)\b ?", "", s)
    s = re.sub(r"\\[,;!: ]", "", s)
    for a, b in SYM: s = re.sub(a, b, s)
    s = re.sub(r"\\d?frac\s*\{([^{}]*)\}\s*\{([^{}]*)\}", r"(\1)/(\2)", s)
    s = s.replace("{,}", ",").replace("−", "-").replace("–", "-").replace("’", "'").replace("′", "'")
    s = re.sub(r"\\[a-zA-Z]+", "", s)
    if not keep_structure:
        s = s.replace("_", "").replace("^", "")
    # Unicode sub/superscripts → plain (unless structure kept, then to ^/_)
    sub = dict(zip("₀₁₂₃₄₅₆₇₈₉ₐₑₕᵢⱼₖₗₘₙₒₚᵣₛₜᵤᵥₓ", "0123456789aehijklmnoprstuvx"))
    sup = dict(zip("⁰¹²³⁴⁵⁶⁷⁸⁹ⁿ", "0123456789n"))
    s = "".join((("_" + sub[c]) if keep_structure else sub[c]) if c in sub else (("^" + sup[c]) if keep_structure else sup[c]) if c in sup else c for c in s)
    s = re.sub(r"[{}\s]", "", s)
    s = s.replace("^(", "^").replace("(", "(")
    return s

def sim(a, b):
    if not a and not b: return 1.0
    return difflib.SequenceMatcher(None, a, b, autojunk=False).ratio()

def partial(pat, text):
    if not pat: return 1.0
    if pat in text: return 1.0
    n = len(pat); best = 0.0
    sm = difflib.SequenceMatcher(None, autojunk=False); sm.set_seq2(pat)
    for i in range(0, max(1, len(text) - n + 1 + 3)):
        for w in (n - 2, n, n + 2):
            if w <= 0: continue
            seg = text[i:i + w]
            if not seg: continue
            sm.set_seq1(seg); best = max(best, sm.ratio())
            if best >= 0.999: return best
    return best

def cer(ref, hyp):
    # character error rate via Levenshtein
    prev = list(range(len(hyp) + 1))
    for i, c in enumerate(ref, 1):
        cur = [i]
        for j, d in enumerate(hyp, 1):
            cur.append(min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (c != d)))
        prev = cur
    return prev[-1] / max(1, len(ref))

def math_segments(blocks):
    out = []
    for b in blocks:
        t = b.get("text") or ""
        if b["type"] == "formula": out.append(t)
        elif b["type"] == "text": out += re.findall(r"\$([^$]+)\$", t)
    return out

def prose(blocks):
    parts = []
    for b in blocks:
        if b["type"] == "text": parts.append(re.sub(r"\$[^$]+\$", " ", b.get("text") or ""))
    return " ".join(parts)

def all_text(blocks):
    return " ".join((b.get("text") or "") for b in blocks if b["type"] != "figure")

def numbers(s):
    s = re.sub(r"\s*,\s*", ",", s)
    return re.findall(r"\d+(?:[.,]\d+)?", re.sub(r"\\[a-zA-Z]+", " ", s.replace("{,}", ",")))

def words(s): return [w for w in re.findall(r"[A-Za-zÀ-ÿ]{3,}", s)]

def iou(a, b):
    ax2, ay2, bx2, by2 = a[0] + a[2], a[1] + a[3], b[0] + b[2], b[1] + b[3]
    iw = max(0, min(ax2, bx2) - max(a[0], b[0])); ih = max(0, min(ay2, by2) - max(a[1], b[1]))
    i = iw * ih; u = a[2] * a[3] + b[2] * b[3] - i
    return i / u if u > 0 else 0

LABEL = re.compile(r"^\s*\(?([A-D])[\.\)]")

def layout_score(g, blocks):
    L = g["layout"]; parts = {}
    gt_opts = L["options"]
    if gt_opts:
        found = {}
        rows = {}
        seq = []
        for b in blocks:
            if b["type"] == "text":
                m = LABEL.match(b.get("text") or "")
                if m and m.group(1) not in found:
                    found[m.group(1)] = b; seq.append(m.group(1))
            elif b["type"] == "figure" and re.match(r"^\(?([A-D])", b.get("caption") or ""):
                l = re.match(r"^\(?([A-D])", b["caption"]).group(1)
                if l not in found: found[l] = b; seq.append(l)
        parts["option_letters"] = sum(1 for l in gt_opts if l in found) / len(gt_opts)
        # in order and one per letter
        parts["option_order"] = 1.0 if [l for l in seq if l in gt_opts] == sorted(gt_opts) else 0.0
        # grid: emitted `row` ids define rows; fall back to one row per block.
        ok = 0
        rowid = {l: (found[l].get("row") if found[l].get("row") is not None else ("solo", id(found[l]))) for l in found}
        for a in gt_opts:
            for b2 in gt_opts:
                if a < b2 and a in found and b2 in found:
                    gsame = gt_opts[a][0] == gt_opts[b2][0]
                    osame = rowid[a] == rowid[b2]
                    ok += (gsame == osame)
        pairs = sum(1 for a in gt_opts for b2 in gt_opts if a < b2)
        parts["option_grid"] = ok / pairs if pairs else 1.0
        # each option intact: a text option must contain its own content (not merged with another option)
        merged = sum(1 for l in found if found[l]["type"] == "text" and len(LABEL.findall(found[l].get("text") or "")) + len(re.findall(r"\s\(?[B-D][\.\)]\s", found[l].get("text") or "")) > 1)
        parts["option_intact"] = 1.0 - merged / max(1, len(found))
    gf = L["figures"]
    if gf:
        of = [b["box"] for b in blocks if b["type"] == "figure" and b.get("box") and len(b["box"]) == 4]
        used = set(); ious = []
        for g_box in gf:
            best, bi = 0, None
            for i, o in enumerate(of):
                if i in used: continue
                v = iou(g_box, o)
                if v > best: best, bi = v, i
            if bi is not None: used.add(bi)
            ious.append(best)
        hit = sum(1 for v in ious if v >= 0.5)
        prec = hit / max(1, len(of))
        rec = hit / len(gf)
        parts["figure_f1"] = 2 * prec * rec / (prec + rec) if prec + rec else 0.0
        parts["figure_iou"] = sum(ious) / len(ious)
    val = sum(parts.values()) / len(parts) if parts else None
    return val, parts

FAILS = "--fails" in sys.argv

def score(crop, res):
    g = GT[crop]; gb = g["blocks"]; ob = res["blocks"]
    gflat = flat(all_text(gb)); oflat = flat(all_text(ob))
    s = {}
    s["cer"] = cer(gflat, oflat)
    gw = set(words(prose(gb))); ow = set(words(all_text(ob)))
    s["word_recall"] = len(gw & ow) / max(1, len(gw))
    acc = {w for w in gw if re.search(r"[À-ÿ]", w)}
    s["accent_recall"] = len(acc & ow) / len(acc) if acc else None
    gn = numbers(all_text(gb)); on = numbers(all_text(ob))
    from collections import Counter
    cg, co = Counter(gn), Counter(on)
    inter = sum((cg & co).values())
    s["num_recall"] = inter / max(1, len(gn)); s["num_prec"] = inter / max(1, len(on))
    # formulas
    gm = math_segments(gb)
    omath = math_segments(ob)
    oflatfull = flat(all_text(ob))
    ostruct_all = [flat(m, True) for m in omath]
    content_ok = struct_ok = 0
    for m in gm:
        fm = flat(m)
        if len(fm) <= 1: continue
        if partial(fm, oflatfull) >= 0.88: content_ok += 1
    gm_n = sum(1 for m in gm if len(flat(m)) > 1)
    sflat = lambda x: flat(x, True).replace("^'", "'").replace("^′", "'")
    ostruct_all = [sflat(m) for m in omath]
    for m in gm:
        fm = sflat(m)
        if len(flat(m)) <= 1: continue
        # A formula with no structure (letters, digits, signs) may be plain text; one with a power,
        # subscript, fraction, root or environment must be typeset.
        has_structure = bool(re.search(r"[\^_]|\\(?:frac|sqrt|begin|left)", m))
        if not has_structure:
            if partial(flat(m), oflatfull) >= 0.88: struct_ok += 1
            continue
        if any(partial(fm, o) >= 0.88 for o in ostruct_all): struct_ok += 1
        elif FAILS: print(f"   [{crop}] struct miss: GT {fm!r}  best out {max(ostruct_all, key=lambda o: sim(fm, o), default='')!r}")
    s["formulas"] = gm_n; s["formulas_content_ok"] = content_ok; s["formulas_struct_ok"] = struct_ok
    lay, parts = layout_score(g, ob)
    s["layout"] = lay; s["layout_parts"] = parts
    s["seconds"] = res.get("seconds")
    return s

def avg(xs):
    xs = [x for x in xs if x is not None]
    return sum(xs) / len(xs) if xs else None

if __name__ == "__main__":
    data = json.load(open(sys.argv[1])); detail = "--detail" in sys.argv
    rows = {c: score(c, data[c]) for c in GT if c in data}
    print(f"{'crop':9s} {'CER':>5s} {'word':>5s} {'acc':>5s} {'numR':>5s} {'numP':>5s} {'fmlC':>6s} {'fmlS':>6s} {'layout':>6s} {'sec':>5s}")
    for c, s in rows.items():
        f = lambda v: "  -  " if v is None else f"{v:5.2f}"
        print(f"{c:9s} {f(s['cer'])} {f(s['word_recall'])} {f(s['accent_recall'])} {f(s['num_recall'])} {f(s['num_prec'])} {s['formulas_content_ok']:>2d}/{s['formulas']:<2d}  {s['formulas_struct_ok']:>2d}/{s['formulas']:<2d} {f(s['layout'])} {f(s['seconds'])}")
        if detail and s["layout_parts"]: print("          ", {k: round(v, 2) for k, v in s["layout_parts"].items()})
    for label, keys in (("TUNING", [c for c in rows if not c.startswith("h_")]), ("HELD-OUT", [c for c in rows if c.startswith("h_")])):
        sub = {c: rows[c] for c in keys}
        if not sub: continue
        tf = sum(s["formulas"] for s in sub.values())
        f2 = lambda v: "  -  " if v is None else f"{v:5.2f}"
        print(f"{label:9s} {f2(avg([s['cer'] for s in sub.values()]))} {f2(avg([s['word_recall'] for s in sub.values()]))} {f2(avg([s['accent_recall'] for s in sub.values()]))} "
              f"{f2(avg([s['num_recall'] for s in sub.values()]))} {f2(avg([s['num_prec'] for s in sub.values()]))} {sum(s['formulas_content_ok'] for s in sub.values()):>2d}/{tf:<2d}  {sum(s['formulas_struct_ok'] for s in sub.values()):>2d}/{tf:<2d} {f2(avg([s['layout'] for s in sub.values()]))} {f2(avg([s['seconds'] for s in sub.values()]))}")
    tf = sum(s["formulas"] for s in rows.values())
    print(f"{'TOTAL':9s} {avg([s['cer'] for s in rows.values()]):5.2f} {avg([s['word_recall'] for s in rows.values()]):5.2f} {avg([s['accent_recall'] for s in rows.values()]):5.2f} "
          f"{avg([s['num_recall'] for s in rows.values()]):5.2f} {avg([s['num_prec'] for s in rows.values()]):5.2f} {sum(s['formulas_content_ok'] for s in rows.values()):>2d}/{tf:<2d}  {sum(s['formulas_struct_ok'] for s in rows.values()):>2d}/{tf:<2d} {avg([s['layout'] for s in rows.values()]):5.2f} {avg([s['seconds'] for s in rows.values()]):5.2f}")
