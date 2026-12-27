---
title: "Area between two curves: a worked example, step by step"
metaTitle: "Area between two curves: a worked integral example"
description: "Worked example: the area enclosed by y = x² and y = 2x. How to find the limits, tell which function is on top and avoid the wrong sign."
updated: 2026-12-27
group: exercises
order: 5
translation: area-entre-curvas
---

> Find the area of the region enclosed by the graphs of *y* = *x*² and *y* = 2*x*.

**Answer:** *A* = 4/3.

![The solution in LearnLayer: the answer 4/3, four numbered steps, the formulas used and the graph of the difference between the functions.](/guides/area-between-curves.webp)

The graph in the capture shows the difference 2*x* − *x*². The area under that curve is the area between the two functions.

## Step 1: where they meet

*x*² = 2*x* ⇒ *x*² − 2*x* = 0 ⇒ *x*(*x* − 2) = 0 ⇒ *x* = 0 or *x* = 2

These are the limits of the integral. Do not divide by *x*: you would lose the solution *x* = 0.

## Step 2: which is on top

Test a value between 0 and 2. At *x* = 1 the line gives 2 and the parabola gives 1. The line is on top across the whole interval, because the curves meet only at the ends.

## Step 3: set up the integral

Area = ∫ (top − bottom) d*x*

*A* = ∫₀² (2*x* − *x*²) d*x* = [*x*² − *x*³/3]₀²

## Step 4: evaluate

*A* = (4 − 8/3) − 0 = 4/3

## Check that it makes sense

The gap between the functions is at most 1, at *x* = 1, and the region is 2 wide. The area must be less than 1 × 2 = 2, and 4/3 is.

## Common mistakes

- **Subtracting the wrong way round.** The result comes out negative, and an area never is.
- **Not checking whether the curves cross in the middle.** If they do, split the integral.
- **Integrating only one of the functions.** That gives the area down to the *x*-axis, not between the curves.

## Your turn

> Find the area enclosed by *y* = *x*² and *y* = *x* + 2.

To check: the curves meet at *x* = −1 and *x* = 2, and the area is 9/2.

Next, see how the same idea gives the [volume of a solid of revolution](/en/guides/volume-of-a-solid-of-revolution/).
