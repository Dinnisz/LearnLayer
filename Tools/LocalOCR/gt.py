"""Hand-written ground truth for the local-OCR test set.
Blocks use the app's `question` block format (text with $…$, formula, figure).
`layout.options` maps an option letter to its (row, col) in the exam's own arrangement;
`layout.figures` are tight boxes (x, y, w, h as shares of the crop) of drawings,
`layout.figure_options` marks figure blocks that are options."""

def T(s): return {"type": "text", "text": s}
def F(s): return {"type": "formula", "text": s}
def FIG(box, caption=None): return {"type": "figure", "text": None, "box": box, "caption": caption}

OMEGA = r"\,\mathrm{k}\Omega"
GT = {
 "circ1": dict(file="circ1.jpg", blocks=[
    T("Questão 1 – O circuito da figura, visto dos terminais a e b, é equivalente a uma resistência de valor:"),
    T(r"A. $R_{ba} = 6{,}5\,\mathrm{k}\Omega$"), T(r"B. $R_{ab} = 21/13\,\mathrm{k}\Omega$"),
    T(r"C. $R_{ab} = 3\,\mathrm{k}\Omega$"), T("D. Nenhuma das respostas anteriores"),
    FIG([0.60, 0.30, 0.40, 0.66])],
    layout=dict(options={"A": (0, 0), "B": (1, 0), "C": (2, 0), "D": (3, 0)}, figures=[[0.60, 0.30, 0.40, 0.66]])),
 "circ2": dict(file="circ2.jpg", blocks=[
    T("Questão 2 – Considere o circuito da figura e escolha os parâmetros que caracterizam o seu equivalente de Thévenin, visto dos terminais a-b."),
    T(r"A. $R_{Th} = 1{,}2\,\mathrm{k}\Omega$ e $V_{Th} = 9\,\mathrm{V}$"), T(r"B. $R_{Th} = 2\,\mathrm{k}\Omega$ e $V_{Th} = -3\,\mathrm{V}$"),
    T(r"C. $R_{Th} = 3\,\mathrm{k}\Omega$ e $V_{Th} = 6\,\mathrm{V}$"), T("D. Nenhuma das respostas anteriores"),
    FIG([0.50, 0.32, 0.50, 0.66])],
    layout=dict(options={"A": (0, 0), "B": (1, 0), "C": (2, 0), "D": (3, 0)}, figures=[[0.50, 0.32, 0.50, 0.66]])),
 "circ3": dict(file="circ3.jpg", blocks=[
    T("Questão 3 – Escolha a afirmação verdadeira sabendo que o gerador de tensão foi ligado há muito tempo."),
    T("O circuito está a funcionar em regime estacionário e verifica-se que"),
    T(r"A. $V_5 = 0\,\mathrm{V}$ e $I_5 = 0\,\mathrm{A}$"), T(r"B. $V_5 = 20\,\mathrm{V}$ e $I_5 = 0\,\mathrm{A}$"),
    T(r"C. $V_4 = V_3$ e $I_5 = 0{,}1\,\mathrm{mA}$"), T("D. Nenhuma das respostas anteriores"),
    FIG([0.49, 0.27, 0.51, 0.72])],
    layout=dict(options={"A": (0, 0), "B": (1, 0), "C": (2, 0), "D": (3, 0)}, figures=[[0.49, 0.27, 0.51, 0.72]])),
 "mat14": dict(file="mat14.jpg", blocks=[
    T(r"14. Seja $f$ uma função polinomial de grau cinco, e seja $f'$ a primeira derivada da função $f$."),
    T(r"Na Figura 6, está representada, em referencial o.n. $Oxy$, parte do gráfico da função $f'$."),
    FIG([0.37, 0.12, 0.35, 0.33], "Figura 6"),
    T("Sabe-se que:"),
    T(r"• $-1$, $0$ e $3$ são os zeros da função $f'$;"), T(r"• $f'(x) < 0 \Leftrightarrow -1 < x < 0$;"),
    T(r"• a função $f'$ é monótona no intervalo $[3, +\infty[$."),
    T("Considere as proposições seguintes."),
    T(r"I. A função $f$ admite três extremos."),
    T(r"II. O gráfico da função $f$ tem concavidade voltada para baixo no intervalo $]3, +\infty[$."),
    T("Justifique que as proposições I e II são falsas."),
    T("Na sua resposta, apresente, para cada uma das proposições, uma razão que justifique a sua falsidade.")],
    layout=dict(options={}, figures=[[0.37, 0.12, 0.35, 0.33]])),
 "mat1": dict(file="mat1.png", blocks=[
    T(r"1. Qual é o limite da sucessão de termo geral $u_n = \left(1+\frac{1}{n}\right)^{3n}$ ?"),
    T(r"(A) $e+3$"), T(r"(B) $3e$"), T(r"(C) $e^3$"), T(r"(D) $\frac{e}{3}$")],
    layout=dict(options={"A": (0, 0), "B": (0, 1), "C": (0, 2), "D": (0, 3)}, figures=[])),
 "mat2": dict(file="mat2.png", blocks=[
    T(r"2. Seja $g$ a função, de domínio $]-\infty, \pi]$, definida por"),
    F(r"g(x) = \begin{cases} \frac{\operatorname{sen} x}{1-\sqrt{1-x}} & \text{se } x < 0 \\ 2\operatorname{sen}^2 x - \sqrt{3}\,x + 2 & \text{se } 0 \le x \le \pi \end{cases}"),
    T("Resolva os itens 2.1. e 2.2. sem recorrer à calculadora.")],
    layout=dict(options={}, figures=[])),
 "mat8": dict(file="mat8.png", blocks=[
    T("8. Na Figura 2, estão representados, no plano complexo, os afixos de cinco números complexos."),
    T("Sabe-se que:"),
    T(r"• os pontos $A$ e $C$ pertencem, respetivamente, ao 2.º e ao 3.º quadrantes;"),
    T(r"• o ponto $B$ pertence ao semieixo real negativo;"),
    T(r"• o ponto $D$ pertence ao semieixo imaginário negativo;"),
    T(r"• o ponto $W$ pertence ao 1.º quadrante e é o afixo de um número complexo $w$ tal que $\operatorname{Im}(w) = \operatorname{Re}(w)$."),
    T(r"Qual dos pontos seguintes pode ser o afixo do número complexo $i w^3$ ?"),
    T(r"(A) Ponto $A$"), T(r"(B) Ponto $B$"), T(r"(C) Ponto $C$"), T(r"(D) Ponto $D$"),
    FIG([0.68, 0.12, 0.28, 0.70], "Figura 2")],
    layout=dict(options={"A": (0, 0), "B": (0, 1), "C": (1, 0), "D": (1, 1)}, figures=[[0.68, 0.12, 0.28, 0.70]])),
 "mat9": dict(file="mat9.png", blocks=[
    T("9. Resolva este item sem recorrer à calculadora."),
    T(r"Considere, em $\mathbb{C}$, conjunto dos números complexos, os números $z_1 = 2i^{19}$ e $z_2 = \frac{-3+i}{1+i}$."),
    T(r"Seja $w = -\sqrt{2}\,k e^{i\frac{3\pi}{4}}$, com $k \in \mathbb{R}$."),
    T(r"Determine o valor de $k$ para o qual o afixo de $w$ é equidistante do afixo de $z_1$ e do afixo de $z_2$.")],
    layout=dict(options={}, figures=[])),
 "mat10_1": dict(file="mat10_1.png", blocks=[
    T(r"10.1. Qual das equações seguintes define uma reta perpendicular à reta $DF$ e que passa no ponto $A$?"),
    T(r"(A) $(x, y, z) = (-1, 2, 1) + k(5, 0, -1),\ k \in \mathbb{R}$"),
    T(r"(B) $(x, y, z) = (4, -3, -1) + k(0, 5, 1),\ k \in \mathbb{R}$"),
    T(r"(C) $(x, y, z) = (-6, 2, -2) + k(5, 0, -1),\ k \in \mathbb{R}$"),
    T(r"(D) $(x, y, z) = (4, 8, -2) + k(0, 5, 1),\ k \in \mathbb{R}$")],
    layout=dict(options={"A": (0, 0), "B": (1, 0), "C": (2, 0), "D": (3, 0)}, figures=[])),
 "mat11": dict(file="mat11.png", blocks=[
    T("11. Numa certa região, foi localizado um enxame de gafanhotos."),
    T(r"Admita que o número, $G$, em milhões, de gafanhotos do enxame, $x$ semanas após as zero horas do dia em que este foi localizado, é dado, aproximadamente, por"),
    F(r"G(x) = 0{,}9e^{-0{,}6x}(x+0{,}5)^3,\ \text{com } x \ge 0")],
    layout=dict(options={}, figures=[])),
 "mat12": dict(file="mat12.png", blocks=[
    T(r"12. Considere a função $f$, de domínio $\mathbb{R}$, definida por"),
    F(r"f(x) = 3e^x - 2e^{-x}"),
    T("Resolva os itens 12.1. e 12.2. sem recorrer à calculadora, exceto em eventuais cálculos numéricos."),
    T(r"12.1. Considere, em referencial o.n. $Oxy$, a representação gráfica da função $f$ e o trapézio $[OCAB]$, tais que:"),
    T(r"• o ponto $A$ é o ponto de intersecção do gráfico da função $f$ com a reta de equação $y = 5$;"),
    T(r"• o ponto $B$ pertence ao gráfico da função $f$ e ao eixo $Oy$;"),
    T(r"• o ponto $C$ pertence ao eixo $Ox$ e tem abcissa igual à abcissa do ponto $A$.")],
    layout=dict(options={}, figures=[])),
 "fq82opt": dict(file="fq82opt.png", blocks=[
    T("8.2. Qual dos diagramas seguintes pode representar, na mesma escala, as forças que efetivamente atuam numa das esferas, com movimento uniformemente acelerado, durante a descida no plano inclinado?"),
    FIG([0.10, 0.08, 0.28, 0.41], "(A)"), FIG([0.59, 0.08, 0.35, 0.41], "(B)"),
    FIG([0.10, 0.60, 0.28, 0.40], "(C)"), FIG([0.59, 0.60, 0.35, 0.40], "(D)")],
    layout=dict(options={"A": (0, 0), "B": (0, 1), "C": (1, 0), "D": (1, 1)},
                figures=[[0.10, 0.08, 0.28, 0.41], [0.59, 0.08, 0.35, 0.41], [0.10, 0.60, 0.28, 0.40], [0.59, 0.60, 0.35, 0.40]], figure_options=True)),
}

import re as _re
for _g in GT.values():
    _opts = _g["layout"]["options"]
    for _b in _g["blocks"]:
        _m = _re.match(r"^\s*\(?([A-D])[\.\)]", _b.get("text") or "") or _re.match(r"^\(?([A-D])", _b.get("caption") or "")
        if _m and _m.group(1) in _opts: _b["row"] = _opts[_m.group(1)][0]

# ---- Held-out: crops cut from the 2026 exam after the rules were tuned on the set above ----
GT.update({
 "h_1": dict(file="h_1.png", blocks=[
    T("1. O João comprou oito livros distintos para ler durante as férias, sendo quatro desses livros policiais."),
    T("O João pretende ler os oito livros, um após o outro."),
    T("De quantas maneiras o pode fazer, lendo os quatro policiais seguidos?"),
    T(r"(A) $5 \times 4!$"), T(r"(B) $4! \times 4!$"), T(r"(C) $2 \times 4! \times 4!$"), T(r"(D) $5 \times 4! \times 4!$")],
    layout=dict(options={"A": (0, 0), "B": (1, 0), "C": (2, 0), "D": (3, 0)}, figures=[])),
 "h_2": dict(file="h_2.png", blocks=[
    T(r"2. Seja $f$ a função, de domínio $\mathbb{R}$, definida por"),
    F(r"f(x) = \begin{cases} 4 - e^{3-x}(x+1) - \frac{1}{2}x^2 & \text{se } x \le 3 \\ \frac{e^{x-3}-1}{x^2-9} & \text{se } x > 3 \end{cases}"),
    T("Resolva os itens 2.1., 2.2. e 2.3. sem recorrer à calculadora, exceto em eventuais cálculos numéricos.")],
    layout=dict(options={}, figures=[])),
 "h_23": dict(file="h_23.png", blocks=[
    T(r"2.3. Mostre que existe, pelo menos, um ponto do gráfico da função $f$, de abcissa pertencente ao intervalo $]-1, 0[$, cuja ordenada é simétrica da abcissa.")],
    layout=dict(options={}, figures=[])),
 "h_5": dict(file="h_5.png", blocks=[
    T("5.(AE2018) Qual das expressões seguintes é termo geral de uma sucessão monótona decrescente?"),
    T(r"(A) $n^2 - 4n$"), T(r"(B) $2n + 3$"), T(r"(C) $\left(\frac{3}{2}\right)^n$"), T(r"(D) $\left(\frac{2}{3}\right)^n$")],
    layout=dict(options={"A": (0, 0), "B": (0, 1), "C": (0, 2), "D": (0, 3)}, figures=[])),
 "h_6": dict(file="h_6.png", blocks=[
    T("6. A Margarida tem cinco pares de sapatos. Cada par de sapatos tem uma cor diferente: azul, branco, cinzento, vermelho e preto."),
    T("Para guardar os sapatos, a Margarida dispõe de uma sapateira com dez compartimentos iguais, identificados com as letras de A a J, como se ilustra na Figura 3."),
    T("Admita que a Margarida vai guardar, aleatoriamente, os cinco pares de sapatos na sapateira, um par de sapatos da mesma cor por compartimento."),
    T("Determine a probabilidade de o par de sapatos brancos e o par de sapatos pretos ficarem em compartimentos adjacentes*."),
    T("Apresente o resultado na forma de fração irredutível."),
    FIG([0.86, 0.03, 0.14, 0.96], "Figura 3")],
    layout=dict(options={}, figures=[[0.86, 0.03, 0.14, 0.96]])),
 "h_9a": dict(file="h_9a.png", blocks=[
    T(r"9.(AE2018) Mostre que, para qualquer $x \in \mathbb{R}$, a igualdade seguinte é verdadeira."),
    F(r"1 - \left(\operatorname{sen}\left(\frac{\pi}{2} + x\right) - \operatorname{sen} x\right)^2 = \operatorname{sen}(2x)")],
    layout=dict(options={}, figures=[])),
 "h_9b": dict(file="h_9b.png", blocks=[
    T(r"9.(AE2023) Considere a função $f$, de domínio $]0, +\infty[$, definida por"),
    F(r"f(x) = x^4 \ln x - 1"),
    T(r"A função $f$ é contínua e tem exatamente um zero no intervalo $]1, 2[$."),
    T(r"Determine, utilizando o método da bissecção, uma aproximação desse zero, com um erro inferior a $0{,}1$."),
    T("Se, nos cálculos intermédios, proceder a arredondamentos, conserve, pelo menos, três casas decimais.")],
    layout=dict(options={}, figures=[])),
})
for _k, _g in GT.items():
    _opts = _g["layout"]["options"]
    for _b in _g["blocks"]:
        _m = _re.match(r"^\s*\(?([A-D])[\.\)]", _b.get("text") or "") or _re.match(r"^\(?([A-D])", _b.get("caption") or "")
        if _m and _m.group(1) in _opts: _b["row"] = _opts[_m.group(1)][0]
