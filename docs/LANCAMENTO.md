# Lançar a app: o que liga cada parte da release

A release (`.github/workflows/release.yml`) já constrói e publica o instalador do Windows e o DMG do Mac a cada tag
`v…`. Cada parte abaixo liga-se sozinha quando as definições existirem no repositório (GitHub › Settings › Secrets and
variables › Actions). Sem elas, a release continua a sair, mas sem essa parte. A ordem é a recomendada.

O servidor de produção tem o seu próprio guia, no repositório `LearnLayer`: `docs/LANCAMENTO-PRODUCAO.md`.

## 1. Servidor da app (feito)

Desde 5 de dezembro de 2026, as releases falam com a produção (`https://api.getlearnlayer.com` e
`https://getlearnlayer.com`). Para uma build contra o servidor de teste, define as variáveis do repositório
`LEARNLAYER_BUILD_API_BASE` e `LEARNLAYER_BUILD_SITE_BASE` com `https://learnlayer-api-test.dinnisz.workers.dev`
e apaga-as depois.

## 2. Atualizações automáticas (feito a 2026-12-05)

Feito: a chave está em `~/.tauri/learnlayer-updates.key` no Mac do Dinis, a palavra-passe no Porta-chaves
(«LearnLayer updater key password») e os três valores no GitHub. A v0.1.1 é a primeira release com atualizações.
Para refazer noutro computador:

```bash
bash scripts/setup-updater-keys.sh
```

O script cria o par de chaves das atualizações no teu Mac (pede uma palavra-passe) e guarda no GitHub a chave privada,
a palavra-passe e a chave pública. A partir da release seguinte, a release leva também:

- `LearnLayer-Windows-Setup.exe.sig`, `LearnLayer-Mac.app.tar.gz` e `.sig`: os pacotes de atualização assinados;
- `latest.json`, que as apps instaladas leem em
  `https://github.com/Dinnisz/LearnLayer-releases/releases/latest/download/latest.json` ao arrancar e de 6 em 6 horas. O repositório chamava-se `learnlayer-windows` até 5 de dezembro de 2026; o GitHub redireciona o
  nome antigo, por isso nunca cries um repositório novo com esse nome.

A app descarrega a versão nova, confirma a assinatura e mostra «Reiniciar para atualizar» (`src-tauri/src/updates.rs`).

**Importante:** a v0.1.0 que já está publicada não tem as atualizações ligadas, por isso quem a instalou tem de
descarregar a próxima versão à mão uma vez. A partir daí, as seguintes chegam sozinhas.

Copia `~/.tauri/learnlayer-updates.key` e a palavra-passe para um gestor de palavras-passe. Se se perderem, as apps já
instaladas deixam de poder receber atualizações.

## 2b. Repositório público dos instaladores (o código é privado)

O `Dinnisz/LearnLayer` é privado, por isso os instaladores, os pacotes de atualização e o `latest.json` são publicados
também numa release do repositório público `Dinnisz/LearnLayer-releases` (só ficheiros, sem código). O site
(`landing/src/downloads.ts`) e as apps instaladas leem de lá. Uma vez:

1. Cria o repositório público **Dinnisz/LearnLayer-releases** com um README (github.com/new, «Add a README»).
2. Cria um token em github.com › Settings › Developer settings › Fine-grained tokens: só o repositório
   `LearnLayer-releases`, permissão **Contents: Read and write**, validade de 1 ano.
3. Guarda-o no `Dinnisz/LearnLayer` como segredo `RELEASES_TOKEN` (`gh secret set RELEASES_TOKEN --repo Dinnisz/LearnLayer`).

Sem o segredo, a release fica só no repositório privado (com um aviso no Actions). Copia-a à mão, num computador com o
`gh` autenticado:

```bash
TAG=v0.1.1; mkdir -p /tmp/rel && gh release download $TAG --repo Dinnisz/LearnLayer --dir /tmp/rel --clobber
gh release create $TAG /tmp/rel/* --repo Dinnisz/LearnLayer-releases --title "LearnLayer $TAG" --latest \
  --notes "$(gh release view $TAG --repo Dinnisz/LearnLayer --json body -q .body)"
```

## 3. Assinatura e notarização no Mac

Precisa do Apple Developer Program (99 USD/ano). Depois:

1. Em developer.apple.com › Certificates, cria um **Developer ID Application**. Instala-o no Mac e exporta-o do
   Porta-chaves como `.p12`, com palavra-passe.
2. Em appleid.apple.com, cria uma palavra-passe específica para apps.
3. Guarda estes segredos no repositório:

| Segredo | Valor |
| --- | --- |
| `APPLE_CERTIFICATE` | `base64 -i certificado.p12 \| pbcopy` e cola |
| `APPLE_CERTIFICATE_PASSWORD` | A palavra-passe do `.p12` |
| `APPLE_SIGNING_IDENTITY` | O nome do certificado, por exemplo `Developer ID Application: Nome (TEAMID)` |
| `APPLE_ID` | O email da conta Apple Developer |
| `APPLE_PASSWORD` | A palavra-passe específica para apps |
| `APPLE_TEAM_ID` | O Team ID (10 carateres) |

Com `APPLE_CERTIFICATE` presente, a release assina com o Developer ID, notariza e agrafa. As notas da release deixam de
dizer «Abrir mesmo assim».

## 4. Assinatura no Windows

Com o Azure Trusted Signing (a conta Azure é tua e tem custo mensal), guarda estes segredos: `AZURE_SIGNING_ENDPOINT`,
`AZURE_SIGNING_ACCOUNT`, `AZURE_SIGNING_PROFILE`, `AZURE_CLIENT_ID`, `AZURE_CLIENT_SECRET` e `AZURE_TENANT_ID`. A release
instala o `trusted-signing-cli` e assina o `LearnLayer.exe` e o instalador. Sem eles, o SmartScreen avisa.

<<<<<<< HEAD
### Microsoft Store (MSIX)

A Store assina o pacote, por isso não é preciso certificado e não há avisos. O Azure só aceita particulares dos Estados
Unidos e do Canadá.

1. O nome LearnLayer está reservado no Partner Center (Store ID `9PDJ0SD7V58N`, desde 2026-12-29; a reserva perde-se se a
   app não for enviada em três meses). A identidade está em `.github/workflows/msix.yml`; as variáveis do repositório
   `MSIX_NAME`, `MSIX_PUBLISHER`, `MSIX_PUBLISHER_NAME` e `MSIX_DISPLAY_NAME` substituem-na, se um dia mudar.
2. Em GitHub › Actions, corre «Microsoft Store package». Constrói o pacote, instala uma cópia de teste e abre-a.
3. Descarrega o artefacto `msix-store` e carrega o `LearnLayer.msix` no Partner Center.

A Store não aceita versões que comecem por 0: a 0.1.4 vai como 1.1.4.0 (`app/scripts/msix.mjs`). Esta versão não leva o
atualizador da app, porque é a Store que a atualiza.

=======
>>>>>>> 1aa00d05 (Version 0.1.4)
## 5. Publicar uma versão

1. Sobe a versão em `package.json`, `src-tauri/tauri.conf.json` e `src-tauri/Cargo.toml` (as três iguais).
2. Faz merge no `main` e cria a tag:

```bash
git tag v0.2.0 && git push origin v0.2.0
```

3. Confirma em GitHub › Actions › Release que os três trabalhos ficaram verdes e que a release tem os ficheiros.

## 6. Erros da app

As builds de release enviam os erros inesperados de cada janela para `https://api.getlearnlayer.com/v1/client-errors`, no
máximo 5 por janela e cada mensagem uma vez (`ui/errorReporter.ts`). Vão sem texto das perguntas. Estão nos Workers Logs
da Cloudflare, com `event = "client.error"`. As builds de desenvolvimento não enviam nada.
