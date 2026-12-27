---
title: "Pontos críticos de uma função de duas variáveis: exercício resolvido"
metaTitle: "Pontos críticos de f(x, y): exercício resolvido"
description: "Como encontrar e classificar os pontos críticos de f(x, y) = x³ − 3x + y²: derivadas parciais, sistema e matriz hessiana, passo a passo."
updated: 2026-12-27
group: exercises
order: 6
translation: critical-points
---

> Encontra e classifica os pontos críticos de *f*(*x*, *y*) = *x*³ − 3*x* + *y*².

**Resposta:** (1, 0) é um mínimo local e (−1, 0) é um ponto de sela.

![O LearnLayer a encontrar os pontos críticos: derivadas parciais, sistema e a superfície em 3D.](/guides/critical-points.webp)

A captura mostra a primeira parte, encontrar os pontos. A classificação está nos passos 3 e 4.

## Passo 1: derivadas parciais

Deriva em ordem a uma variável e trata a outra como constante:

- *f*ₓ = 3*x*² − 3
- *f*ᵧ = 2*y*

## Passo 2: resolver o sistema

Num ponto crítico, as duas derivadas são zero ao mesmo tempo:

- 3*x*² − 3 = 0 ⇔ *x* = 1 ou *x* = −1
- 2*y* = 0 ⇔ *y* = 0

Os pontos são (1, 0) e (−1, 0).

## Passo 3: segundas derivadas

- *f*ₓₓ = 6*x*
- *f*ᵧᵧ = 2
- *f*ₓᵧ = 0

O determinante da matriz hessiana é *D* = *f*ₓₓ · *f*ᵧᵧ − (*f*ₓᵧ)² = 12*x*.

## Passo 4: classificar

| Ponto | *D* | *f*ₓₓ | Conclusão |
|---|---|---|---|
| (1, 0) | 12 | 6 | Mínimo local, *f* = −2 |
| (−1, 0) | −12 | −6 | Ponto de sela, *f* = 2 |

As regras:

- *D* > 0 e *f*ₓₓ > 0: mínimo local
- *D* > 0 e *f*ₓₓ < 0: máximo local
- *D* < 0: ponto de sela
- *D* = 0: o teste não decide

## O que é um ponto de sela

Pensa numa sela de cavalo, ou num desfiladeiro entre dois montes. Numa direção estás no ponto mais baixo e na outra estás no mais alto. Em (−1, 0), a função tem um máximo ao longo de *x* e um mínimo ao longo de *y*.

## Erros frequentes

- **Dizer que (1, 0) é um mínimo absoluto.** Não é: quando *x* → −∞, *f* → −∞.
- **Parar depois do sistema** quando o enunciado também pede a classificação.
- **Esquecer o quadrado em (*f*ₓᵧ)².**

## Agora tu

> Encontra e classifica os pontos críticos de *g*(*x*, *y*) = *x*² + *xy* + *y*² − 3*x*.

Para confirmares: há um só ponto crítico, (2, −1), com *D* = 3 e *g*ₓₓ = 2, logo é um mínimo.
