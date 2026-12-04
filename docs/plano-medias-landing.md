# Plano: vídeos e imagens da landing

Estado: **plano aprovado em sessão, nada gravado ainda.**
Data: 7 nov 2026. Saiu de três rondas de conselho (5 conselheiros, cada ronda com revisão anónima entre pares).

## 1. Porque mudar

O hero atual é uma imagem parada, cinzenta e cheia de texto: a combinatória dos 8 livros, com os passos escritos.
Para quem chega de um link nas redes, parece "o ChatGPT numa janela".
A regra nova é escolher exercícios **cuja resposta é um desenho, não uma frase**. Cada vídeo mostra **um só verbo**: levantar, circular, desenhar, arrastar ou recortar.

## 2. Regras para todos os vídeos

- **Gravações reais da app.** Não é animação nem montagem que finja o que a app faz. Guarda os takes em bruto e anota a versão da app em cada take.
- **Formato:** curto, em loop, sem som, a arrancar sozinho (`muted`, `playsinline`, `loop`, `preload="metadata"`).
- **Poster = último frame**, com a resposta à vista. É também o que aparece com "Reduzir movimento" ligado: o vídeo fica parado, com um botão ▶.
- **Quatro versões por vídeo:** desktop e mobile 9:16 (`-m`), em PT e em EN.
- **A versão `-m` é composta na vertical** (equação ao centro, figura por baixo), não recortada do desktop. Antes de publicar, confirmar que se lê à largura de um telemóvel.
- **Legendas no próprio vídeo.** A voz só se ouve quando o visitante liga o som (botão de som visível).
- **Peso:** no máximo ~1,5 MB por vídeo.
- **Números verificados à mão** antes de gravar (ver a secção 5).
- **Enunciados:** PDFs próprios no estilo do exame (`make-exam-pdfs.swift`), não as provas originais do IAVE ou do College Board. PT com redação de Exame Nacional, EN com redação AP/SAT.
- **Estilo:** o da app. Preto e branco com um acento azul; cores do VS Code só dentro dos blocos de código.

## 3. Lista de gravações

| # | Secção | Exercício PT | Exercício EN | O que mostra | Duração |
|---|---|---|---|---|---|
| 1 | **Hero** | "Resolve sen x = 1/2 em [0, 2π]" (Mat A) | "Find the area under y = x² from 0 to 2" (AP Calc AB) | ⌥-clique, página escurece, equação levanta-se, círculo à mão no dado. O círculo trigonométrico e o seno desenham-se (PT) ou a parábola e os retângulos de Riemann afinam (EN) | 6–8 s |
| 2 | **Logo abaixo do hero: 3D** | Volume do sólido de y = x², 0 ≤ x ≤ 2, em torno de Ox | Mesmo exercício | 2 s de passos escritos, depois **"Explica-me"**: a mascote levanta o sólido e a fatia destaca-se em sincronia com a voz | ~10 s |
| 3 | **Pedagogia** (inclui o morph) | "Determina os zeros de f(x) = 2x² − 8" | "Solve 2x² − 8 = 0" | Ver o guião na secção 4. **Sem 3D nem mascote** | 10 s |
| 4 | Como funciona | ⌥-clique no Safari, nas Notas e na Pré-visualização | Igual | "Funciona por cima de tudo", em 3 cortes rápidos | 6 s |
| 5 | Como funciona (**substitui o clipe parado do notch**) | Foto de uma ficha de Física: bloco de 2 kg num plano inclinado a 30°, sem atrito, aceleração? | Screenshot de um problema SAT | O ⌥-clique não lê a imagem, abre-se o **recorte** na pílula do notch, arrasta-se o retângulo e a explicação abre | 5–6 s |
| 6 | Voz | Carro parte do repouso, a = 2 m/s², distância em 5 s | Igual | **Arrastar a curva** muda *a* e a área volta a sombrear-se; a mascote fala (pt-PT ElevenLabs / inglês), com legendas | 8–10 s |
| 7 | Separador Cálculo | Área sob x² (Riemann) | Círculo trigonométrico, sen x = 1/2 | Cada língua vê o "uau" que não está no seu hero | 6 s |
| 8 | Separador Física | Lançamento oblíquo, 20 m/s a 30°, g = 10 | Igual, g = 9,8 (AP Physics 1) | O arco desenha-se, decomposição do vetor, arrastar o ângulo | 6 s |
| 9 | Separador Código | Python, ciclo `sum of i²` | Igual | Cores do VS Code, linha destacada a avançar | 6 s |
| — | Separador Português / Literature | Os Lusíadas, Canto I, proposição ("As armas e os barões assinalados…"): tema | Gatsby, a luz verde como símbolo | **Imagem fixa** do último estado, revista à mão. Não é vídeo | — |

**Total:** 9 vídeos × 4 versões = **36 gravações**, mais 2 imagens fixas.

### Sai da landing
- A imagem parada da combinatória no hero. A Q14 fica só na demo interativa ("Experimenta").
- O clipe parado da pílula do notch.
- O morph da equação em separado, que passa para dentro do clipe 3.
- Os circuitos 3D e os planos Oxyz, até haver dados de uso.
- A química, que só entra se sobrar tempo.

### Fica para depois do lançamento
- Pôr o 3D no hero, se aguentar sem falhas.
- O separador de literatura em vídeo, se houver procura.
- Taylor de eˣ (CDI), diagramas temporais (Sistemas Digitais), circuitos e Oxyz.
- Cortes 9:16 do hero, do 3D e do círculo trigonométrico para TikTok, Reels e o post de lançamento.

## 4. Guião do clipe de pedagogia (10 s)

O objetivo deste vídeo é provar "explicador, não máquina de respostas". A prova é ver **o aluno a tentar**.

| Tempo | O que acontece |
|---|---|
| 0–2 s | ⌥-clique em 2x² − 8 = 0. A caixa **Resposta** (x = ±2) já está visível |
| 2–4 s | Os passos aparecem um a um, com os dados sublinhados a azul |
| 4–6 s | Toque em **Dica** / **Hint**: aparece uma linha |
| 6–9 s | **Deixa-me tentar** / **Let me try**: o aluno escreve "x = 2" e a app assinala que falta uma solução (−2) |
| 9–10 s | Pausa no último frame, depois recomeça |

- Legenda: PT "Primeiro tentas tu." · EN "You try first."
- Ficam fora do enquadramento a barra lateral de fórmulas e os chips que não entram nesta sequência.
- Na versão `-m`, zoom à caixa da tentativa, para o texto escrito se ler.
- **Filmar a resposta real da app.** Se a app não assinalar o −2, escolher outra tentativa que mostre uma correção verdadeira (ver a secção 6).

## 5. Números verificados

| Exercício | Resultado |
|---|---|
| sen x = 1/2 em [0, 2π] | x = π/6 e x = 5π/6 |
| ∫₀² x² dx | 8/3 |
| Volume de y = x², 0..2, em torno de Ox | V = π∫₀² x⁴ dx = 32π/5 |
| 2x² − 8 = 0 | x = ±2 |
| Plano inclinado a 30°, sem atrito, g = 10 | a = 5 m/s² |
| Carro do repouso, a = 2 m/s², t = 5 s | d = 25 m |
| Lançamento a 20 m/s e 30°, g = 10 | h máx = 5 m; alcance ≈ 34,6 m |
| Lançamento a 20 m/s e 30°, g = 9,8 | h máx ≈ 5,1 m; alcance ≈ 35,3 m |

## 6. Condições antes de gravar

- [ ] **Pedagogia:** correr `-evalTry` (`App/TryEvaluation.swift`) com 2x² − 8 = 0 e a tentativa "x = 2", e registar a resposta real da app.
- [ ] **3D:** correr a cena do sólido de revolução 10 vezes seguidas no harness de verificação e guardar os números. Se falhar uma única vez, o 3D fica fora da landing até estar estável.
- [ ] **Programa PT:** confirmar que os integrais estão no programa atual de Matemática A 12.º. Se não estiverem, o separador Cálculo em PT apresenta-se como CDI (universidade).
- [ ] **Teste com pessoas:** mostrar os clipes 1–3 sem som a 3–5 alunos e perguntar "o que é que esta app faz?".

## 7. Ordem de gravação

Se o tempo faltar, corta-se de baixo para cima:

1. Hero (PT e EN)
2. Pedagogia
3. Recorte
4. Voz
5. 3D
6. Separadores (Cálculo, Física, Código)
7. Imagens fixas de literatura

Em cada vídeo: PT antes de EN, desktop antes de `-m`.

## 8. Ficheiros na landing a mudar (quando se implementar)

- `landing/src/components/Hero.astro`: passa de imagem a vídeo em loop, com o último frame como poster.
- `landing/src/components/Pedagogy.astro`, `HowItWorks.astro`, `Voice.astro`, `Examples.astro`: vídeos novos e separadores Cálculo / Física / Código / Português.
- Um sítio novo para o clipe 3D logo abaixo do hero.
- `landing/src/i18n/pt.json` e `en.json`: legendas e textos alternativos (alt).
- `landing/public/media/`: substituir os ficheiros, mantendo o padrão `<nome>-<lang>[-m].{webm,mp4}` e `-poster.jpg`.
