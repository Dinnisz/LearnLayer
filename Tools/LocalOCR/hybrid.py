"""Formula regions for the hybrid: pix2text-mfd (detects inline/display formulas) + pix2text-mfr
(image → LaTeX), both ONNX on CPU. Writes formulas.json for `localocr hybrid`, plus timings.
  hybrid.py out.json timings.json crop...
Env: MODELS=/tmp/lo/models"""
import sys, os, json, re, time
from PIL import Image
import numpy as np
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
import mfd
from transformers import TrOCRProcessor
from optimum.onnxruntime import ORTModelForVision2Seq
MODELS = os.environ.get("MODELS", "/tmp/lo/models")
proc = TrOCRProcessor.from_pretrained(f"{MODELS}/pix2text-mfr-1.5")
model = ORTModelForVision2Seq.from_pretrained(f"{MODELS}/pix2text-mfr-1.5", provider="CPUExecutionProvider", use_cache=False, use_io_binding=False)

FUNCS = {"sen", "sin", "cos", "tg", "tan", "ln", "log", "lim", "Re", "Im", "exp", "max", "min", "arcsin", "arccos", "arctg"}

def clean_latex(s):
    """pix2text writes every token apart ("s e n", "\\, \\!" spacing); put it back as plain LaTeX."""
    s = s.replace("\\newline", " ").replace("\\vdots", " ")
    s = re.sub(r"\\(?:bf|it|rm|sf|tt)(?![a-zA-Z])", "", s)
    # A brace with an aligned body is how the recogniser writes a piecewise function; the app draws it as cases.
    m = re.search(r"\\left\s*(?:\\lbrace|\\\{|\\lbrace)\s*\\begin\s*\{(?:aligned|array)\}(?:\s*\{[lrc ]*\})?(.*?)\\end\s*\{(?:aligned|array)\}\s*\\right\s*\.", s, re.S)
    if m: s = s[:m.start()] + "\\begin{cases}" + m.group(1) + "\\end{cases}" + s[m.end():]
    s = re.sub(r"(\d)\s*,\s*\\!\s*(\d)", r"\1{,}\2", s)           # decimal comma ("0 , \! 9"): the tight spacing says so
    s = re.sub(r"(\d)\s*\\mathrm\s*\{\s*,\s*\}\s*(\d)", r"\1{,}\2", s)
    s = re.sub(r"\\(?:,|;|!|:|quad|qquad)", " ", s)
    s = re.sub(r"(?<!\\)\\ ", " ", s).replace("~", " ")
    s = re.sub(r"\\(?:scriptsize|small|tiny|large|Large|normalsize|footnotesize|displaystyle|textstyle)(?![a-zA-Z])", "", s)
    def word(m):
        inner = re.sub(r"\s+", "", m.group(2))
        if not inner: return ""
        if inner.isdigit(): return inner
        if inner in ("sen", "tg"): return "\\text{%s}\\," % inner       # the exam's names; the app's \sen is not drawable
        if inner in FUNCS: return "\\%s " % {"tg": "tan"}.get(inner, inner) if inner in {"sin", "cos", "tan", "ln", "log", "lim", "exp", "max", "min"} else "\\operatorname{%s}" % inner
        if inner in ("se", "com", "para", "quando", "caso", "sendo"): return "\\text{%s}\\;" % inner
        if inner in ("e", "ou"): return "\\quad\\text{%s}\\quad " % inner
        if m.group(1) in ("mathrm", "mathsf", "mathtt") and len(inner) <= 2 and inner not in ("se",): return "\\mathrm{%s}" % inner
        return "\\text{%s}\\;" % inner
    s = re.sub(r"\\(mathrm|mathsf|mathtt|operatorname|mbox|textrm|textsf|texttt|text)\s*\{([^{}]*)\}", word, s)
    s = re.sub(r"\\(?:bf|boldmath|mathbf|boldsymbol|mathit|textbf|textit)\s*\{([^{}]*)\}", lambda m: re.sub(r"\s+", "", m.group(1)) if len(m.group(1).replace(" ", "")) <= 2 else m.group(1), s)
    s = re.sub(r"\{\s*\\(?:bf|rm|it)\s+([^{}]*)\}", r"\1", s)
    s = re.sub(r"\\mathbb\s*\{\s*(\w)\s*\}", r"\\mathbb{\1}", s)
    s = re.sub(r"\\(?:big|Big|bigg|Bigg)[lr]?(?![a-zA-Z])", "", s)
    s = re.sub(r"\s+", " ", s).strip()
    s = re.sub(r"\s*([{}^_=+,()\[\]-])\s*", r"\1", s)
    s = re.sub(r"(?<=\d) (?=\d)", "", s)
    s = re.sub(r"(\\[a-zA-Z]+)(?![a-zA-Z]) *(?=[a-zA-Z])", r"\1 ", s)    # a space where a command meets a letter
    s = re.sub(r"\\left\s*\.", "", s); s = s.replace("\\right.", "")
    s = re.sub(r"(?<![\^_])\{\}", "", s)
    s = re.sub(r"\\frac\s*(\d)\s*(\d)(?!\d)", r"\\frac{\1}{\2}", s)
    s = re.sub(r"\s+!", "!", s)
    s = re.sub(r"(\\text\{(?:sen|tg)\})\\,(\^\{[^{}]*\})", r"\1\2\\,", s)
    s = re.sub(r"\\\\ *(?=\\end)", "", s)
    s = re.sub(r"(\\\\)(?=\S)", r"\1 ", s)
    s = re.sub(r"^\^\{([^{}]*)\}$|^_\{([^{}]*)\}$", lambda m: m.group(1) or m.group(2), s)
    s = s.replace("^{'}", "'").replace("^{\\prime}", "'")
    s = s.replace("\\le ", "\\leq ").replace("\\ge ", "\\geq ")
    s = decimals(s)
    return s.strip()

UNIT = re.compile(r"^\s*(?:\\,)?\s*(?:\\mathrm\{)?\s*(?:[kMmnpμµ])?(?:\\Omega|Ω|V|A|F|H|Hz|W|s)(?![a-zA-Z])")

def decimals(s):
    """"0,1" is a decimal when it is in an exponent or is followed by a unit; elsewhere it is a list
    ("-1, 0 e 3", "(5,0,-1)"). The tight "0 , \\! 9" and "\\mathrm{,}" spellings were decimals already."""
    out, last = [], 0
    for m in re.finditer(r"(?<![\d,])(\d+),(\d+)(?![\d,])", s):
        depth, i = 0, m.start()
        # inside the braces of a power?
        j = s.rfind("^{", 0, m.start())
        in_power = j != -1 and s[j:m.start()].count("{") > s[j:m.start()].count("}")
        if in_power or UNIT.match(s[m.end():]):
            out.append(s[last:m.start()]); out.append(m.group(1) + "{,}" + m.group(2)); last = m.end()
    out.append(s[last:])
    return "".join(out)

def recognise(im):
    px = proc(images=im.convert("RGB"), return_tensors="pt").pixel_values
    out = model.generate(px, max_new_tokens=200)
    return proc.batch_decode(out, skip_special_tokens=True)[0]

FIGURES = {}

def in_figure(box, figures, W, H):
    cx, cy = (box[0] + box[2]) / 2 / W, (box[1] + box[3]) / 2 / H
    return any(f[0] <= cx <= f[0] + f[2] and f[1] <= cy <= f[1] + f[3] for f in figures)

LINES = {}

def plain_letter(box, name, W, H):
    """One letter Vision already read in that place ("f", "A"): reading it again buys nothing."""
    x0, y0, x1, y1 = box
    ws = [w for w in LINES.get(name, []) if x0 / W - 0.004 <= (w["box"][0] + w["box"][2] / 2) <= x1 / W + 0.004 and y0 / H - 0.01 <= (w["box"][1] + w["box"][3] / 2) <= y1 / H + 0.01]
    return len(ws) == 1 and re.fullmatch(r"[A-Za-z]", re.sub(r"[.,;:]", "", ws[0]["text"])) is not None and (x1 - x0) / W < 0.05

def beside_figure(box, figures, W, H):
    """A table of values or a mark level with a drawing and to the right of its left edge."""
    for f in figures:
        cx, cy = (box[0] + box[2]) / 2 / W, (box[1] + box[3]) / 2 / H
        if box[0] / W >= f[0] - 0.01 and f[1] - 0.06 <= cy <= f[1] + f[3] + 0.06 and (box[2] - box[0]) / W < 0.4: return True
    return False

def run(path, warm=False):
    im = Image.open(path).convert("RGB"); W, H = im.size
    name = os.path.splitext(os.path.basename(path))[0]
    t0 = time.time(); regions = mfd.detect(im, size=768, conf=0.3); t_det = time.time() - t0
    # Labels inside a drawing belong to it: not worth reading.
    regions = [r for r in regions if not in_figure(r[0], FIGURES.get(name, []), W, H) and not beside_figure(r[0], FIGURES.get(name, []), W, H) and not plain_letter(r[0], name, W, H)]
    out, t_rec = [], 0.0
    for box, cls, conf in regions:
        x0, y0, x1, y1 = box
        pad = max(3, 0.12 * (y1 - y0))
        c = im.crop((max(0, int(x0 - pad)), max(0, int(y0 - pad)), min(W, int(x1 + pad)), min(H, int(y1 + pad))))
        if c.size[0] < 6 or c.size[1] < 6: continue
        t1 = time.time(); raw = recognise(c); dt = time.time() - t1; t_rec += dt
        out.append({"box": [float(x0 / W), float(y0 / H), float((x1 - x0) / W), float((y1 - y0) / H)], "latex": clean_latex(raw), "raw": raw, "display": cls == 1, "conf": float(conf), "seconds": dt})
    return out, t_det, t_rec

if __name__ == "__main__":
    out_path, tim_path, paths = sys.argv[1], sys.argv[2], sys.argv[3:]
    if os.path.exists(os.environ.get("FIGURES_JSON", "")): FIGURES = json.load(open(os.environ["FIGURES_JSON"]))
    if os.path.exists(os.environ.get("LINES_JSON", "")): LINES = json.load(open(os.environ["LINES_JSON"]))
    run(paths[0], warm=True)
    res, tim = {}, {}
    for p in paths:
        name = os.path.splitext(os.path.basename(p))[0]
        r, td, tr = run(p); res[name] = r; tim[name] = {"detect": td, "recognise": tr, "regions": len(r)}
        print(name, len(r), f"det {td*1000:.0f} ms  rec {tr*1000:.0f} ms")
    json.dump(res, open(out_path, "w"), ensure_ascii=False, indent=1); json.dump(tim, open(tim_path, "w"), indent=1)
