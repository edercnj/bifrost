# Uma venda, vários idiomas

A loja pede para autorizar, consultar, confirmar ou desfazer. O Bifrost decide onde executar e preserva a intenção da loja. Só na saída para a adquirente o conector escolhe como representar a operação em mensagens. Trocar o parceiro não deveria exigir reescrever o caixa.

## O caminho até os bytes

```mermaid
flowchart TB
 C["POS · PDV · aplicativo · web"] --> H["Huginn · intenção da venda"]
 H --> R["Rota e perfil fixados na primeira tentativa"]
 R --> T["Tradutor do parceiro"]
 T --> B["b8583 · codificar ou interpretar"]
 B --> F["Enquadrar mensagem e transportar"]
 F --> A["Adquirente ou simulador"]
 A -. resposta .-> F
 F -. corpo completo .-> B
 B -. campos .-> T
 T -. resultado e referências .-> H
 E["Dados EMV quando aplicável"] --> T
```

**Contrato entre camadas.** O domínio define a operação e identifica a compra. O adaptador do parceiro seleciona mensagens, códigos e campos obrigatórios. A b8583 cuida de representação e leitura. O transporte recompõe o quadro. A sessão cuida de conexão, correlação e prazo. O tradutor devolve o código original e o significado, inclusive quando desconhecido. Nenhum erro de interpretação pode virar aprovação ou ausência de cobrança.

## Ano da edição, número de versão e tipo

O livro fornecido, **ISO 8583:2023**, seções 4.1.2.2 e 4.1.2.3, tabela 1, separa o número de versão do identificador de três dígitos. Estes representam classe, função e origem. A edição de 2023 reutilizou o código 2. O algarismo, sozinho, não distingue 2003 de 2023.

| Edição da tabela 1 | Versão | Exemplo com identificador 200 | Tratamento proposto |
|---|---|---|---|
| 1987 | 0 | `0200` | Dicionário de 1987, mais alterações do parceiro |
| 1993 | 1 | `1200` | Dicionário de 1993, mais alterações do parceiro |
| 8583-1 de 2003 | 2 | `2200` | Registrar explicitamente qual edição está em uso |
| 2023 | 2 | `2200` | Vincular edição e revisão das definições mantidas separadamente |

A etiqueta `2021` existe nos anexos de trabalho e no código do projeto. B e F identificam o texto como **ISO/DIS**, uma minuta. O [Huginn](../huginn.html) e a [SPEC-011](../SPEC-011.html) usam ainda `xxx`. Preservar compatibilidade desse formato quando houver consumidor identificado. Criar um perfil explícito para a edição publicada, com representação de rede verificada. Não renomear `BASE_2021` para 2023 sem migrar seus consumidores.

## Como ler uma mensagem de laboratório

`1200 | 3000000000000000 | 003000 | 000000010000` · Separadores apenas para leitura.

O exemplo usa caracteres ASCII, mapa de bits hexadecimal em texto e nenhum cabeçalho. Cada posição ativa informa que o campo correspondente vem no corpo, em ordem. O primeiro bit do mapa primário indica um segundo mapa. Comprimento, unidade, codificação e preenchimento de cada campo vêm do perfil. Não inferir o início do corpo pela aparência dos primeiros dígitos.

1. **Enquadrar.** Reunir fragmentos até o tamanho acordado. Separar duas mensagens no mesmo recebimento. Tratar cabeçalho, tamanho, unidade e inclusão do próprio prefixo como propriedades explícitas.
2. **Identificar.** Escolher o perfil pelo contrato da conexão. Validar versão, tipo, direção e operação permitida. O exemplo `1200` ocupa quatro bytes em ASCII e pode ocupar dois em decimal compactado, se o perfil assim definir.
3. **Percorrer.** Ler mapa primário e secundário quando indicado. Para cada campo fixo ou variável, verificar prefixo, unidade em bytes ou dígitos, limite e bytes restantes. Distinguir binário de sua exibição hexadecimal.
4. **Interpretar.** Aplicar dicionário e subcampos, validar obrigatórios, condicionais e proibidos por direção. Exigir consumo exato do quadro. Rejeitar sobras inesperadas com posição e perfil, sem despejar conteúdo da compra.
5. **Correlacionar.** Distinguir a referência interna da venda, a tentativa de rede e os dados de ligação entre operações. Devolver ao domínio o desfecho e a prova, mantendo a pendência quando faltar evidência.

## Como o perfil muda a confirmação

| Elemento | Laboratório do Bifrost | Cielo TEF do acervo local | Getnet |
|---|---|---|---|
| Escopo da evidência | [SPEC-020](../SPEC-020.html) e [040](../SPEC-040.html) | [SPEC-012, seção 6](../SPEC-012.html) e mapa de bits, linha 361 | Hipótese da conversa, sem manual contratual confirmado |
| Tipo financeiro | `1200/1210` no cenário de 1993 | O material usa `1200/1210`. Não prova todas as versões comerciais. | Verificar produto, canal e revisão antes de escolher 1987 ou outra edição. |
| Confirmação | `1202` pretendida na SPEC-040 | Indicativo de envio de `1204` no mapa | Em aberto |
| Resposta positiva | `00` no cenário local | `000` no campo 39 do perfil documentado | Em aberto |
| Dados de chip | Campo 55 no exemplo genérico | A SPEC-012 descreve 62/05 e 62/07 para envio e retorno EMV | Em aberto |

**Consequência.** A notação `X202` é um atalho do acervo. Trocar apenas o primeiro dígito não converte uma confirmação entre os dois perfis. Nem todos os parceiros terão a mesma consulta, prazo, via de comprovante ou comportamento sem confirmação. Registrar como “não homologado” toda capacidade sem prova. Não ativar um parceiro por semelhança de numeração.

## Identidades diferentes para problemas diferentes

- **Compra A17.** Estável do pedido à devolução. Pertence ao vínculo da loja, independe da versão do mapa e acompanha a consulta.
- **Comando C1.** Distingue uma confirmação de uma autorização e de uma devolução. Enviar C1 novamente não cria outra ação.
- **Troca de mensagens.** O anexo F descreve a associação do pedido e da resposta pelo número de rastreio da troca (STAN). No conector, delimitar também parceiro, sessão ou janela e referências exigidas pelo perfil. O número pode se repetir.
- **Ciclo da transação.** Vincular mensagens posteriores mediante os elementos estáveis previstos no perfil. Persistir a correspondência com A17. O anexo F distingue essa relação da associação entre duas mensagens. Não usar STAN sozinho como chave de compra.

## Como homologar uma nova revisão

Versionar um manifesto por parceiro, produto, canal, ambiente e vigência. Ele contém edição de base, revisão do manual, cabeçalho, codificações, campos por mensagem, repetição, correlação, consulta, confirmação, comprovante, desfazimento, devolução e regra de silêncio. O contrato de [gestão de dialetos](../SPEC-044.html) é o ponto de partida.

Para cada operação, exigir um vetor independente de entrada e saída, um erro conhecido e um caso tardio. Repetir decodificação e recodificação byte a byte. Um teste circular sozinho pode esconder o mesmo erro nas duas pontas. Comparar com exemplos aprovados pelo parceiro. Ativar primeiro para uma loja sintética. Para voltar, retirar o perfil das compras novas e manter a versão anterior de cada compra em aberto.

## Roteiro para os oito manuais recebidos

Documentos lidos diretamente dos arquivos em `Documents/EMV`. Os identificadores são os 12 primeiros caracteres do SHA-256 local. O guia traz uma síntese de aplicação, sem reproduzir os manuais.

| Fonte | Uso no desenvolvimento | Prova a exigir |
|---|---|---|
| EPUB ISO 8583:2023 · `f1bb4fc57206` | Seções 4 e 5, estrutura, repetição, mapas, tipos e codificação. Anexo A, mudanças. | Verificar fronteira entre versão, identificador e mapa. |
| B · `c996e9a83671` | Símbolos, tamanho, alinhamento e preenchimento | Vetores com zeros à esquerda, limites e campos variáveis |
| D · `87852d485c5d` | Listas de códigos, inclusive tabelas D.17 e D.18 | Distinguir código conhecido, particular do perfil e desconhecido |
| F · `fa4230fad724` | Associação de mensagem e vínculo do ciclo de vida | Repetição, resposta fora de ordem e STAN reutilizado em outra sessão |
| G · `6cd80f272d52` | Exemplos informativos de lotes | Apenas consulta histórica. Não incluir liquidação. |
| H · `39fa3802b6a7` | Exemplos informativos de transferência de arquivos | Tratar separadamente de compras em tempo real, se contratado. |
| I · `37469d40bfe2` | Transparência de dados binários | Preservar zero e bytes não imprimíveis sem conversão textual implícita |
| J · `65876e3c8996` | Interoperabilidade com versões anteriores | Ativar remapeamentos somente no perfil que os contratou |

**Limite documental.** C e E existem como transcrições históricas no acervo `v3/referencias/iso8583`. Não estavam entre os oito originais anexados. A edição publicada remete a definições mantidas separadamente. Antes de congelar o dicionário, conferir a revisão aplicável com a [agência indicada pela ISO](https://www.iso.org/maintenance_agencies.html) e o contrato da adquirente.
