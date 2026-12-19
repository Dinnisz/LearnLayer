import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, test } from "vitest";
import { AnswerText } from "./AnswerText";

describe("AnswerText", () => {
  test("typesets inline and displayed LaTeX, never showing the dollar signs", () => {
    const html = renderToStaticMarkup(
      <AnswerText text={"A aceleração é constante, $a = 4$.\n$$a = \\frac{\\Delta v}{\\Delta t} = \\frac{20}{5}$$"} />,
    );
    expect(html).toContain('class="katex"');
    expect(html).toContain("katex-display");
    expect(html).toContain("mfrac");
    expect(html.replace(/<annotation[\s\S]*?<\/annotation>/g, "")).not.toContain("$");
  });

  test("lays a list out as a list, its maths typeset", () => {
    const html = renderToStaticMarkup(<AnswerText text={"Há dois casos:\n- $x > 0$\n- $x < 0$"} />);
    expect(html).toContain("<ul");
    expect((html.match(/<li>/g) ?? []).length).toBe(2);
    expect(html).toContain('class="katex"');
  });

  test("keeps an older Unicode answer readable", () => {
    const html = renderToStaticMarkup(<AnswerText text="v = 20 − 4·5 = 0 m/s, logo o carro para." />);
    expect(html.replace(/<[^>]+>/g, "")).toContain("logo o carro para.");
  });
});
