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
    ])
    func garbledTextLayerIsSpotted(_ text: String) {
        #expect(TextLayerMath.looksGarbled(text))
    }

    @Test(arguments: [
        "Resolva a equação diferencial y'' + 2y = 0, com y(0) = 1 e y'(0) = 0.",
        "Determine a solução geral da equação y'' + 2y = 0 e indique o seu domínio.",
        "Considere a função f : R \\{0}→R definida por f(x) = 2x + 1.",
        "Qual é a resistência equivalente?\nA) 12 V\nB) 24 V\nC) 36 V",
    ])
    func proseWithSimpleMathIsLeftAlone(_ text: String) {
        #expect(!TextLayerMath.looksGarbled(text))
    }
}
