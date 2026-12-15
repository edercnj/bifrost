# O que a b8583 já permite provar

Há código aproveitável. A revisão de `master` consultada no [GitHub](https://github.com/bifrost-project/b8583/tree/2652ee8019229eb9cc47c945253cd384cce5b885) é `2652ee8`. O diretório local estava em `0dbd351` e não havia diferença em `src/main` entre essas duas revisões. O projeto declara `0.1.0-SNAPSHOT` no POM. A consulta não comprova publicação em um registro de pacotes.

**Atualização do ensaio.** A [correção da biblioteca](https://github.com/bifrost-project/b8583/pull/25) em `a5eecb4` mantém `200` no perfil compacto e exige `BASE_2021_PREFIXED` para `2200`. Os dois preservam os campos 3 e 4 nos vetores de teste. Tentar escrever quatro dígitos no perfil compacto agora gera erro explícito. A [correção do simulador](https://github.com/bifrost-project/authorizer-simulator/pull/37) em `f500123` mantém três dígitos na entrada e na saída do perfil compacto. O exemplo abaixo reproduz o defeito na revisão antiga. O teste atualizado está em [MtiWidthTest.java](https://github.com/bifrost-project/b8583/blob/a5eecb47059794daa679a829a303053ce42f9336/src/test/java/com/bifrost/b8583/pack/MtiWidthTest.java).

## Uma falha reproduzida

Em `2652ee8`, o perfil `BASE_2021` aceita escrever `2200`. Ao ler os mesmos bytes, recupera `220` e perde os campos 3 e 4. Essa assimetria é demonstrável sem assumir qual edição comercial deveria ser suportada.

| Perfil do código | Entrada | Leitura | Operação e valor | Resultado |
|---|---|---|---|---|
| BASE_1987 | 0200 | 0200 | 3000 e 10000 | Preservados |
| BASE_1993 | 1200 | 1200 | 3000 e 10000 | Preservados |
| BASE_2021 | 200 | 200 | 3000 e 10000 | Preservados |
| BASE_2021 | 2200 | 220 | Ausentes | Falha |

O [teste em Java](../provas/Verifica.java) usa apenas dois campos sintéticos. A primeira comparação literal encontrou remoção do preenchimento com zeros nos campos numéricos. A verificação final compara os valores normalizados, o tipo, os campos presentes e os bytes da recodificação. [Saída completa](../provas/resultado.txt). O processo terminou com código 1 por um caso falho em quatro. Na reprodução inicial foi executado apenas o ensaio isolado.

## Por que o mapa muda de lugar

- [IsoVersion.java](https://github.com/bifrost-project/b8583/blob/2652ee8019229eb9cc47c945253cd384cce5b885/src/main/java/com/bifrost/b8583/dialect/IsoVersion.java#L76-L105) aceita três ou quatro dígitos no perfil 2021 e declara largura de leitura três.
- [IsoPacker.java](https://github.com/bifrost-project/b8583/blob/2652ee8019229eb9cc47c945253cd384cce5b885/src/main/java/com/bifrost/b8583/pack/IsoPacker.java#L112-L118) escreve conforme o comprimento do valor convertido. [IsoUnpacker.java](https://github.com/bifrost-project/b8583/blob/2652ee8019229eb9cc47c945253cd384cce5b885/src/main/java/com/bifrost/b8583/unpack/IsoUnpacker.java#L87-L105) lê a largura do perfil.
- Com `2200` o quarto dígito passa a fazer parte do mapa seguinte. O teste demonstra a perda no par específico de operações. Não permite concluir que uma venda real foi afetada.

## Como reproduzir fora do projeto

Com JDK 21, na raiz da pasta v3/guia, apontar `REPO` para o clone local e `SLF` para o arquivo da dependência. O ensaio usa uma pasta temporária exclusiva e não altera a biblioteca.

```sh
REPO=../../../b8583
SLF="$HOME/.m2/repository/org/slf4j/slf4j-api/2.0.20/slf4j-api-2.0.20.jar"
D=$(mktemp -d)
git -C "$REPO" archive 2652ee8019229eb9cc47c945253cd384cce5b885 src/main/java | tar -xf - -C "$D"
find "$D/src/main/java" -name '*.java' > "$D/list"
javac -proc:none --module-path "$SLF" -d "$D/classes" @"$D/list"
javac -proc:none -cp "$D/classes:$SLF" -d "$D/test" provas/Verifica.java
java -cp "$D/classes:$D/test:$SLF" Verifica
```

## Critério para uma correção futura

Preservar o perfil de três posições já usado. Rejeitar entradas incompatíveis antes de escrever ou criar um perfil separado com largura explícita e simétrica. Validar o tipo completo contra a edição contratada. Um quinto vetor precisa vir de fonte independente, com mensagem e mapa previstos em bytes, para evitar que o leitor e o escritor concordem no mesmo erro. Revisar também o consumidor no simulador antes de alterar a API pública.
