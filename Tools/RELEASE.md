# Release da app (DMG assinado e notarizado)

`Tools/release.sh` gera o DMG que os alunos descarregam, fora da Mac App Store. Corre no Mac, a partir da raiz do repositório:

```bash
Tools/release.sh                 # build completa: assina, notariza e agrafa
Tools/release.sh --no-notarize   # só assina e cria o DMG, para testar no teu Mac
```

No fim ficam em `build/release/`:

- `LearnLayer-<versão>.dmg`: o ficheiro para a página de download.
- `LearnLayer-<versão>.zip`: a app já agrafada, para as atualizações automáticas (Sparkle).

O script mostra o tamanho e o SHA-256 dos dois. `build/` está no `.gitignore`.

## O que tens de fazer uma vez

1. **Apple Developer Program.** Inscreve-te em [developer.apple.com/programs](https://developer.apple.com/programs) (99 USD/ano). A equipa do projeto é `WAQNK4TSVG`.
2. **Certificado Developer ID Application.** No Xcode: Settings › Accounts › a tua conta › Manage Certificates › `+` › **Developer ID Application**. Fica no Porta-chaves de sessão. Confirma com:

   ```bash
   security find-identity -v -p codesigning | grep "Developer ID Application"
   ```

3. **Perfil do notarytool.** Cria uma palavra-passe específica da app em [account.apple.com](https://account.apple.com) › Iniciar sessão e segurança › Palavras-passe específicas de apps. Depois, uma vez:

   ```bash
   xcrun notarytool store-credentials learnlayer-notary \
     --apple-id <o-teu-apple-id> --team-id WAQNK4TSVG
   ```

   O comando pede a palavra-passe e guarda-a no Porta-chaves. O script só usa o nome do perfil (`learnlayer-notary`); a palavra-passe nunca fica no repositório nem no histórico do terminal.

4. **Modelo de fórmulas (opcional).** `Tools/fetch-mathocr-model.sh`, para a build levar o leitor de fórmulas local. Sem ele a app lê as fórmulas na nuvem, e o script avisa.

## O que o script faz

1. `xcodebuild archive` em Release, com o Hardened Runtime ligado e carimbo de tempo seguro (os dois são obrigatórios para a notarização). O Hardened Runtime também está ligado na configuração Release do projeto, por isso um Archive feito no Xcode dá o mesmo resultado.
2. `xcodebuild -exportArchive` com o método `developer-id`.
3. Verifica a assinatura: Developer ID, Hardened Runtime, e que não ficou o entitlement de depuração `get-task-allow`.
4. Envia a app ao serviço de notarização da Apple (`notarytool submit --wait`) e agrafa o ticket (`stapler staple`). Se a Apple recusar, mostra o relatório da Apple.
5. Cria o DMG (a app e um atalho para Aplicações), assina-o, notariza-o e agrafa-o.
6. Confirma com o Gatekeeper (`spctl`) que a app e o DMG abrem noutro Mac.

## Antes de publicar uma versão

- Sobe `MARKETING_VERSION` (ex.: 1.2) e `CURRENT_PROJECT_VERSION` (número inteiro, sempre a subir) no target LearnLayer. O Sparkle compara o `CURRENT_PROJECT_VERSION`.
- Faz commit de tudo: o script recusa correr com alterações por guardar (`--allow-dirty` ignora isto).
- A build Release fala com `https://api.getlearnlayer.com` (`AIGateway.productionBase`). Enquanto esse domínio não existir, uma build Release instalada não consegue pedir explicações. Muda o endereço no código, ou compra o domínio, antes de dar o DMG a alguém.
- Abre o DMG num Mac que nunca teve a app (ou numa conta de utilizador nova) e confirma que abre sem avisos.

## Problemas comuns

- **`no 'Developer ID Application' certificate`**: falta o passo 2, ou o certificado é de outra equipa.
- **`notarytool profile … not found`**: falta o passo 3, ou a palavra-passe da app foi revogada. Volta a correr o `store-credentials`.
- **A Apple recusa com «The executable does not have the hardened runtime enabled»** num binário dentro da app: é uma framework que não foi assinada de novo. Manda-me o relatório que o script mostra.
- **O microfone deixa de funcionar na build Release**: o Hardened Runtime precisa da exceção de entrada de áudio. Já está ligada no projeto (`ENABLE_RESOURCE_ACCESS_AUDIO_INPUT = YES`); confirma com `codesign -d --entitlements - build/release/export/LearnLayer.app` que aparece `com.apple.security.device.audio-input`.

## Atualizações automáticas (Sparkle)

A app usa o [Sparkle](https://sparkle-project.org) para se atualizar sozinha. As novas versões descarregam-se em segundo plano e instalam-se quando o aluno fecha a app, sem janelas. Também há **LearnLayer › Check for Updates…** no menu.

O atualizador fica **desligado** até haver uma chave pública em `Config/DocumentTypes.plist` (`SUPublicEDKey`). Numa build Debug está sempre desligado.

### Uma vez

1. Compila a app uma vez no Xcode, para o pacote do Sparkle ser descarregado.
2. Gera as chaves (a privada fica no teu Porta-chaves e nunca sai de lá):

   ```bash
   "$(find ~/Library/Developer/Xcode/DerivedData -path '*artifacts/sparkle/Sparkle/bin/generate_keys' | head -1)"
   ```

   Copia a chave pública que o comando mostra para `SUPublicEDKey` em `Config/DocumentTypes.plist` e faz commit. **Guarda uma cópia da chave privada** (o mesmo comando com `-x ficheiro` exporta-a) num sítio seguro, fora do repositório. Sem ela não consegues publicar mais atualizações para quem já tem a app.
3. No Cloudflare, cria um bucket R2 `learnlayer-downloads` e liga-lhe o domínio público `downloads.getlearnlayer.com` (R2 › o bucket › Settings › Custom Domains). É daqui que vêm o DMG, os zips das atualizações e o `appcast.xml`. Se escolheres outro endereço, muda `SUFeedURL` em `Config/DocumentTypes.plist` antes da primeira versão, porque as cópias instaladas procuram sempre esse endereço.
4. No `backend/wrangler.toml`, `DOWNLOAD_URL = "https://downloads.getlearnlayer.com/LearnLayer.dmg"`. A página /download passa a mostrar o botão.

### Em cada versão

```bash
Tools/release.sh            # DMG e zip agrafados em build/release/
Tools/make-appcast.sh       # junta a versão nova ao appcast.xml e assina-a
```

O `make-appcast.sh` mostra os comandos `wrangler r2 object put` para enviar os ficheiros. Envia primeiro os zips e o DMG, e só no fim o `appcast.xml`.
