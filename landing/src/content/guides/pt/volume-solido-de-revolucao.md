---
title: "Volume de um sólido de revolução: exercício resolvido com o método dos discos"
metaTitle: "Volume de um sólido de revolução: método dos discos"
description: "Exercício resolvido: volume do sólido gerado por y = √x entre 0 e 4 em torno do eixo Ox. A fórmula, os passos, um vídeo e os erros mais comuns."
updated: 2026-12-27
group: exercises
order: 3
translation: volume-of-a-solid-of-revolution
videos: [bread]
---

> A região do primeiro quadrante limitada pelo gráfico de *y* = √*x*, pelo eixo *Ox* e pela reta *x* = 4 roda em torno do eixo *Ox*. Calcula o volume do sólido.

**Resposta:** *V* = 8π ≈ 25,1 unidades de volume.

![A resolução no LearnLayer: a resposta 8π, três passos numerados, a fórmula do método dos discos e o sólido em 3D.](/guides/solid-of-revolution.webp)

## A ideia: cortar às fatias

<video controls playsinline preload="none" width="1104" height="894" poster="/guides/analogy-bread-poster.webp" aria-label="O LearnLayer explica o volume de um sólido com a imagem de um pão cortado às fatias">
  <source src="/guides/analogy-bread-voice.mp4" type="video/mp4" />
  <track kind="subtitles" src="/guides/analogy-bread.pt.vtt" srclang="pt-PT" label="Português" default />
</video>

*A voz está em inglês, com legendas em português.*

Cada corte perpendicular ao eixo dá um disco. O raio do disco é a altura da curva nesse ponto, *f*(*x*), e a área é π[*f*(*x*)]². Somar todos os discos é integrar:

***V* = π ∫ [*f*(*x*)]² d*x***, entre *a* e *b*

## Passo 1: os limites

A curva *y* = √*x* encontra o eixo *Ox* em *x* = 0, e a região acaba na reta *x* = 4. Logo *a* = 0 e *b* = 4.

## Passo 2: montar o integral

O raio é √*x*, por isso o quadrado do raio é *x*:

*V* = π ∫₀⁴ (√*x*)² d*x* = π ∫₀⁴ *x* d*x*

## Passo 3: calcular

*V* = π [*x*²/2]₀⁴ = π (16/2 − 0) = 8π

## Confirma se faz sentido

O sólido cabe num cilindro de raio 2 e altura 4, com volume π × 2² × 4 = 16π. O resultado, 8π, é metade. É plausível, porque o sólido é estreito de um lado e largo do outro.

## Erros frequentes

- **Esquecer o quadrado.** Integra-se a área do disco, π*r*², e não o raio.
- **Esquecer o π.**
- **Usar discos quando há um buraco.** Se a região não toca no eixo, cada fatia é uma coroa circular: π(*R*² − *r*²).
- **Trocar o eixo.** Se rodares em torno de *Oy*, o raio passa a ser *x* e integras em ordem a *y*.

## Agora tu

> Calcula o volume do sólido gerado pela região limitada por *y* = *x*², pelo eixo *Ox* e por *x* = 2, em torno do eixo *Ox*.

Para confirmares: *V* = π ∫₀² *x*⁴ d*x* = 32π/5.
