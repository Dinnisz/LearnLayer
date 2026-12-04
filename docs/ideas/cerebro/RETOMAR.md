# Cérebro do LearnLayer: retomar depois

*Guardado a 12 nov 2026. Estado: Fase 1 (plano) feita; nada alterado no repositório.*

## Onde está tudo
- **Plano da Fase 1:** https://claude.ai/artifact/NBSbMrmG5m3aLEbqcWxLjQ (Claude Doc «Plano do cérebro do LearnLayer (Fase 1)»)
- **Análise original + prompt para o Fable:** `cerebro-learnlayer.md` (nesta pasta)

## Decisões pendentes (antes da Fase 2)
1. **Onde entra o plano pessoal.** Recomendado: resolução igual para todos (mantém o `SharedAnswerCache` e a verificação); a adaptação é feita pela app (passos colapsados, ponte, erro típico, «Explica tudo» instantâneo) e pela mascote (`MascotLessonPrompt`). Alternativa: plano dentro do `ProblemPrompt`, como pede o documento original.
2. **Âmbito da taxonomia v1.** Recomendado: só Matemática A + Cálculo I/II (~200 conceitos); restantes disciplinas depois.
3. **`CLAUDE.md`.** Atualizar a regra «Nunca abrir a resolução de um exercício de imediato» para refletir a decisão de 12 nov (Enter abre a resolução).
4. **`Study/`.** Desligar da UI e do notch, sem apagar.

## Decisões já tomadas pelo Dinis (12 nov)
- O mapa da Memória não mostra familiaridade nem domínio.
- O Enter do menu do ⌥-clique abre a resolução.

## Achados novos da verificação do código
- As resoluções confirmadas vão para o `SharedAnswerCache` (chave: pergunta + versão do `ProblemPrompt`, `QuestionSession.swift:746`).
- `voiceBudgetChars` é calculado pelo planeador mas a mascote não o usa.
- `"topic"` está no `ProblemPrompt` v33 (linha 46), não no `ExplanationPrompt`.

## Próximo passo ao retomar
Responder às 4 decisões acima → Fase 1b (maquetes visuais claro/escuro + rascunho da taxonomia) → Fase 2 num ramo novo `feat/cerebro-v2` numa worktree a partir do `main` (`~/ll-wt/cerebro-v2`), sem push nem merge.
Builds e testes precisam de uma sessão Remote Control no Mac (ou do Grok Bot).
