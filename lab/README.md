# Laboratório de ensino

Um sítio para testar modelos e métodos de ensino contra a app como ela está no `main`, sem ramo longo nem cópia do código.

## Regras

- **O lab não tem prompts nem verificações próprias.** Importa-os de `app/core` no commit em que corre: o prompt da lição
  (`MascotLessonPrompt`), o esquema, `LessonRequests`, `MascotLessons.decode/sanitize`, `isGoodEnough` e `CalcCheck`.
  Uma mudança na app muda o que o lab mede, e cada resultado guarda o commit, a versão da app e as versões dos prompts.
- **Os conjuntos não se editam.** `sets/core-v1.json` fica como está; perguntas novas vão para `core-v2`, para os
  resultados antigos continuarem comparáveis. As resoluções que a mascote ensina estão congeladas em
  `sets/<id>.solutions.json` (feitas uma vez pelo modelo forte da app, verificadas à mão contra `expected`).
- **Resultados em git.** Um `.jsonl` por dia, conjunto e alvo em `results/`, com a resposta crua, o veredito da app,
  os tempos, o custo e a nota do juiz. Os relatórios ficam em `results/*.md`.
- **Afinação é afinação.** Um alvo com outros pesos (LoRA, SFT) diz-o em `about`; um alvo que só muda o prompt também.
- Uma experiência nova vem num PR curto, a partir do `main`.

## O que mede (por lição)

| Medida | De onde vem |
|---|---|
| Legível | `MascotLessons.decode` |
| Aceite pela app | `LessonRequests.isGoodEnough` depois de `sanitize`. **Falso quer dizer que a app deitava a lição fora e pedia-a ao Sonnet** (custo e espera a dobrar). |
| Beats, analogia, perguntas ao aluno | o guião limpo |
| Contas erradas | `CalcCheck.isSound` nas linhas `calc` |
| Citações inventadas | citações que não existem no enunciado (a app ignora-as: a marca não aparece) |
| pt-BR | palavras brasileiras no que é dito |
| Juiz /10 e /5 | um modelo forte (Sonnet, por omissão) que não sabe quem escreveu: correção, fidelidade, pedagogia, pt-PT, clareza |
| Tempo | segundos até à 1.ª palavra (a mascote começa a falar no 1.º beat), total, tokens por segundo |
| Custo | o da OpenRouter; 0 num modelo local |

## Como correr

Da raiz do repositório, com as dependências da app instaladas (`cd app && npm ci`):

```sh
node lab/run.mjs freeze --set core-v1                    # só uma vez por conjunto (já feito para core-v1)
node lab/run.mjs run --target app-lesson                 # 10 perguntas × («Explica-me» + uma dúvida) = 20 lições
node lab/run.mjs judge --results 2026-12-15_core-v1_app-lesson.jsonl
node lab/run.mjs report --results <ficheiro>,<ficheiro> --out results/<nome>.md
```

Opções de `run`: `--modes explain,doubt`, `--repeat 3` (variação entre tentativas), `--set core-v1`.
Na OpenRouter a chave vem de `OPENROUTER_API_KEY`. Atrás de um proxy, `NODE_USE_ENV_PROXY=1`.

Os alvos estão em `targets.json`. `$lessonModel`, `$strongModel` e `$defaultModel` leem `app/core/ai/modelRouting.ts`, por
isso `app-lesson` é sempre o modelo das lições do `main` desse dia, com o raciocínio desligado como o backend faz.

## Modelo local no Mac

Qualquer servidor com a API da OpenAI serve (`llama-server`, Ollama, LM Studio). Com o llama.cpp:

```sh
brew install llama.cpp
llama-server -hf <repo>-GGUF:Q4_K_M --port 8080 -c 16384 --jinja -ngl 99 --alias omni-edu-4b
node lab/run.mjs run --target omni-edu-4b-q4km-local
```

O pedido leva `response_format: json_schema` com o esquema da lição, que o llama.cpp impõe por gramática: um modelo
pequeno não sai do formato, mas também não ganha conteúdo com isso.

## Experimentar o modelo local na app

Numa build de desenvolvimento, as lições da mascote («Explica-me» e as dúvidas) podem ir para o servidor local em vez
da OpenRouter (`localLessonServer` em `app/core/ai/aiGateway.ts`). Só o `localhost`, só em debug; tudo o resto (resolver,
voz, transcrição) continua igual. As lições locais guardam-se em `lessons-local.json`, à parte das outras.

```sh
cd app
LEARNLAYER_LOCAL_LESSON_URL=http://127.0.0.1:8080/v1 LEARNLAYER_LOCAL_LESSON_MODEL=omni-edu-4b npm run tauri dev
```

Para mandar **tudo** ao modelo local (resoluções, pistas, perguntas, transcrição; só a voz fica igual), junta
`LEARNLAYER_LOCAL_MODEL_SCOPE=all` e arranca o servidor com `-c 32768`: o prompt das resoluções tem ~9 mil tokens.

A pergunta vai só em texto (o modelo local corre sem o ficheiro de visão), e a segunda tentativa que na app normal é do
Sonnet também vai para o modelo local, para o que se ouve ser sempre dele. A consola diz `[lab] mascot lessons from …`.

## Experiências

- 2026-12-15 · `results/2026-12-15-qwen-local.md`: Omni-Edu-4B local contra o modelo atual das lições.
