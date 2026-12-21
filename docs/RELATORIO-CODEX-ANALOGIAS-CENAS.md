# Cenas de analogia em cinco planos

A seleção passou de 19 para **90 das 91 cenas**. Os [nove lotes](analogias/README.md#lote-1) documentam as 71 integrações e incluem os vídeos. Cada referência tem cinco frases de até oito palavras, um limite no quarto plano e uma resposta no último. As respostas foram verificadas em português e inglês.

## O que falta

O contador binário (`odometer-binary`) ficou fora do oitavo lote. Os discos parecem iguais depois de rodar. Sem algarismos, perde-se a passagem de uma unidade para a posição seguinte. Uma solução a experimentar é uma patilha de duas posições por bit. O catálogo conserva a cena original. As poses finais e o ficheiro de assinaturas ficaram intactos.

A revisão visual usou fotogramas dos cinco planos dos vídeos locais, com a frase em português e sem áudio. Os 71 MP4 abrem e duram entre 11 e 13 segundos. O movimento mostra, por exemplo, a junção dos afluentes ou o encaixe das caixas. A frase identifica o acontecimento histórico ou as classes representadas. A compreensão em três segundos sem texto continua por medir com alunos.

## Alcance da verificação

Usei as perguntas de cobertura e as fichas locais. Completei tópicos com dados explícitos do catálogo e escrevi exercícios de treino quando faltava um enunciado completo. Nem todas as perguntas são transcrições de exames nacionais. A contagem métrica segue a resolução fornecida. O exemplo das caixas exige inclusão total. Os testes das variantes complementam os vídeos da variante de referência.

As verificações correram numa cópia da app sem o ficheiro pessoal `core/problems/zzprobe.test.ts`, também excluído na linha de comando do Vitest. Rust correu em `app/src-tauri`. Os testes cobrem a seleção e reparação de guiões, os resultados, o estilo calmo, as poses e os limites de desenho. O Vite avisou que há ficheiros gerados acima de 500 kB.

## Resultados finais

Passaram 4 865 testes Vitest, com 12 ignorados, e 26 testes Rust. Também passaram typecheck, lint, build, cargo fmt e clippy com avisos tratados como erros. A soma de JavaScript e CSS comprimidos com gzip de nível 9 passou de 1 506 458 para 1 508 263 bytes nesta ronda. Face à referência 33e0301, o acréscimo é de **119 436 bytes**. Sobram 564 bytes até ao limite de 120 000.

## Validação pelo Dinis

O trabalho local custou **0 USD**. Para avaliar a sincronização com a voz real e a escolha espontânea de uma analogia pelo modelo, falta uma sessão ao vivo no Windows. Essa sessão pode ter custos. Sugiro experimentar a fila, a elasticidade e a métrica, incluindo movimento reduzido e alto contraste. Para medir a leitura visual, mostrar primeiro três segundos sem legenda e pedir ao aluno que descreva o que mudou.
