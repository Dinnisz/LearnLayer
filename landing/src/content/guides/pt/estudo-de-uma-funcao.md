---
title: "Estudo de uma função passo a passo: monotonia, extremos, concavidade e assíntotas"
metaTitle: "Estudo de uma função passo a passo (exercício resolvido)"
description: "Exercício resolvido de Matemática A: monotonia, extremos, concavidade, ponto de inflexão e assíntotas de f(x) = x e^(−x), com quadros de sinais."
updated: 2026-12-27
group: exercises
order: 1
translation: curve-sketching
---

> Seja *f* a função definida em ℝ por *f*(*x*) = *x* e<sup>−*x*</sup>. Estuda a função quanto à monotonia, extremos, sentido das concavidades, pontos de inflexão e assíntotas.

**Resposta:** *f* cresce em ]−∞, 1] e decresce em [1, +∞[, com máximo absoluto 1/e em *x* = 1. Tem um ponto de inflexão em *x* = 2. A reta *y* = 0 é assíntota horizontal quando *x* → +∞ e não há outras assíntotas.

![Gráfico de f: passa na origem, sobe até ao máximo em x = 1, muda de concavidade em x = 2 e aproxima-se do eixo das abcissas.](/guides/funcao.svg)

## Passo 1: a primeira derivada

Pela regra do produto:

*f* ′(*x*) = 1 · e<sup>−*x*</sup> + *x* · (−e<sup>−*x*</sup>) = (1 − *x*) e<sup>−*x*</sup>

Põe sempre a exponencial em evidência. Como e<sup>−*x*</sup> nunca se anula e é sempre positiva, o sinal da derivada fica igual ao sinal de 1 − *x*.

## Passo 2: monotonia e extremos

*f* ′(*x*) = 0 ⇔ 1 − *x* = 0 ⇔ *x* = 1

| *x* | −∞ a 1 | 1 | 1 a +∞ |
|---|---|---|---|
| *f* ′(*x*) | + | 0 | − |
| *f*(*x*) | cresce | máximo | decresce |

O máximo é *f*(1) = 1 · e<sup>−1</sup> = 1/e ≈ 0,37. É absoluto, porque a função cresce até 1 e decresce a partir daí.

## Passo 3: a segunda derivada

*f* ″(*x*) = −1 · e<sup>−*x*</sup> + (1 − *x*)(−e<sup>−*x*</sup>) = (*x* − 2) e<sup>−*x*</sup>

*f* ″(*x*) = 0 ⇔ *x* = 2

| *x* | −∞ a 2 | 2 | 2 a +∞ |
|---|---|---|---|
| *f* ″(*x*) | − | 0 | + |
| Concavidade | para baixo | inflexão | para cima |

O ponto de inflexão tem coordenadas (2, 2/e²).

## Passo 4: assíntotas

**Verticais:** não há, porque *f* é contínua em ℝ.

**Quando *x* → +∞:** escreve a função como um quociente, *f*(*x*) = *x* / e<sup>*x*</sup>. Pelo limite notável, e<sup>*x*</sup>/*x* → +∞, logo *f*(*x*) → 0. A reta *y* = 0 é assíntota horizontal.

**Quando *x* → −∞:** *f*(*x*) → −∞, por isso não há assíntota horizontal. Para uma oblíqua, calcula-se o limite de *f*(*x*)/*x* = e<sup>−*x*</sup>, que é +∞. Como não é um número real, também não há assíntota oblíqua.

## Erros frequentes

- **Esquecer o sinal menos ao derivar e<sup>−*x*</sup>.** A derivada é −e<sup>−*x*</sup>.
- **Dizer que há um extremo só porque a derivada se anula.** É preciso que mude de sinal. O quadro serve para isso.
- **Estudar só o limite em +∞.** Os dois lados podem ter comportamentos diferentes, como aqui.
- **Dar só a abcissa do ponto de inflexão** quando o enunciado pede as coordenadas.

## Agora tu

> Faz o mesmo estudo para *g*(*x*) = *x*² e<sup>−*x*</sup>.

Para confirmares: *g* ′(*x*) = *x*(2 − *x*) e<sup>−*x*</sup>. Há um mínimo igual a 0 em *x* = 0 e um máximo relativo igual a 4/e² em *x* = 2. Os pontos de inflexão têm abcissas 2 − √2 e 2 + √2.

Vais a exame? Vê as datas e a estrutura no [guia de Matemática A 2027](/guias/exame-matematica-a-2027/).
