import re
PT=[('arcsin','arcsen'),('arctan','arctg'),('sinh','senh'),('sin','sen'),('tan','tg'),('cot','cotg')]
FUN='sen|arcsen|tg|arctg|cotg|senh|sin|cos|tan|cot|arcsin|arccos|arctan|sinh|cosh|tanh|ln|log|exp|lim|max|min|sgn'
STD='sin|cos|tan|cot|arcsin|arccos|arctan|sinh|cosh|tanh|ln|log|exp|lim|max|min'
def _group(s,i):
    # s[i]=='{' -> index after matching '}'
    d=0
    for j in range(i,len(s)):
        if s[j]=='{': d+=1
        elif s[j]=='}':
            d-=1
            if d==0: return j+1
    return len(s)
def clean(s, page_text=None):
    s=s.strip()
    s=re.sub(r'^\\\[|\\\]$','',s).strip(); s=re.sub(r'^\$+|\$+$','',s).strip()
    s=re.sub(r'^\\begin\{(aligned|gathered)\}(.*?)(\\\\\s*)?\\end\{\1\}$',r'\2',s,flags=re.S).strip()
    s=re.sub(r'^\{(.*)\}\s*(\\\\)?$',lambda m:m.group(1) if _group(s,0)==len(s.rstrip('\\ ').rstrip()) else m.group(0),s,flags=re.S).strip()
    # join spaced letters inside \operatorname / \mathrm / \text / \sf
    s=re.sub(r'\\(operatorname\*?|mathrm|text|mathsf)\s*\{([^{}]*)\}',lambda m:'\\'+m.group(1).rstrip('*')+'{'+re.sub(r'(?<=[A-Za-zÀ-ÿ])\s+(?=[A-Za-zÀ-ÿ])','',m.group(2)).replace('~',' ').strip()+('' if m.group(1).startswith('op') else (' ' if m.group(2).rstrip().endswith('~') else ''))+'}',s)
    s=re.sub(r'\{\s*\\sf\s+([^{}]*)\}',lambda m:'\\text{'+re.sub(r'\s+','',m.group(1))+'}',s)
    s=re.sub(r'\{\\sf\s*([^{}]*)\}',r'\\text{\1}',s); s=re.sub(r'\\mathsf\{',r'\\text{',s)
    s=re.sub(r'\\(boldsymbol|mathbf|bf)\s*\{([^{}]*)\}',r'\2',s)
    s=re.sub(r'\\phantom\s*\{[^{}]*\}','',s)
    # \mathrm{word} -> function or text
    s=re.sub(r'\\(mathrm|text)\{\s*('+FUN+r')\s*\}',r'\\operatorname{\2}',s)
    s=re.sub(r'\\mathrm\{',r'\\text{',s)
    s=re.sub(r'\\text\{\s*\}','',s)
    # \underset{X}{\lim} -> \lim_{X}
    s=re.sub(r'\\underset\s*\{([^{}]*)\}\s*\{\s*\\(lim|max|min|sup|inf)\s*\}',r'\\\2_{\1}',s)
    # primes
    s=re.sub(r'\^\s*\{\s*((?:\\prime\s*)+)\}',lambda m:"'"*m.group(1).count('prime'),s)
    s=re.sub(r'\^\s*\\prime',"'",s)
    # piecewise: \left\{ \begin{aligned|array}..\end{..} \right.  -> cases
    def tocases(m):
        body=m.group(3); rows=re.split(r'\\\\',body); out=[]
        for r in rows:
            cells=[c.strip() for c in r.split('&')]
            cells=[re.sub(r'^\{\s*(\{\s*\})?\s*(.*?)\s*\}$',r'\2',c,flags=re.S) for c in cells]
            cells=[c for c in cells if c and c!='{}']
            if not cells: continue
            # merge: value cells before the one starting with \text{se}
            k=next((i for i,c in enumerate(cells) if c.startswith('\\text{se')),len(cells))
            left=' '.join(cells[:k]); right=' '.join(cells[k:])
            out.append(left+(' & '+right if right else ''))
        return '\\begin{cases}'+' \\\\ '.join(out)+'\\end{cases}'
    s=re.sub(r'\\left\\\{\s*\\begin\{(aligned|array)\}(\s*\{[lcr\s]*\})?(.*?)\\end\{\1\}\s*\\right\.',tocases,s,flags=re.S)
    s=re.sub(r'\\begin\{(cases)\}(.*?)\\end\{cases\}',lambda m:tocases(type('M',(),{'group':lambda self,i:{3:m.group(2)}[i]})()),s,flags=re.S)
    s=re.sub(r'\{\s*\\left\\\{\s*\\begin\{cases\}',r'\\begin{cases}',s)
    s=re.sub(r'\\displaystyle\s*','',s); s=s.replace('\\dfrac','\\frac').replace('\\cfrac','\\frac')
    s=re.sub(r'\\operatorname\{('+STD+r')\}',r'\\\1',s)
    s=re.sub(r'\\underset\s*\{([^{}]*)\}\s*\{\s*\\(lim|max|min|sup|inf)\s*\}',r'\\\2_{\1}',s)
    # an item's label the crop took in front of the formula (\text{( q )} \, \, ...): the line's, not the formula's
    u=re.sub(r'^\s*\\(?:text|mathrm)\s*\{\s*\(?\s*(?:[a-z]|[ivx]{1,4})\s*\)\s*\}(?:\s*(?:\\[,;:! ]|\\q?quad|~))*\s*','',s)
    if u.strip(): s=u
    s=re.sub(r'^\s*[:;]\s*','',s)
    s=re.sub(r'(\\\\\s*)+$','',s).strip()
    # pt names: only where the page prints the pt form (or no page text: default pt for sin/tg family)
    for en,pt in PT:
        use = page_text is None or (re.search(r'(?<![a-z])'+pt+r'(?![a-z])',page_text) and not re.search(r'(?<![a-z])'+en+r'(?![a-z])',page_text))
        if use: s=re.sub(r'\\(?:operatorname\{)?'+en+r'(?:\})?(?![A-Za-z])',r'\\operatorname{'+pt+'}',s)
    return s.strip()
def canon(s):
    s=re.sub(r'\\(left|right|big|Big|bigg|Bigg)(?![a-z])','',s)
    s=re.sub(r'\\[,;:!]|\\quad|\\qquad|~|\\ ', '', s)
    s=re.sub(r'\\(operatorname|text|mathrm)\{([^}]*)\}',lambda m:m.group(2).replace(' ',''),s)
    s=re.sub(r'\\(sen|arcsen|tg|arctg|cotg|senh)(?![a-z])',r'\1',s)
    s=re.sub(r'\\('+STD+r')(?![a-z])',r'\1',s)
    s=s.replace('\\leq','\\le').replace('\\geq','\\ge').replace('\\neq','\\ne').replace('\\mathrm{e}','e')
    s=re.sub(r'\s+','',s); s=s.replace('{','').replace('}','')
    s=re.sub(r'[.,;]$','',s)
    return s
