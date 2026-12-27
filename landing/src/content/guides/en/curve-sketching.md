---
title: "Curve sketching step by step: increasing, decreasing, concavity and asymptotes"
metaTitle: "Curve sketching step by step: a worked example"
description: "Worked example: where f(x) = x e^(−x) increases and decreases, its maximum, inflection point and asymptotes, with sign tables and common mistakes."
updated: 2026-12-27
group: exercises
order: 1
translation: estudo-de-uma-funcao
---

> Let *f*(*x*) = *x* e<sup>−*x*</sup> for all real *x*. Find where *f* increases and decreases, its extrema, its concavity, its inflection points and its asymptotes.

**Answer:** *f* increases on (−∞, 1] and decreases on [1, +∞), with an absolute maximum of 1/e at *x* = 1. It has an inflection point at *x* = 2. The line *y* = 0 is a horizontal asymptote as *x* → +∞, and there are no others.

![Graph of f: it passes through the origin, rises to a maximum at x = 1, changes concavity at x = 2 and approaches the x-axis.](/guides/function.svg)

## Step 1: the first derivative

By the product rule:

*f* ′(*x*) = 1 · e<sup>−*x*</sup> + *x* · (−e<sup>−*x*</sup>) = (1 − *x*) e<sup>−*x*</sup>

Always factor out the exponential. Since e<sup>−*x*</sup> is always positive, the sign of the derivative is the sign of 1 − *x*.

## Step 2: increasing, decreasing and extrema

*f* ′(*x*) = 0 when *x* = 1.

| *x* | −∞ to 1 | 1 | 1 to +∞ |
|---|---|---|---|
| *f* ′(*x*) | + | 0 | − |
| *f*(*x*) | increases | maximum | decreases |

The maximum is *f*(1) = 1/e ≈ 0.37. It is absolute, because the function rises up to 1 and falls from there on.

## Step 3: the second derivative

*f* ″(*x*) = −1 · e<sup>−*x*</sup> + (1 − *x*)(−e<sup>−*x*</sup>) = (*x* − 2) e<sup>−*x*</sup>

| *x* | −∞ to 2 | 2 | 2 to +∞ |
|---|---|---|---|
| *f* ″(*x*) | − | 0 | + |
| Concavity | down | inflection | up |

The inflection point is (2, 2/e²).

## Step 4: asymptotes

**Vertical:** none, because *f* is continuous everywhere.

**As *x* → +∞:** write *f*(*x*) = *x* / e<sup>*x*</sup>. The exponential grows faster than *x*, so *f*(*x*) → 0 and *y* = 0 is a horizontal asymptote.

**As *x* → −∞:** *f*(*x*) → −∞, so there is no horizontal asymptote. For a slant one, *f*(*x*)/*x* = e<sup>−*x*</sup> → +∞, which is not a real number, so there is none.

## Common mistakes

- **Losing the minus sign when differentiating e<sup>−*x*</sup>.** The derivative is −e<sup>−*x*</sup>.
- **Claiming an extremum just because the derivative is zero.** It must change sign. That is what the table is for.
- **Checking only the limit at +∞.** The two ends can behave differently, as they do here.

## Your turn

> Do the same for *g*(*x*) = *x*² e<sup>−*x*</sup>.

To check: *g* ′(*x*) = *x*(2 − *x*) e<sup>−*x*</sup>. There is a minimum of 0 at *x* = 0 and a local maximum of 4/e² at *x* = 2. The inflection points are at *x* = 2 − √2 and *x* = 2 + √2.
