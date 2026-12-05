# LearnLayer — Council verdict: landing page, stack, selling

Date: 2026-10-21. Process: 5 independent advisors (Contrarian, First Principles,
Expansionist, Outsider, Executor) → 5 anonymous peer reviews → chairman synthesis.
Peer reviewers picked the First Principles answer as strongest (5/5): it was the only
one that did the unit economics. The Expansionist answer had the biggest blind spot
(4/5): it scaled out before one sale, and its own plan lost money on figure questions.

**What the council agreed on:**
1. A paid app cannot ship ad-hoc signed. Gatekeeper shows "malware?" and
   Accessibility grants reset on every update. Notarize first.
2. Paddle is the merchant of record.
3. The backend is Cloudflare Workers + D1 and holds the OpenRouter key.
4. The site is Astro on Cloudflare Pages, pt-PT at `/` and EN at `/en/`.
5. The hero is one live demo, not eight features.
6. Hide every technical word from the page: tokens, models, API keys, OpenRouter.
7. Start with a waitlist, not a download.

**What only the peer reviews caught:**
1. **No plan for wrong answers.** All five reviewers flagged this. A confidently
   wrong "Show me" kills trust with parents.
2. **ChatGPT Study Mode and Gemini Guided Learning already "don't give the answer".**
   So the pitch must lead with what only LearnLayer does: it works *inside your
   PDF* and animates the walkthrough.
3. **Legal gaps.** Portuguese obligations (Finanças, Livro de Reclamações
   Eletrónico), EU AI Act transparency, the AI providers' terms for under-18 users,
   and copyright on PDFs that users upload.

---

## 1. Design & content

**Positioning.** Lead with "a tutor that works inside your PDF and shows you step
by step". "It doesn't hand you the answer" comes second, and it is the parents'
argument. The page speaks to the student. One section speaks to parents.

**Primary audience at launch.** Two groups, both on Macs:
- Year 11–12 students (Matemática A, Física e Química A, programming), during exam season.
- First-year university STEM students.

Copy stays level-neutral ("do secundário à universidade").

**Visual style.** It mirrors the app: Apple-native, lots of white space, one blue
accent. No gradients, glow or neon. Spring-like CSS easing.

**Palette (hex).**

| Token | Light | Dark (`prefers-color-scheme`) |
|---|---|---|
| bg | `#FFFFFF` | `#000000` |
| surface (cards, mock windows) | `#F5F5F7` | `#1C1C1E` |
| text | `#1D1D1F` | `#F5F5F7` |
| text-secondary | `#6E6E73` | `#98989D` |
| hairline | `#D2D2D7` | `#38383A` |
| **accent (only one)** | `#007AFF` | `#0A84FF` |
| demo dim layer | `rgba(0,0,0,.35)` + `backdrop-filter: blur(6px)` | same |
| mascot feedback only (inside demo) | right `#34C759`, wrong `#FF9500` | `#30D158` / `#FF9F0A` |

Code-block exception: VS Code Dark+ colours, the same values as
`LearnLayer/Code/CodeBlockView.swift`:

| Element | Hex |
|---|---|
| background | `#1E1E1E` |
| plain | `#D4D4D4` |
| keyword | `#569CD6` |
| string | `#CE9178` |
| number | `#B5CEA8` |
| comment | `#6A9955` |
| type | `#4EC9B0` |
| function | `#DCDCAA` |

**Typography.** System and free fonts only. Self-host every font: no Google Fonts
hotlinking, for GDPR reasons.

| Use | Font stack |
|---|---|
| UI text | `-apple-system, BlinkMacSystemFont, "SF Pro Text", system-ui, "Segoe UI", Roboto, sans-serif` |
| Headings | same stack, weight 600–700, letter-spacing −0.02em |
| Maths in mock-ups | **STIX Two Text** (OFL, self-hosted woff2). It matches the app's SolvingView. |
| Code | `ui-monospace, "SF Mono", Menlo, monospace` |

**Sections, in order.**

1. **Nav.** Logo, Como funciona, Preços, FAQ, `PT | EN`, button "Lista de espera".
2. **Hero.** Headline, subhead and a CTA, plus a "Para Mac · macOS 14+ · Apple Silicon"
   line under the CTA. The **live hero demo** sits on the right, or below on mobile.
3. **Como funciona.** Three steps with icons: Abre o PDF → Clica no exercício → Percebe passo a passo.
4. **What makes it different.** Four small demo panels, each a looping mini mock-up:
   - **Data underlined in sync:** "12 m/s" gets its blue underline at the moment the step uses it.
   - **Mascot:** the orb points at the figure and zooms in.
   - **Code:** a short coloured Python block, with one step highlighted.
   - **Ask on selection:** drag over text, then the "Perguntar" pill appears, then a short answer.
5. **"Não te dá a resposta. Ajuda-te a chegar lá."** Pergunta → uma pista → "Mostra-me".
   One line cites Bastani et al., PNAS 2025. Verify the exact citation before publishing.
6. **Revisões.** Spaced-repetition cards and the notch pill ("3 revisões hoje"), using a mock of the notch.
7. **Para pais e privacidade.** Four bullets: PDFs stay on the Mac, email only,
   no answer-dumping, cancel anytime.
8. **Preços.**
9. **FAQ.**
10. **Final CTA**, with the waitlist form repeated.
11. **Footer:**
    - Links to Privacidade, Termos and Livro de Reclamações Eletrónico.
    - The line "Feito em Portugal".
    - The line "O LearnLayer usa IA; pode errar".

Voice (pt-PT accent) appears as an **"Em breve"** card, not a launch feature
(see Decisions).

**Demo approach (no screenshots yet).**
- Use **HTML/CSS/SVG mock-ups** of the real app UI, built from real flows only:
  - a real exam-style physics question;
  - the page dims;
  - the question lifts left;
  - steps appear one by one with STIX maths;
  - "12 m/s" underlines in `#007AFF` as each step uses it;
  - the orb moves to the figure.
- Draw strokes with SVG `stroke-dashoffset` so they look hand-drawn.
- Under `prefers-reduced-motion`: fades only, no motion, and a static final frame.
- The Contrarian's warning is valid: **the mock-up must never show something the app
  can't do.**
- Once a notarized build exists, replace or supplement the mock-up with a real
  **20-second screen recording** (MP4/WebM, muted, autoplay, poster frame).

**Pricing section.** Prices are shown, labelled **"Preço de lançamento"**. Everyone on
the waitlist gets **40% off their first year**. This tests willingness to pay without
taking money.

| Plano | Preço | Inclui |
|---|---|---|
| **Grátis** | €0 | 20 explicações por mês, conta só com email |
| **Estudante** | **€7,99/mês** or **€59/ano** | 300 explicações por mês, perguntas sobre figuras, revisões, todas as disciplinas |
| **Época de Exames** (from Feb 2027) | €24,99 one-off, valid until the end of the 2nd phase | Estudante + 600 explicações por mês |

Two notes for the page:
- Print in plain words: "Uma pergunta sobre uma figura conta como 5 explicações."
- Prices include VAT ("IVA incluído") and payment goes through Paddle.

**CTA.** Primary: **"Entrar na lista de espera"**. From launch on: **"Experimentar
grátis no Mac"**. Secondary: "Ver como funciona", which scrolls to the demo.

---

## 2. Copy (pt-PT + EN)

**Hero**
- PT headline: **Clica no exercício. Percebe-o passo a passo.**
- PT subhead: O LearnLayer explica exercícios diretamente no teu PDF. Sublinha os dados, aponta para a figura e revela a resolução um passo de cada vez: primeiro pergunta, depois dá uma pista, e só mostra tudo quando pedires. Para Mac.
- EN headline: **Click the exercise. Understand it step by step.**
- EN subhead: LearnLayer explains exercises right inside your PDF. It underlines the data, points at the figure and reveals the solution one step at a time: it asks first, then gives a hint, and only shows everything when you ask. For Mac.
- CTA: Entrar na lista de espera / Join the waitlist. Under it: Para Mac · macOS 14+ · Apple Silicon / For Mac · macOS 14+ · Apple Silicon.

**Como funciona / How it works**
1. **Abre o PDF.** Fichas, exames nacionais, sebentas, enunciados de programação. / **Open your PDF.** Worksheets, past exams, lecture notes, coding assignments.
2. **Clica no exercício.** A página escurece e o exercício vem para a frente. / **Click the exercise.** The page dims and the exercise comes forward.
3. **Percebe passo a passo.** Cada passo aparece quando estás pronto. / **Understand it step by step.** Each step appears when you're ready.

**What makes it different**
- **Os dados acendem-se quando são usados.** Quando um passo usa "12 m/s", esse valor fica sublinhado no enunciado nesse instante. / **Data lights up when it's used.** When a step uses "12 m/s", that value is underlined in the question at that moment.
- **Um explicador que aponta.** Uma pequena mascote aponta, sublinha e faz zoom na parte da figura de que estás a falar. / **A tutor that points.** A small mascot points at, underlines and zooms into the part of the figure that matters.
- **Código com cores, como no editor.** Exercícios de programação com o código colorido e indentado, linha a linha. / **Code in colour, like your editor.** Programming exercises with coloured, indented code, line by line.
- **Pergunta sobre o que selecionares.** Seleciona uma frase, uma fórmula ou uma parte da figura e pergunta. / **Ask about anything you select.** Select a sentence, a formula or part of a figure, and ask.
- *Em breve:* **Explicações por voz, com sotaque de Portugal.** / *Coming soon:* **Voice explanations in European Portuguese.**

**Pedagogy section**
- PT title: **Não te dá a resposta. Ajuda-te a chegar lá.**
- PT body: Num exercício, o LearnLayer pergunta primeiro e dá no máximo uma pista. A resolução completa só aparece quando carregas em "Mostra-me". Estudos mostram que quem recebe a resposta pronta aprende menos. Quem é guiado aprende mais.
- EN title: **It won't hand you the answer. It helps you get there.**
- EN body: On an exercise, LearnLayer asks first and gives at most one hint. The full solution only appears when you press "Show me". Studies show students who get ready-made answers learn less; students who are guided learn more.

**Revisões / Reviews**
- PT: **Não te esqueças do que já percebeste.** Os exercícios que fazes viram cartões de revisão, na altura certa. Vês quantos tens hoje no topo do ecrã.
- EN: **Don't forget what you've already understood.** The exercises you do become review cards, shown at the right time. See how many are due today at the top of your screen.

**Para pais / For parents**
- PT title: **Para pais**
- PT bullets: Não dá respostas para copiar. · Os PDFs ficam no Mac do seu filho. · Só pedimos um email. · Cancela quando quiser.
- EN title: **For parents**
- EN bullets: No answers to copy. · PDFs stay on your child's Mac. · We only ask for an email. · Cancel anytime.

**FAQ (pt-PT; EN mirrors it)**
1. **Isto não é batota?**
   Não. O LearnLayer pergunta primeiro e dá no máximo uma pista. A resolução completa só aparece quando pedes. Foi feito para aprenderes, não para copiares.
2. **Funciona com os meus PDFs?**
   Sim: fichas, exames, sebentas e enunciados. PDFs com texto selecionável dão os melhores resultados. Os digitalizados também funcionam, mas são mais lentos.
3. **Que matérias?**
   Matemática, Física e Química, programação e lógica. Para qualquer texto, podes perguntar sobre a parte que selecionares. Do secundário à universidade.
4. **As respostas estão sempre certas?**
   Nenhuma IA é infalível. O LearnLayer verifica as contas sempre que possível antes de mostrar a resolução. Se algo parecer errado, diz-nos com um clique.
5. **Funciona no Windows, iPad ou telemóvel?**
   Para já, só no Mac (macOS 14 ou mais recente, com Apple Silicon). Inscreve-te na lista para saberes quando chegar ao Windows.
6. **Preciso de internet?**
   Para ler PDFs e fazer revisões, não. As explicações precisam de internet.
7. **O que acontece aos meus dados? Tenho menos de 18 anos.**
   Os PDFs ficam no teu Mac. Para explicar um exercício, enviamos só esse excerto (texto e, se for preciso, a imagem dessa zona) ao modelo de IA, sem o teu nome. Não o guardamos. A conta só tem o teu email. Se tiveres menos de 13 anos, precisas da autorização de um dos pais.
8. **Preciso de uma chave de API ou de outra conta?**
   Não. Está tudo incluído.
9. **O que conta como "uma explicação"?**
   Cada exercício que abres conta como uma, com as pistas e os passos incluídos. Uma pergunta sobre uma figura conta como 5, porque usa um modelo mais forte.
10. **Posso cancelar?**
    Sim, a qualquer momento. Manténs o acesso até ao fim do período pago. Os preços incluem IVA e o pagamento é processado pela Paddle.

**Final CTA**
- PT: **Estuda com alguém ao lado.** Entra na lista de espera e ganha 40% de desconto no primeiro ano.
- EN: **Study with someone beside you.** Join the waitlist and get 40% off your first year.
- Form: email + checkbox "Aceito receber emails sobre o lançamento do LearnLayer" / "I agree to receive emails about LearnLayer's launch" (unticked by default).

---

## 3. Stack

**Framework.** **Astro** (static output, free, `npm run dev` locally).
- Built-in i18n routing: pt-PT at `/` (`<html lang="pt-PT">`), EN at `/en/`.
- `hreflang` alternates, no automatic redirect, and a visible `PT | EN` toggle.
- All strings in `src/i18n/pt.json` and `src/i18n/en.json`, the same rule as the
  app's String Catalog.
- Mock-ups use plain HTML/CSS/SVG plus minimal vanilla JS. No UI framework.

**Hosting.** **Cloudflare Pages**, free tier.

**Waitlist.**
- A Pages Function that writes to **Cloudflare D1** (EU jurisdiction).
- Stores email, locale, consent timestamp and source.
- Runs locally with `wrangler pages dev`, at no cost.
- No third-party newsletter tool until launch emails are needed.

**Analytics.** Cloudflare Web Analytics: cookieless, so no cookie banner is needed.

**Domain.** **learnlayer.app** is primary: it is HTTPS-only and reads as "an app".
- **learnlayer.pt** should redirect to it. A .pt domain needs a Portuguese NIF, which Dinis has.
- Fallback: getlearnlayer.com.
- Check availability only. Do not buy anything yet.

**At launch: waitlist, not download.**
1. A private beta (notarized DMG, Sparkle updates) goes to the first 50 people on the waitlist.
2. The public download opens only after that.

---

## 4. Accounts / Payments / Plans / Usage

**Payments.** **Paddle**, as merchant of record.
- It handles EU VAT/OSS, invoices and refunds, and suits desktop licences.
- Stripe is not a merchant of record, so Dinis would have to file VAT himself.
- Lemon Squeezy has been less stable since Stripe bought it.

**Mac App Store.** Not now. Reasons:
- v2 "Anywhere" needs Accessibility and screen capture with the sandbox off.
- Apple would take a cut of an AI cost that is already significant.

Option to revisit later: a reader-only, sandboxed MAS edition.

**Accounts.**
- **Email magic link** (one-time code), issued by the backend. No passwords.
- Optional Sign in with Apple later.
- The account is just: email, plan, Paddle customer ID, usage counters.

**Backend** (Cloudflare Workers + D1, EU jurisdiction):
- The OpenRouter key lives only in Worker secrets. **The app never sees it.**
- The app sends **structured requests**, never free prompts: kind (explain / hint /
  solve / figure / ask-selection), text excerpt, optional cropped image and locale.
  The server builds the prompt. This stops the proxy being used as a free general LLM.
- Auth uses a short-lived signed token per device, with at most 3 devices per account.
- **Metering:**
  - Opening one exercise costs 1 unit. Its hints and follow-ups are included, so the
    meter never punishes learning.
  - A figure question costs 5 units.
  - Monthly counters live in D1.
  - A hard dollar safety cap per user per month: Free $0.10, Estudante $4.
    Past the cap, the user drops to the cheap model and the app tells them.
  - Rate limits: 20 requests per minute and 150 per day per account.
- OpenRouter is used with **zero-data-retention** routing only. Log usage numbers,
  never content.
- Keep BYOK as a hidden developer setting (the current Keychain path). Do not sell it,
  because it would undercut the paid plan.

**Economics** (measured costs):
- An average text exercise costs about $0.001–0.005.
- Estudante worst case is 60 figure questions at $0.08, about €4.1 a month.
- Paddle takes about 5% + €0.50, so roughly €0.90.
- So a heavy user still leaves margin at €7.99, and a typical user costs about €1.
- **Voice stays out of every plan until its cost per minute is measured.** After that
  it becomes an add-on or part of Época de Exames.

**Privacy / GDPR / legal.** Write in pt-PT and EN before collecting any email.
- **Data:** email, consent, plan, counters. Exercise excerpts pass through and are
  not stored. PDFs never leave the Mac except the excerpt being explained.
- **Subprocessors to list:** Cloudflare, Paddle, OpenRouter and the model providers.
- **Age:** Portugal's digital age of consent is 13, so under-13s need a parent's
  consent. Parents are the payers anyway.
- **Before launch:** check Anthropic's and OpenRouter's terms for apps used by
  under-18s, and add the safeguards they require.
- **Other obligations:**
  - EU AI Act transparency: state clearly that this is AI and can be wrong.
  - Terms: users must have the right to use the PDFs they open.
  - Register the activity with Finanças (CAE for software) and handle Segurança Social.
  - Link the Livro de Reclamações Eletrónico.

**Rollout order**
1. **Now (free):** landing page + waitlist + privacy policy, in this branch.
2. **Dinis:** Apple Developer Program (€99/year) → Developer ID + notarization; register the activity with Finanças.
3. **App:** pt-PT String Catalog. A pt-PT page selling an English-only app reads as bait-and-switch.
4. **Backend proxy:** accounts, metering, ZDR. The app switches from BYOK to the account.
5. **Private beta**, free, for 50 people from the waitlist over 3 weeks. Measure:
   - real cost per user;
   - accuracy, including a "report an error" button in the app.
6. **Paddle checkout + licences.** Founding members get 40% off.
7. **Public launch before February 2027,** ahead of exam season. Then Época de Exames,
   the voice add-on, "Anywhere" and Windows (only if MRR justifies it).

---

## 5. Decisions for Dinis

1. **Pay for the Apple Developer Program (€99/year)?** Required before any paid
   download. Recommended: yes.
2. **Domain:** learnlayer.app (+ learnlayer.pt redirect)? Approve, or propose another name.
3. **Prices:** are Grátis 20/month and Estudante €7,99/€59 OK? Show them now as
   "launch price", or hide them until the beta?
4. **Voice:** "Em breve" at launch (recommended), or a launch feature with its own add-on price?
5. **Who to speak to:** students first with a parents section (recommended), or parents first?
6. **€5 refundable pre-order** to test demand (Contrarian), or waitlist + 40% founding discount only (recommended)?
7. **Mac App Store:** confirm direct sale + Paddle for now.
8. **Business entity:** sell as a sole trader (trabalhador independente) or set up a company? This affects Paddle payouts and the .pt domain.
9. **Confirm the Bastani et al. citation** before it appears on the page.

---

## 6. Implementation checklist for the landing page

- [ ] `landing/` Astro project (static), Node LTS, `npm run dev` works offline.
- [ ] Design tokens as CSS custom properties: palette above, light/dark through `prefers-color-scheme`.
- [ ] Fonts: system stack + self-hosted STIX Two Text woff2. No external font requests.
- [ ] i18n: `pt.json` / `en.json`, routes `/` and `/en/`, `hreflang`, `PT | EN` toggle, `lang` attribute.
- [ ] Sections 1–11 in the order above, with copy taken from §2 verbatim.
- [ ] Hero demo component:
  - [ ] page mock, dim + blur, question lifts left;
  - [ ] steps reveal one by one;
  - [ ] "12 m/s" underlined by an SVG dash animation exactly when its step appears;
  - [ ] orb moves to the figure;
  - [ ] hint → "Mostra-me";
  - [ ] loop, pause on hover;
  - [ ] reduced-motion fallback.
- [ ] Four mini demo panels: data underline, mascot zoom, code block (Dark+ colours), ask-on-selection pill.
- [ ] Notch pill mock for the Revisões section.
- [ ] Pricing cards (3) with "Preço de lançamento" and "IVA incluído". No checkout links yet.
- [ ] FAQ as `<details>` (accessible, no JS).
- [ ] Waitlist form:
  - [ ] Pages Function → D1, with honeypot + rate limit;
  - [ ] unticked consent checkbox;
  - [ ] success and error states in both languages;
  - [ ] local run through `wrangler`.
- [ ] Pages: `/privacidade`, `/termos` (+ `/en/privacy`, `/en/terms`). Footer links to Livro de Reclamações Eletrónico and "Feito em Portugal".
- [ ] No cookies, no third-party scripts. Cloudflare Web Analytics only after deploy.
- [ ] Accessibility:
  - [ ] contrast AA (accent on white is fine for ≥ 18 px or bold; use `#0066CC` for small link text if needed);
  - [ ] keyboard navigation;
  - [ ] `alt`/`aria-label` on mock-ups.
- [ ] Performance: no images heavier than 200 KB, Lighthouse ≥ 95 on mobile.
- [ ] Meta: title/description per language, Open Graph image (static render of the hero demo), favicon from the app icon.
- [ ] Mock-up honesty check: every animated behaviour exists in the current app.
- [ ] Later: swap in or add a real 20-second recording once the notarized build exists.
