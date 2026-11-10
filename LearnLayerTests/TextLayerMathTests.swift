import Foundation
import Testing
@testable import LearnLayer

/// A PDF text layer with maths debris or a figure's labels in it is read from the picture, not shown as it is.
@Suite
struct TextLayerMathTests {
    /// Statements the app showed from the text layer (CDI matrix exponential, PDE system, SD exam circuit).
    @Test(arguments: [
        "0 2 0 (2) (2,5 val.) Para A= ( \\1 0−1 1 0−1 \\ ), determine eAt ... dx 0 dt= Ax ... condição inicial x(1) = ( \\0 1 \\ ).",
        "⌠ | { | ⌡ xux−xuy = u u(x,0) = x2, x>0",
        "X 1 CLK 1J 1K C1 Q1 0 Z Q0 1D 0 C1",
        // teste1a-CDI-1s-2223.pdf Q1(i), whole, then each fault on its own.
        "A= {x∈R : |x−2| (2−x2) ≥0} B= {(−1)n: n∈N } n ... ]−√2,√2[∪{2}",
        "Seja A= (2−x2) e indique o domínio.",
        "Considere B= {(−1)n: n∈N} e indique o supremo.",
        "Considere o conjunto {x∈R : x > 1} e indique o ínfimo.",
        "Mostre que C= ]0,1[∪{2} não é um intervalo.",
        "Mostre que o número √2 é irracional.",
        "Considere B= {1, 2, 3} n e indique o máximo.",
        // TeX fonts with no Unicode map (MAP2 23/24, CDI ficha cap. 3): symbols read as other characters.
        "5) (2.0) Seja A 2 M3fl3 (R) tal que pA () = (2 ) (3 )2. Escreva A1 como combinaÁ„o linear das",
        "6) (3.0) Seja A 2 Mnfln (R) tal que A  R, tr (A2) = tr (A3) e tr (A3) = tr (A4). Mostre que",
        "(d) x3/2ex",
        "6. Calcule f 0(x), sendo a função f definida pela expressão:",
        "1. Esboce o gráfico de uma função contínua f : R ! R tal que f (0) = f (1) = 0",
        "(d) psenh(1/x2)",
        "2. f (x) = x, x 6= 0",
        // The same MAP2 page as Preview's Accessibility (PDFKit) gives it: words glued, no space around «2».
        "5) (2.0)SejaA2M3 3(R)talquepA( )=(2 )(3 )2. EscrevaA 1 comocombinaÁ„olineardas matrizesA2;AeI,ecalculeopolinÛmiocaracterÌsticodeA 1",
        "6)(3.0)SejaA2Mn n(R)talque A R, tr(A2)=tr(A3)",
        "6)(3.0)SejaA2Mn n(R)talque A R, tr(A2)=tr(A3) e tr(A3)=tr(A4). Mostreque\ntrA=carA:\n4",
        // CDI3 2024/25 Q2(b) as Preview gives it: the primes of y'' and y' read as zeros.
        "(b) (7,0 val.) y00 + 2y0 + 10y= tet + 1.",
    ])
    func garbledTextLayerIsSpotted(_ text: String) {
        #expect(TextLayerMath.looksGarbled(text))
    }

    @Test(arguments: [
        "Resolva a equação diferencial y'' + 2y = 0, com y(0) = 1 e y'(0) = 0.",
        "Determine a solução geral da equação y'' + 2y = 0 e indique o seu domínio.",
        "Considere a função f : R \\{0}→R definida por f(x) = 2x + 1.",
        "Qual é a resistência equivalente?\nA) 12 V\nB) 24 V\nC) 36 V",
        // Simple inline maths the line holds intact is shown at once, not re-read.
        "Considere a função f(x) = x + 1 e o conjunto A = {1, 2, 3}.",
        "Calcule o valor de g(2) e de g(3), onde g(t) = 3t − 1.",
        "Seja x ∈ R tal que x > 0 e y = 2x + 1.",
        "SÃO PAULO E LISBOA: a população cresceu 2 % ao ano.",
        "Sabe-se que tg α = 3/4 e que α ∈ ]π, 3π/2[. Determine o valor exato de cos α.",
        "Escreva uma função par(n) que devolva True se o número for par.",
        "Considere a função f, de domínio ℝ, definida por f(x) = x² − 6x + 5.",
        "Seja A ∈ M3×3(R) uma matriz invertível.",
        // Zeros after a capital or in a number are not primes.
        "O circuito começa no estado S00 e passa a S01 com o relógio.",
        "A massa é de 100 kg e o custo de 2000 euros.",
    ])
    func proseWithSimpleMathIsLeftAlone(_ text: String) {
        #expect(!TextLayerMath.looksGarbled(text))
    }
}
