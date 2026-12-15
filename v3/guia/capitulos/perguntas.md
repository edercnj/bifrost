# O que acontece quando a resposta se perde?

O cliente quer concluir a compra. A loja quer receber uma vez e conseguir provar o que aconteceu. Abaixo estão as regras confirmadas na conversa de 15 de dezembro e as perguntas que ainda mudam a entrega.

## 01 · A resposta sumiu. A venda aconteceu?

**Definido pelo responsável do produto.** O sistema consulta a mesma venda primeiro. Se houve cobrança efetivada, devolve o comprovante. Se a fonte responsável confirmar que a venda não ocorreu, informa que ela não existe. Se não conseguir descobrir, mantém a dúvida explícita. O cliente integrado envia o pedido de desfazimento como último recurso quando não consegue recuperar a resposta.

O Bifrost não recebe informação de entrega da mercadoria. Nem silêncio, nem falha de impressão, nem uma troca de ambiente autorizam cancelar automaticamente. A loja não precisa começar outra venda para recuperar o comprovante. [Percorra os desfechos](../venda.html#incerta).

## 02 · Uma atualização ruim deve parar as vendas?

**Definido pelo responsável do produto.** Se um programa dispara consultas demais, o cliente segue vendendo em ambiente separado. Até quatro clientes com o mesmo problema servem de exemplo de teste, sem fixar um limite de produto. Se houver fraude ou risco de segurança, isolar o cliente e bloquear novas vendas. [Veja o procedimento](../alocacao.html#quarentena).

## 03 · Quem sai do ambiente compartilhado?

**Definido pelo responsável do produto.** Pode sair uma filial ou a empresa que integra as 300 lojas. A origem da rajada determina o tamanho da mudança. Uma medida para a empresa inteira também vale nas filiais que já estavam em outro ambiente.

## 04 · Quem tem lugar garantido quando falta espaço?

Duas redes dependem da mesma capacidade de reserva. Em um dia normal ela comporta qualquer uma. Se as duas precisarem sair ao mesmo tempo, só cabe uma.

**A rede estratégica paga por uma reserva garantida ou ganha preferência pelo espaço livre?**

Eu só prometeria garantia a quem tiver espaço reservado e testado para o pior horário combinado. Custa manter capacidade ociosa. Preferência custa menos, mas pode deixar parte da rede esperando. O contrato comercial e o painel de operação precisam dizer qual é o caso.

[Veja a conta com volumes de exemplo](../operacao.html#capacidade)

## 05 · Quem guarda a segunda via?

A loja recebeu a cobrança, mas o programa fechou antes de mostrar o comprovante. A venda já foi localizada.

**Quando a loja procurar a venda amanhã, o Bifrost deve entregar a segunda via por conta própria ou pedi-la à adquirente a cada consulta?**

Eu guardaria uma versão permitida do comprovante junto com a venda, pelo prazo acordado. Isso preserva o atendimento durante uma queda do parceiro e exige cuidar de acesso, conteúdo e tempo de guarda. Para parceiros que só aceitam a via emitida por eles, a recuperação depende desse serviço. Falta de papel não transforma uma venda efetivada em inexistente. [Consequências para a confirmação](../decisoes.html#d2).

## 06 · A loja pode vender sem conseguir registrar no banco local?

O canal com a adquirente ainda funciona, mas o gateway perdeu o acesso ao registro das vendas. Há também uma ideia mais arriscada de liberar a compra sem resposta da adquirente.

**Quer interromper, guardar a venda aprovada para registrar depois ou também assumir o risco de aprovação por conta própria?**

Para o piloto eu interromperia se não houver registro durável. Depois testaria guardar aprovações reais em um segundo meio confiável. Liberar sem autorização externa exige definir quem arca com perdas, quais lojas participam, o limite total e a prestação de contas. Até lá, esse caminho fica fechado.

[Os tipos de indisponibilidade](../incidentes.html)

## 07 · Como se sabe que a loja terminou?

**Definido pelo responsável do produto.** A primeira requisição pede autorização. A segunda informa que o cliente integrado finalizou a venda. Pode envolver impressão, SMS ou outra etapa do canal. Se a etapa falhar, a loja pode solicitar desfazimento. Quando a confirmação não chega, algumas adquirentes confirmam e outras desfazem ao fim do período. [O desenho da confirmação](../confirmacao.html) mostra as duas políticas.

A liquidação financeira, também chamada de Base 2, está fora do sistema. A [SPEC-043](../SPEC-043.html) fica apenas como registro histórico.

## O que a equipe pode resolver sozinha

A equipe consegue testar se os sistemas falam o mesmo idioma, se o prazo de espera cabe na operação e se uma venda repetida gera duas chamadas. São [divergências verificáveis](../decisoes.html). Não é preciso escolher tecnologia para responder às perguntas em aberto.
