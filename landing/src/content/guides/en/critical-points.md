---
title: "Critical points of a function of two variables: a worked example"
metaTitle: "Critical points of f(x, y): a worked example"
description: "How to find and classify the critical points of f(x, y) = x³ − 3x + y²: partial derivatives, the system and the second derivative test."
updated: 2026-12-27
group: exercises
order: 6
translation: pontos-criticos
---

> Find and classify the critical points of *f*(*x*, *y*) = *x*³ − 3*x* + *y*².

**Answer:** (1, 0) is a local minimum and (−1, 0) is a saddle point.

![LearnLayer finding the critical points: partial derivatives, the system and the surface in 3D.](/guides/critical-points.webp)

The capture shows the first part, finding the points. The classification is in steps 3 and 4.

## Step 1: partial derivatives

Differentiate with respect to one variable and treat the other as a constant:

- *f*ₓ = 3*x*² − 3
- *f*ᵧ = 2*y*

## Step 2: solve the system

At a critical point both derivatives are zero at once:

- 3*x*² − 3 = 0 ⇒ *x* = 1 or *x* = −1
- 2*y* = 0 ⇒ *y* = 0

The points are (1, 0) and (−1, 0).

## Step 3: second derivatives

- *f*ₓₓ = 6*x*
- *f*ᵧᵧ = 2
- *f*ₓᵧ = 0

The determinant of the Hessian matrix is *D* = *f*ₓₓ · *f*ᵧᵧ − (*f*ₓᵧ)² = 12*x*.

## Step 4: classify

| Point | *D* | *f*ₓₓ | Conclusion |
|---|---|---|---|
| (1, 0) | 12 | 6 | Local minimum, *f* = −2 |
| (−1, 0) | −12 | −6 | Saddle point, *f* = 2 |

The rules:

- *D* > 0 and *f*ₓₓ > 0: local minimum
- *D* > 0 and *f*ₓₓ < 0: local maximum
- *D* < 0: saddle point
- *D* = 0: the test does not decide

## What a saddle point is

Think of a horse's saddle, or a pass between two hills. In one direction you are at the lowest point, in the other at the highest. At (−1, 0) the function has a maximum along *x* and a minimum along *y*.

## Common mistakes

- **Calling (1, 0) an absolute minimum.** It is not: as *x* → −∞, *f* → −∞.
- **Stopping after the system** when the question also asks you to classify.
- **Forgetting the square in (*f*ₓᵧ)².**

## Your turn

> Find and classify the critical points of *g*(*x*, *y*) = *x*² + *xy* + *y*² − 3*x*.

To check: there is one critical point, (2, −1), with *D* = 3 and *g*ₓₓ = 2, so it is a minimum.
