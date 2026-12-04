# Instruções para agentes

## Explicações e figuras

Sempre que mexeres em explicações ou figuras (app/core/illustrations, app/core/explanation, app/core/lesson, app/ui/figures), atualiza docs/EXPLICACOES.md no mesmo commit: o que passou a existir, o que mudou e o que ainda falta.

Só a mascote mexe nas figuras (parâmetros, sliders, pontos, passos, animação), e o que muda dura a lição e volta aos valores do exercício no fim. A única exceção é a rotação: o aluno pode rodar com o rato as figuras 3D (sólidos, moléculas, figuras do espaço Oxyz e as figuras projetadas com o parâmetro `view`: Stokes, Gauss, campos 3D, superfícies com fluxo, coordenadas cilíndricas e esféricas). Enquanto uma frase da mascote roda a figura, a rotação é dela; depois volta a vista do aluno (`app/core/illustrations/figureTurn.ts`). Uma figura 3D nova projetada no canvas 2D leva o parâmetro `view` para poder ser rodada.
