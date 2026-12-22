# O que vem do cartão

A aplicação que lê o cartão e o conector que fala com a adquirente têm tarefas diferentes. O Bifrost precisa saber quais dados recebeu, como preservá-los e onde encaixá-los na mensagem de cada parceiro.

## Do leitor à resposta

```mermaid
sequenceDiagram
    participant L as Aplicação e leitor
    participant C as Cliente integrado
    participant H as Huginn
    participant A as Adquirente
    L->>C: Resultado da leitura e dados EMV
    C->>H: Autorizar com modo de entrada
    H->>H: Validar estrutura e perfil
    H->>A: Empacotar no campo contratado
    A-->>H: Decisão e dados de retorno quando previstos
    H-->>C: Decisão, dados da via e retorno do chip
    C->>L: Concluir interação se aplicável
    C->>H: Confirmar após finalizar a venda
```

O componente de leitura executa a interação com cartão ou dispositivo conforme sua especificação. O PDV acompanha a jornada. O gateway preserva os dados necessários e valida o que está no contrato. Não pressupor o mesmo encerramento para [chip com contato](https://www.emvco.com/emv-technologies/emv-contact-chip/) e [aproximação](https://www.emvco.com/emv-technologies/emv-contactless-chip/). Uma compra web digitada não tem essa leitura.

## Um exemplo de nove bytes

```text
9F 02   06   00 00 00 01 00 00
└ tag   └ n  └ seis bytes de valor
```

No exemplo didático da tag `9F02`, o identificador ocupa dois bytes. `06` dá o comprimento em bytes do valor. Interpretar os seis bytes como doze dígitos decimais compactados resulta em 10000 unidades menores. Com BRL e duas casas, são R$ 100,00. A moeda e o expoente não são determinados pela tag sozinha. O exemplo não representa uma transação completa. [Campos usados pelo Huginn, seção 4.7](../huginn.html).

**Leitura BER-TLV proposta.** Ler o identificador completo, incluindo continuações quando indicadas. Interpretar o comprimento definido, curto ou longo, validar limites antes de avançar e consumir exatamente o número de bytes anunciado. Para valores construídos, respeitar a fronteira do contêiner e limitar profundidade. Preservar bytes, ordem e ocorrências conforme o contrato. Uma estrutura com campo repetido não deve virar silenciosamente um dicionário que guarda apenas o último valor.

| Dado | Tratamento esperado | Caso a exercitar |
|---|---|---|
| `9F02` e `5F2A` | Conferir valor e moeda contra o pedido conforme a operação. | Valor divergente, moeda incompatível e comprimento truncado. |
| `9F26` | Preservar o criptograma como binário opaco. | Zeros iniciais, bytes não imprimíveis e tamanho incompatível. |
| `91`, `71` e `72` | Encaminhar dados de autenticação e instruções de retorno quando previstos. | Retorno ausente, múltiplas instruções e ordem preservada. |
| Campo externo do parceiro | Distinguir o contêiner proprietário de uma sequência de tags EMV. | Mesmo conteúdo EMV em `55` e no subcampo previsto da [SPEC-012](../SPEC-012.html). |

## O que precisa de versão

O catálogo da EMVCo identifica [Book 3, Application Specification, v4.4](https://www.emvco.com/documents-search/?post_id=80375&type=specifications) para contato. O download completo exige acesso no catálogo consultado. Não se presume que esse livro cubra todos os kernels de aproximação. Registrar livro, boletins aplicáveis, kernel, versão do leitor e perfil da adquirente na matriz de ensaio. Os exemplos de tags acima vêm do acervo Bifrost. Validar o detalhe normativo vigente antes de certificar.

A carga de aplicações, chaves públicas e faixas de cartões segue a [SPEC-032](../SPEC-032.html). Testar uma atualização interrompida e o retorno à última configuração íntegra. Observar o identificador da versão usada em cada caso sem registrar o conteúdo bruto da compra.

## Pinpad ABECS na venda com várias adquirentes

A filial 05 aceita a mesma aplicação em duas redes, cada uma com seus limites. O pinpad combina parâmetros durante a seleção e usa a rede escolhida para continuar. O [anexo da SPEC-032](../../fase-3-control-plane/pinpad-abecs.md) detalha a carga, os comandos e os ensaios de interrupção. A edição HTML incorpora o anexo neste capítulo.

[Manuais TEF e ABECS](../../referencias/tef-pinpad/README.md)
