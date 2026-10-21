//
//  CodeHighlightingTests.swift
//  LearnLayerTests
//

import Foundation
import Testing
@testable import LearnLayer

/// The coloured runs of a program, spaces left out: what the eye sees.
private func coloured(_ code: String, _ language: CodeLanguage) -> [CodeToken] {
    CodeTokenizer.tokens(code, language: language).filter { $0.kind != .plain }
}

private func token(_ kind: CodeToken.Kind, _ text: String) -> CodeToken {
    CodeToken(kind: kind, text: text)
}

private func codeBlocks(_ text: String) -> [CodeBlock] {
    CodeText.segments(text).compactMap { segment in
        if case .code(let block) = segment { return block }
        return nil
    }
}

/// Keywords, strings, numbers, comments, types and functions, per language,
/// the way VS Code tells them apart.
@Suite struct CodeTokenizerTests {
    @Test func pythonFunctionWithACommentAndNumbers() {
        let code = "def area(r):\n    # circle\n    return 3.14 * r ** 2\n"
        #expect(coloured(code, .python) == [
            token(.keyword, "def"), token(.function, "area"), token(.comment, "# circle"),
            token(.keyword, "return"), token(.number, "3.14"), token(.number, "2"),
        ])
    }

    @Test func pythonPrefixedStringsAndBuiltinCalls() {
        #expect(coloured("print(f\"x = {x}\")  # show", .python) == [
            token(.function, "print"), token(.string, "f\"x = {x}\""), token(.comment, "# show"),
        ])
        #expect(coloured("s = \"\"\"two\nlines\"\"\"", .python) == [token(.string, "\"\"\"two\nlines\"\"\"")])
    }

    /// A keyword inside a string or a comment is not a keyword.
    @Test func keywordsInStringsAndCommentsStayThere() {
        #expect(coloured("x = 'if' # return", .python) == [token(.string, "'if'"), token(.comment, "# return")])
        #expect(coloured("let s = \"for\" // while", .swift) == [
            token(.keyword, "let"), token(.string, "\"for\""), token(.comment, "// while"),
        ])
    }

    @Test func swiftTypesAndFunctionNames() {
        #expect(coloured("func greet(_ person: Person) -> Int {", .swift) == [
            token(.keyword, "func"), token(.function, "greet"), token(.type, "Person"), token(.type, "Int"),
        ])
        #expect(coloured("let name: String = \"Ana\" // who", .swift) == [
            token(.keyword, "let"), token(.type, "String"), token(.string, "\"Ana\""), token(.comment, "// who"),
        ])
    }

    @Test func cIncludeEscapesAndBlockComments() {
        let code = "#include <stdio.h>\nint main(void) {\n    printf(\"%d\\n\", 42); /* done */\n    return 0;\n}"
        #expect(coloured(code, .c) == [
            token(.keyword, "#include"), token(.string, "<stdio.h>"),
            token(.keyword, "int"), token(.function, "main"), token(.keyword, "void"),
            token(.function, "printf"), token(.string, "\"%d\\n\""), token(.number, "42"), token(.comment, "/* done */"),
            token(.keyword, "return"), token(.number, "0"),
        ])
    }

    @Test func javaClassesAndCalls() {
        #expect(coloured("public class Main {", .java) == [
            token(.keyword, "public"), token(.keyword, "class"), token(.type, "Main"),
        ])
        #expect(coloured("System.out.println(\"hi\");", .java) == [
            token(.type, "System"), token(.function, "println"), token(.string, "\"hi\""),
        ])
    }

    @Test func javaScriptArrowsAndTemplates() {
        #expect(coloured("const add = (a, b) => a + b; // sum", .javascript) == [
            token(.keyword, "const"), token(.comment, "// sum"),
        ])
        #expect(coloured("console.log(`hi ${name}`)", .javascript) == [
            token(.function, "log"), token(.string, "`hi ${name}`"),
        ])
    }

    /// 0xFF, 1_000 and 2.5e-3 are one number each; `1..<10` is two.
    @Test func numberForms() {
        let numbers = coloured("for i in 1..<10 { x = 0xFF + 1_000 + 2.5e-3 }", .swift).filter { $0.kind == .number }
        #expect(numbers.map(\.text) == ["1", "10", "0xFF", "1_000", "2.5e-3"])
    }

    /// The runs put back together are the program, character for character.
    @Test func tokensRebuildTheCodeExactly() {
        let samples: [(String, CodeLanguage)] = [
            ("def f(n):\n\tif n:\n\t\treturn 'a\\'b'\n", .python),
            ("struct P {\n    var x = 1.5 /* unclosed", .swift),
            ("int a[3] = {1, 2, 3}; // é ç\n", .c),
            ("const s = \"open string\nlet y = 2", .javascript),
            ("@Override\npublic String toString() { return \"\"; }", .java),
            ("x := 3 # généric\n", .generic),
            ("output 1\n  output 2", .plain),
        ]
        for (code, language) in samples {
            #expect(CodeTokenizer.tokens(code, language: language).map(\.text).joined() == code)
        }
    }

    @Test func programOutputIsNotColoured() {
        #expect(CodeTokenizer.tokens("if 1 then 2", language: .plain) == [token(.plain, "if 1 then 2")])
    }

    @Test func fenceTagsNameLanguages() {
        #expect(CodeLanguage(fenceTag: "py") == .python)
        #expect(CodeLanguage(fenceTag: "TS") == .javascript)
        #expect(CodeLanguage(fenceTag: "c++") == .cpp)
        #expect(CodeLanguage(fenceTag: "java") == .java)
        #expect(CodeLanguage(fenceTag: "text") == .plain)
        #expect(CodeLanguage(fenceTag: "nonsense") == nil)
    }

    @Test func languageIsGuessedWithoutATag() {
        #expect(CodeLanguage.guess("func add(a: Int, b: Int) -> Int {\n    return a + b\n}") == .swift)
        #expect(CodeLanguage.guess("let total = 5\nprint(total)") == .swift)
        #expect(CodeLanguage.guess("for i in range(3):\n    print(i)") == .python)
        #expect(CodeLanguage.guess("#include <iostream>\nint main() { std::cout << 1; }") == .cpp)
        #expect(CodeLanguage.guess("#include <stdio.h>\nint main(void) { return 0; }") == .c)
        #expect(CodeLanguage.guess("public static void main(String[] args) {}") == .java)
        #expect(CodeLanguage.guess("const xs = [1, 2].map(x => x * 2);") == .javascript)
    }
}

/// Where the code is in a step, an answer or a hint.
@Suite struct CodeBlockDetectionTests {
    @Test func aFencedBlockWithItsLanguage() {
        let text = "Use this loop:\n```python\nfor i in range(3):\n    print(i)\n```\nIt prints 0, 1, 2."
        #expect(CodeText.segments(text) == [
            .prose("Use this loop:"),
            .code(CodeBlock(language: .python, code: "for i in range(3):\n    print(i)", tag: "python")),
            .prose("It prints 0, 1, 2."),
        ])
    }

    @Test func aFenceWithoutATagGuessesTheLanguage() {
        let blocks = codeBlocks("```\n#include <stdio.h>\nint main(void) { return 0; }\n```")
        #expect(blocks.map(\.language) == [.c])
    }

    /// An answer still arriving: the fence is not closed yet.
    @Test func anUnclosedFenceRunsToTheEnd() {
        let blocks = codeBlocks("Code:\n```js\nconst x = 1;\nconsole.log(x);")
        #expect(blocks == [CodeBlock(language: .javascript, code: "const x = 1;\nconsole.log(x);", tag: "js")])
    }

    @Test func aOneLineFence() {
        #expect(codeBlocks("Write ```x = 1``` first.").map(\.code) == ["x = 1"])
    }

    @Test func unfencedCodeIsFound() {
        let text = "The function:\ndef double(n):\n    return n * 2\nCall it with double(4)."
        #expect(CodeText.segments(text) == [
            .prose("The function:"),
            .code(CodeBlock(language: .python, code: "def double(n):\n    return n * 2")),
            .prose("Call it with double(4)."),
        ])
    }

    @Test func unfencedBracesCodeIsFound() {
        let text = "for (int i = 0; i < n; i++) {\n    sum += a[i];\n}"
        #expect(codeBlocks(text).map(\.code) == [text])
    }

    /// Algebra and prose over two lines are not a program.
    @Test func mathsAndProseStayProse() {
        let texts = [
            "f(x) = 2x + 1\nf(3) = 7",
            "x = 3;\ny = 4;",
            "Para x ≤ 3:\n  a função é dada pelo primeiro ramo.",
            "If the rate is high: the curve rises.\nOtherwise it falls.",
            "\\frac{a}{b} = c;\nreturn \\sqrt{x};",
            "One line with def f(x): in it",
        ]
        for text in texts {
            #expect(!CodeText.containsCode(text))
            #expect(CodeText.segments(text) == [.prose(text)])
        }
    }

    /// "sin" → "sen" changes the words, never the program.
    @Test func proseMappingLeavesCodeAlone() {
        let text = "sin here\n```python\nimport math\nprint(math.sin(1))\n```"
        let mapped = CodeText.mapProse(text) { $0.replacingOccurrences(of: "sin", with: "sen") }
        #expect(CodeText.segments(mapped) == [
            .prose("sen here"),
            .code(CodeBlock(language: .python, code: "import math\nprint(math.sin(1))", tag: "python")),
        ])
        #expect(CodeText.mapProse("sin x") { $0.uppercased() } == "SIN X")
    }

    @Test func aFoldedStepShowsOneLine() {
        #expect(CodeText.oneLine("Loop:\n```py\nfor i in x:\n    f(i)\n```") == "Loop: for i in x: f(i)")
        #expect(CodeText.oneLine("plain note") == "plain note")
    }
}

/// Indentation is the structure of a program: it must survive detection and drawing.
@Suite struct CodeIndentationTests {
    @Test func nestedIndentationIsKept() {
        let code = "def f(n):\n    if n > 0:\n        return n\n\n    return 0"
        #expect(codeBlocks("```python\n\(code)\n```").map(\.code) == [code])
    }

    /// A fence indented inside a list loses the list's indent, not the code's.
    @Test func aFenceInsideAListIsDedented() {
        let text = "Steps:\n  ```python\n  for i in range(2):\n      print(i)\n  ```"
        #expect(codeBlocks(text).map(\.code) == ["for i in range(2):\n    print(i)"])
    }

    @Test func tabsKeepTheirWidth() {
        let block = CodeBlock(language: .c, code: "if (x) {\n\ty = 1;\n}")
        #expect(block.displayCode == "if (x) {\n    y = 1;\n}")
        let drawn = String(CodeTheme.attributed(block.tokens, dark: true).characters)
        #expect(drawn == block.displayCode)
    }

    @Test func leadingSpacesAreTheirOwnRun() {
        let tokens = CodeTokenizer.tokens("if x:\n    y = 1", language: .python)
        #expect(tokens.map(\.text).joined() == "if x:\n    y = 1")
        #expect(tokens.contains { $0.kind == .plain && $0.text.hasSuffix("\n    y = ") })
    }
}

/// VS Code's Dark+ and Light+ colours, readable on their own backgrounds.
@Suite struct CodeThemeTests {
    @Test func everyKindHasItsOwnColourInBothModes() {
        for dark in [true, false] {
            let colours = CodeToken.Kind.allCases.map { CodeTheme.rgb($0, dark: dark) }
            #expect(Set(colours.map { "\($0.red),\($0.green),\($0.blue)" }).count == colours.count)
        }
    }

    @Test func lightAndDarkDiffer() {
        for kind in CodeToken.Kind.allCases {
            #expect(CodeTheme.rgb(kind, dark: true) != CodeTheme.rgb(kind, dark: false))
        }
        #expect(CodeTheme.background(dark: true) != CodeTheme.background(dark: false))
    }

    /// WCAG AA for normal text (4.5:1) on the block's background.
    @Test func everyColourIsReadable() {
        for dark in [true, false] {
            let background = CodeTheme.background(dark: dark)
            for kind in CodeToken.Kind.allCases {
                #expect(CodeTheme.rgb(kind, dark: dark).contrast(with: background) >= 4.5, "\(kind) dark: \(dark)")
            }
        }
    }
}
