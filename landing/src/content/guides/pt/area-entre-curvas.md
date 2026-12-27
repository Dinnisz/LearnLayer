---
title: "Área entre duas curvas: exercício resolvido passo a passo"
metaTitle: "Área entre duas curvas: exercício resolvido com integrais"
description: "Exercício resolvido: área da região limitada por y = x² e y = 2x. Como achar os limites, saber que função está por cima e evitar o sinal errado."
updated: 2026-12-27
group: exercises
order: 5
translation: area-between-curves
---

> Calcula a área da região limitada pelos gráficos de *y* = *x*² e *y* = 2*x*.

**Resposta:** *A* = 4/3.

![A resolução no LearnLayer: a resposta 4/3, quatro passos numerados, as fórmulas usadas e o gráfico da diferença entre as funções.](/guides/area-between-curves.webp)

O gráfico da captura mostra a diferença 2*x* − *x*². A área debaixo dessa curva é a área entre as duas funções.

## Passo 1: onde se cruzam

*x*² = 2*x* ⇔ *x*² − 2*x* = 0 ⇔ *x*(*x* − 2) = 0 ⇔ *x* = 0 ou *x* = 2

Estes são os limites do integral. Não dividas por *x*: perdias a solução *x* = 0.

## Passo 2: qual está por cima

Testa um valor entre 0 e 2. Em *x* = 1, a reta dá 2 e a parábola dá 1. A reta está por cima em todo o intervalo, porque as curvas só se cruzam nos extremos.

## Passo 3: montar o integral

Área = ∫ (a de cima − a de baixo) d*x*

*A* = ∫₀² (2*x* − *x*²) d*x* = [*x*² − *x*³/3]₀²

## Passo 4: calcular

*A* = (4 − 8/3) − 0 = 4/3

## Confirma se faz sentido

A diferença entre as funções tem máximo 1, em *x* = 1, e a região tem largura 2. A área tem de ser menor do que 1 × 2 = 2. O valor 4/3 cumpre.

## Erros frequentes

- **Trocar a ordem da subtração.** O resultado sai negativo, e uma área nunca é negativa.
- **Não verificar se as curvas se cruzam a meio.** Se cruzarem, divide o integral em partes.
- **Integrar só uma das funções.** Isso dá a área até ao eixo *Ox*, e não entre as curvas.

## Agora tu

> Calcula a área da região limitada por *y* = *x*² e *y* = *x* + 2.

Para confirmares: as curvas cruzam-se em *x* = −1 e *x* = 2, e a área é 9/2.

A seguir, vê como a mesma ideia dá o [volume de um sólido de revolução](/guias/volume-solido-de-revolucao/).
