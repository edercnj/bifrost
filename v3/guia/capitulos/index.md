# Uma venda, um destino.

Às 18h, a Rede Aurora começa uma promoção. O volume dispara. Dois caixas da Padaria Ipê, no mesmo ambiente, precisam continuar vendendo. E se a região toda parar, para onde vão as próximas compras?

[Explorar os cinco cenários de alocação](../index.html)

## Uma autorização ainda não encerra a venda

O sistema da loja pede autorização, conclui a última etapa no seu canal e envia uma segunda requisição para confirmar. Se a comunicação falhar, [o que a adquirente faz no silêncio](../confirmacao.html) muda o desfecho. O Bifrost precisa conseguir recuperar a venda sem cobrá-la duas vezes.

## A primeira prova de valor

Monte duas lojas de teste. Faça uma venda em cada uma. Agora tire a resposta da venda da Aurora depois que a adquirente a recebeu. Troque o destino da Aurora e acompanhe três coisas, na mesma tela de operação.

| O que observar | O que precisa acontecer |
|---|---|
| A venda de R$ 100 já enviada | O sistema consulta a venda e recupera o comprovante se ela foi efetivada. A troca de destino, por si só, jamais dispara outra cobrança. |
| A próxima venda da Aurora | Só entra no destino autorizado, com a configuração da loja e capacidade reservada. |
| A fila da Ipê | Permanece no mesmo lugar. Meça quantas vendas falharam e quanto tempo os clientes esperaram antes, durante e depois. |

O gateway vale pelo que continua funcionando quando um cliente ou uma infraestrutura falha. Réplicas ainda são úteis **dentro** do ambiente escolhido. A decisão sobre **quem divide esse ambiente** pertence ao produto.

## Comece pela história

Leia [A história da filial 05](../livro.html) e siga a seta no fim de cada capítulo. Para localizar uma operação específica, abra as [17 jornadas completas](../jornadas.html) ou os [97 fluxos por domínio](../trilhas.html).

Para acompanhar a venda presencial, abra [Pinpad ABECS e adquirentes](../emv.html#pinpad).

## Três caminhos de leitura

- **Para decidir o produto**, comece pelas [perguntas de balcão](../perguntas.html). Cada resposta muda uma regra de projeto.
- **Para desenhar o sistema**, acompanhe [as pessoas](../pessoas.html), [os módulos](../arquitetura.html) e [uma compra completa](../venda.html).
- **Para começar o desenvolvimento**, abra a [sequência de entregas](../plano.html) e o [primeiro pacote para o Forge](../forge.html). Consulte as [fontes e desenhos](../acervo.html) quando precisar do detalhe de um contrato.

> **Como ler esta edição.** A base documental vem do Bifrost em `6fb9104`. Os cenários com lojas são fictícios. Os capítulos descrevem o sistema pretendido. As propostas desta edição ainda precisam de validação. Nenhum indicador aqui é medição de produção.
