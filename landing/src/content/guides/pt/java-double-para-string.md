---
title: "Java: porque «String label = avg» não compila e como converter double em String"
metaTitle: "Java: converter double em String e o erro de compilação"
description: "«incompatible types: double cannot be converted to String»: o que significa, três formas de corrigir e a divisão inteira que se esconde ao lado."
updated: 2026-12-27
group: exercises
order: 7
translation: java-double-to-string
---

> Que linha deste código não compila? Explica o erro e corrige-o.

```java
int[] scores = {72, 88, 94};
int total = 0;
for (int i = 0; i < scores.length; i++) {
    total += scores[i];
}
double avg = total / scores.length;
String label = avg;
System.out.println("Average: " + label);
```

**Resposta:** a linha `String label = avg;`. O Java não converte um `double` em `String` numa atribuição. Corrige-se com `String label = String.valueOf(avg);`.

![A resolução no LearnLayer: a linha com erro riscada, a correção com String.valueOf e os passos da explicação.](/guides/java-compile-error.webp)

## O que diz o compilador

```text
error: incompatible types: double cannot be converted to String
```

O Java verifica os tipos antes de o programa correr. A variável `avg` é um `double` e `label` é uma `String`. Como não há conversão automática entre os dois, o programa nem chega a arrancar. É um erro de compilação, não de execução.

## Três formas de converter

```java
String a = String.valueOf(avg);          // "84.0"
String b = Double.toString(avg);         // "84.0"
String c = String.format("%.2f", avg);   // duas casas decimais
```

Usa `String.format` quando queres controlar as casas decimais. O separador depende da língua do sistema: num computador em português pode sair uma vírgula.

## Então porque é que «"Average: " + avg» funciona?

Porque o operador `+` com uma `String` de um dos lados junta texto, e aí o Java converte o outro lado sozinho. Numa atribuição simples não há `+`, por isso não há conversão.

## O segundo erro, que o compilador não apanha

Depois de corrigido, o programa escreve `Average: 84.0`. Mas a média de 72, 88 e 94 é 84,67.

O problema está em `total / scores.length`. Os dois são `int`, logo o Java faz a divisão inteira, 254 / 3 = 84, e só depois guarda o resultado num `double`. Para manter as casas decimais, converte antes de dividir:

```java
double avg = (double) total / scores.length;
```

## Como não cair nisto outra vez

- Lê a mensagem de erro da esquerda para a direita: «tenho isto, querias aquilo».
- Antes de uma divisão, pergunta de que tipo são os dois números.
- Confirma o resultado à mão com um exemplo pequeno. O compilador só apanha erros de tipos, não de contas.
