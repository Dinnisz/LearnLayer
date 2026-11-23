# A1 medido no Mac (23 nov 2026, à noite)

O relatório do Mac dizia que o ⌥-clique lia um ponto 40–60 pt acima do clique. Medi-o no MacBook Air, com o
Pré-visualização e cliques sintéticos em coordenadas exatas (CGEvent com ⌥, no ponto calculado a partir do OCR da
janela), na versão testada nesse dia (38fa579) e na nova.

- **A imagem da janela bate com o ecrã:** o OCR da captura `screencapture -l -o` e o de uma captura do ecrã na mesma
  moldura dão as linhas nos mesmos sítios (diferença ≤ 1 pt).
- **A passagem ecrã → PDF está certa:** com as linhas lidas e o PDF, cada linha do ecrã cai na sua linha da página
  (resíduo do ajuste 0,6 pt). MatA p. 3 (só a página e o exame inteiro a rolar) e Filosofia p. 6.
- **Ao vivo, todos os cliques abriram a pergunta certa:** MatA 1, 2.1, 2.2 (na linha do número, junto à margem de
  baixo), 2.3 (segunda linha), 12 (na fórmula e em «Determine…»); Filosofia 13, 14 (terceira linha), 15; FQA 5.2 no
  visor da Figura 4 com as opções (C) e (D) fora da janela (lida pelo PDF, 525 caracteres, com as quatro opções);
  EDO do CDI3, (a) e (b).
- **Conclusão:** o desvio vinha das coordenadas dos cliques sintéticos do teste, não da app. O C1 (FQA 5.2) também não
  se reproduz com o clique no sítio certo.

**O que se corrigiu:** um clique no espaço em branco logo acima de uma alínea (a metade mais perto dela) abria o
enunciado do grupo ou, na versão de 38fa579, uma leitura pelo ecrã com a 2.1 e a 2.2 misturadas. Agora abre essa
alínea. Teste: `core/anywhere/clickAboveLabel.test.ts`, com o PDF real.

Custo: 0 € de API (só leitura, sem resolver).
