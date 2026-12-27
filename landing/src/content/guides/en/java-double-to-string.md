---
title: "Java: why \"String label = avg\" does not compile, and how to convert a double"
metaTitle: "Java: convert double to String and fix the compile error"
description: "\"incompatible types: double cannot be converted to String\": what it means, three ways to fix it, and the integer division bug hiding next to it."
updated: 2026-12-27
group: exercises
order: 7
translation: java-double-para-string
---

> Which line of this code does not compile? Explain the error and fix it.

```java
int[] scores = {72, 88, 94};
int total = 0;
for (int i = 0; i < scores.length; i++) {
    total += scores[i];
}
double avg = total / scores.length;
String label = avg;
System.out.println("Average: " + label);
```

**Answer:** the line `String label = avg;`. Java does not convert a `double` to a `String` in an assignment. Fix it with `String label = String.valueOf(avg);`.

![The solution in LearnLayer: the faulty line struck through, the fix with String.valueOf and the steps of the explanation.](/guides/java-compile-error.webp)

## What the compiler says

```text
error: incompatible types: double cannot be converted to String
```

Java checks types before the program runs. `avg` is a `double` and `label` is a `String`. There is no automatic conversion between them, so the program never starts. It is a compile-time error, not a runtime one.

## Three ways to convert

```java
String a = String.valueOf(avg);          // "84.0"
String b = Double.toString(avg);         // "84.0"
String c = String.format("%.2f", avg);   // two decimal places
```

Use `String.format` when you want to control the decimals. The separator follows the system language, so some computers print a comma.

## So why does "Average: " + avg work?

Because `+` with a `String` on one side joins text, and there Java converts the other side for you. A plain assignment has no `+`, so there is no conversion.

## The second bug, which the compiler misses

Once fixed, the program prints `Average: 84.0`. But the average of 72, 88 and 94 is 84.67.

The problem is `total / scores.length`. Both are `int`, so Java does integer division, 254 / 3 = 84, and only then stores the result in a `double`. To keep the decimals, convert before dividing:

```java
double avg = (double) total / scores.length;
```

## How to avoid it next time

- Read the error message left to right: "I have this, you wanted that".
- Before a division, ask what type both numbers are.
- Check the result by hand with a small example. The compiler catches type errors, not wrong sums.
