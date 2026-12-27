---
title: "Inclined plane with friction: a worked example, step by step"
metaTitle: "Inclined plane with friction: worked example (energy)"
description: "Worked physics example: find the friction force on a ramp from the change in mechanical energy, then confirm it with Newton's second law."
updated: 2026-12-27
group: exercises
order: 2
translation: plano-inclinado-com-atrito
---

> A 2.0 kg block is released from rest at the top of a ramp 3.0 m long and 1.5 m high. It reaches the bottom at 4.0 m/s. Take *g* = 9.80 m/s². Find the magnitude of the friction force, assumed constant.

**Answer:** *F* ≈ 4.5 N.

![Block near the top of a ramp 3.0 m long and 1.5 m high. The weight points down, the normal force is perpendicular to the ramp and friction points up along it.](/guides/inclined-plane.svg)

## Step 1: choose the method

The question gives a height and a speed and never mentions time. That is a sign that energy is quicker than forces.

Three forces act on the block. Weight is conservative. The normal force is perpendicular to the motion and does no work. Friction is the only force that changes the mechanical energy:

*W*(friction) = Δ*E*

## Step 2: energy at the top

The block starts from rest, so there is only potential energy, measured from the bottom:

*E*(top) = *m g h* = 2.0 × 9.80 × 1.5 = 29.4 J

## Step 3: energy at the bottom

The height is zero, so there is only kinetic energy:

*E*(bottom) = ½ *m v*² = ½ × 2.0 × 4.0² = 16 J

## Step 4: work done by friction

*W* = 16 − 29.4 = −13.4 J

The negative sign is right: friction opposes the motion and takes energy from the block.

## Step 5: the force

Friction acts opposite to the displacement, so *W* = −*F d*:

*F* = 13.4 / 3.0 ≈ **4.5 N**

The distance is the length of the ramp, 3.0 m, not its height.

## Confirm with Newton's second law

- Acceleration: *v*² = 2 *a d*, so *a* = 16 / 6.0 ≈ 2.67 m/s²
- Slope: sin θ = 1.5 / 3.0 = 0.50
- Along the ramp: *m g* sin θ − *F* = *m a*
- *F* = 9.8 − 5.33 ≈ 4.5 N

Both routes give the same value.

## Common mistakes

- **Using the height in the work done by friction.** Friction acts along the whole ramp.
- **Using *m g* instead of *m g* sin θ** along the slope.
- **Rounding halfway through.** Round only at the end.

## Your turn

> On the same ramp, with the same block, friction is now 2.0 N. How fast is the block moving at the bottom?

To check: the energy at the bottom is 29.4 − 2.0 × 3.0 = 23.4 J, so *v* = √23.4 ≈ 4.8 m/s.
