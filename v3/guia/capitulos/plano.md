# A ordem para construir

A primeira demonstração deve mostrar uma venda autorizada, a segunda requisição de confirmação e a recuperação do comprovante depois de uma interrupção. A segunda demonstração deve mover só quem está causando o problema. São as duas provas que justificam a plataforma.

## O que pode esperar

Começar com cliente sintético, uma Cell e um simulador. Uma segunda Cell e uma área de quarentena entram para provar isolamento. Um ambiente simulado não comprova independência física. Multi-cloud, console completo e expansão de produtos entram depois de validar as decisões mais caras de desfazer.

## O que pode nascer em paralelo

```mermaid
flowchart TB
    A["01 · Contrato da venda"] --> B["02 · Ambiente mínimo"]
    A --> C["03 · Biblioteca b8583"]
    B --> D["04 · Simulador"]
    C --> D
    D --> E["05 · Autorizar"]
    E --> F["06 · Confirmar"]
    F --> G["07 · Consultar e recuperar"]
    G --> H["08 · Provar os canais"]
    B --> I["09 · Identidades"]
    I --> J["10 · Cadastro e regras"]
    I --> K["11 · Infraestrutura"]
    H --> L["12 · Descoberta e mudança de destino"]
    J --> L
    K --> L
    L --> M["13 · Quarentena"]
    M --> N["14 · Evacuação"]
    L --> O["15 · Falhas parciais"]
    N --> P["16 · Homologar um parceiro"]
    O --> P
    P --> Q["17 · Reserva e captura"]
    P --> R["18 · Outros produtos"]
```

**Caminho que condiciona a primeira demonstração.** Definir os contratos, preparar ambiente e biblioteca em paralelo, juntar os dois no simulador e só então exercitar o gateway. A integração sintética dos canais permite começar a provar o produto sem aguardar infraestrutura multi-cloud.

**Segunda frente.** Assim que houver ambiente mínimo, iniciar confiança, depois cadastro e capacidade em paralelo. O encontro com a primeira frente ocorre na OP12, quando o destino passa a ser resolvido com uma identidade real do ambiente de teste.

**Último encontro.** Quarentena e recuperação de falhas parciais podem evoluir em paralelo com ambientes de ensaio separados. Evacuação depende da capacidade de conter e realocar. O ensaio do parceiro precisa das duas frentes. Este é um grafo de precedência. Prazo e caminho crítico em dias dependem de estimativas ainda não realizadas.

## Sequência proposta

- [OP01 · Fechar o vocabulário da venda](../forge/OP01.md)
- [OP02 · Subir um ambiente mínimo repetível](../forge/OP02.md)
- [OP03 · Fixar os bytes do contrato](../forge/OP03.md)
- [OP04 · Criar uma contraparte que também falha](../forge/OP04.md)
- [OP05 · Autorizar uma única vez](../forge/OP05.md)
- [OP06 · Receber a segunda requisição](../forge/OP06.md)
- [OP07 · Restituir a venda e o comprovante](../forge/OP07.md)
- [OP08 · Demonstrar os canais de ponta a ponta](../forge/OP08.md)
- [OP09 · Estabelecer confiança mínima](../forge/OP09.md)
- [OP10 · Vincular integradora, filial e produto](../forge/OP10.md)
- [OP11 · Preparar origem, reserva e contenção](../forge/OP11.md)
- [OP12 · Distribuir destino e proteger a origem](../forge/OP12.md)
- [OP13 · Conter a rajada sem perder vendas](../forge/OP13.md)
- [OP14 · Evacuar e retornar sem dois donos](../forge/OP14.md)
- [OP15 · Qualificar falhas parciais](../forge/OP15.md)
- [OP16 · Habilitar um perfil de adquirente](../forge/OP16.md)
- [OP17 · Acrescentar reserva e captura](../forge/OP17.md)
- [OP18 · Separar transporte, benefícios e facilitadores](../forge/OP18.md)

Os números das specs preservam a origem. A ordem acima é uma proposta de execução com experimentos antecipados. Um protótipo de contrato pode começar com dependências simuladas. Para declarar uma spec entregue, cumprir as dependências originais, resolver as divergências e executar os critérios completos da versão reconciliada.

## Como os produtos entram sem contaminar o núcleo

| Frente | Comportamento novo | O que volta a ser testado |
|---|---|---|
| Crédito parcelado e débito | Seleção de produto, parcelas e pagador dos encargos | Incompatibilidade entre cartão e produto, valores, confirmação e via |
| [Pré-autorização](../SPEC-041.html) | Hotel reserva limite e captura uma vez, total ou parcialmente, respeitando expiração | Duas capturas simultâneas, excesso, reserva expirada e liberação. Captura e confirmação continuam distintas. |
| [Transporte](../SPEC-042.html) | Entrada, saída, agregação e recuperação de dívida | Ordem dos eventos, repetição de toque e janela própria |
| [Voucher e facilitador](../SPEC-042.html) | Benefício, saldo e vínculo com subestabelecimento | Produto não habilitado, saldo insuficiente e escopo da loja |
| [Novos perfis](../SPEC-044.html) | Configuração versionada e retorno controlado | Compras antigas continuam sob a versão em que nasceram |

**Fora da missão.** Base 2, repasses ao lojista e implementação da SPEC-043. A recuperação operacional de uma venda e as pendências de comunicação permanecem no núcleo.

## O que impede avanço

Não promover um perfil com resultado ambíguo tratado como recusa, mensagem de confirmação inventada pelo gateway ou comprovante irrecuperável no cenário positivo. Não promover realocação com dois destinos autorizados ao mesmo tempo. Não prometer isolamento físico com ensaio restrito a processos na mesma máquina. Não ativar uma adquirente real com prova exclusivamente do simulador.
