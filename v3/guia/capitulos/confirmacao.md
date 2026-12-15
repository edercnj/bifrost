# Autorizou. A loja terminou?

A autorização responde ao pedido de pagamento. A confirmação é a segunda requisição do sistema cliente. Ela diz que a última etapa da venda deu certo. O Bifrost precisa guardar essas duas informações separadamente.

## Uma compra vista pelos dois lados

```mermaid
sequenceDiagram
    autonumber
    participant L as Sistema da loja
    participant B as Bifrost
    participant A as Adquirente
    participant R as Bandeira
    participant E as Banco emissor
    L->>B: Solicitar autorização A17
    B->>A: Pedido de pagamento
    A->>R: Encaminhar
    R->>E: Solicitar decisão
    E-->>R: Autorizada
    R-->>A: Autorizada
    A-->>B: Autorização e dados da via
    B-->>L: Autorizada, aguarda conclusão
    L->>L: Finalizar venda na aplicação
    alt Última etapa concluída
      L->>B: Confirmar A17
      B->>B: Registrar confirmação recebida
      B->>A: Comunicar conclusão conforme contrato
      B-->>L: Informar estado comprovado
    else Última etapa falhou e a loja precisa desfazer
      L->>B: Solicitar desfazimento A17
      B->>A: Desfazer se ainda elegível
      B-->>L: Devolver desfecho ou pendência
    end
```

No caixa, finalizar pode significar emitir o documento fiscal e imprimir a via do cartão. No celular, pode ser concluir o pedido e enviar um SMS. No comércio eletrônico, pode ser registrar a compra e disponibilizar a via digital. O que vale é **a declaração do sistema integrado de que terminou**. O Bifrost não observa a entrega física.

## Por que uma API ainda precisa da segunda requisição?

Imagine que o caixa recebeu a resposta de autorização e, um segundo depois, o programa fechou antes de emitir a nota fiscal. A comunicação funcionou. A loja ainda não terminou. É por isso que o Bifrost precisa ouvir o sistema da loja uma segunda vez.

No histórico das integrações relatado pelo especialista, não se podia contar com a rede para provar a conclusão da venda. Há uma distinção técnica importante. A [recomendação X.25, seção 4.3.3](https://www.itu.int/rec/dologin_pub.asp?id=T-REC-X.25-199303-S%21%21PDF-E&lang=e&type=items#page=48) já previa um mecanismo opcional de reconhecimento de entrega, o bit D. Seu uso dependia da rede e da chamada. Assim como o [reconhecimento do TCP](https://www.rfc-editor.org/rfc/rfc9293.html), ele não atesta a conclusão da aplicação. ISO 8583 descreve as mensagens de pagamento. A regra de negócio continua sendo necessária independentemente do transporte.

## Quatro falhas com consequências diferentes

| Cena | O que se sabe | Conduta |
|---|---|---|
| A resposta da autorização sumiu | O banco pode ter autorizado. | [Consultar a mesma venda](../venda.html#incerta). Recuperar os dados para concluir se ainda estiver autorizada. Se já efetivada, devolver comprovante. |
| O documento fiscal falhou antes da conclusão | A autorização chegou, a loja não terminou. | A loja pode recuperar a etapa ou pedir desfazimento se necessário. Nenhum temporizador confirma em nome dela. |
| A loja terminou, mas a confirmação se perdeu a caminho do Bifrost | O cliente sabe que terminou. O gateway pode não saber. | Proposta de consulta e reenvio idempotente da mesma confirmação dentro da janela aceita. Nunca enviar outra autorização. |
| Bifrost recebeu a confirmação, mas a comunicação com a adquirente falhou | Existe prova da conclusão local. O efeito no parceiro é incerto. | Preservar o pedido e verificar o resultado conforme o parceiro. Distinguir “recebida” de “efetivada”. Se a resposta ao cliente se perdeu, a consulta recupera o estado persistido. |

## O silêncio não tem um significado universal

**Regra confirmada pelo responsável do produto.** Algumas adquirentes confirmam na ausência da mensagem. Outras desfazem ao fim do período de liquidação. Por isso, a falta de confirmação não obriga o cliente a enviar um desfazimento e não permite concluir o resultado apenas pelo relógio.

| Política cadastrada no momento da compra | Como simular | O que o Bifrost pode afirmar |
|---|---|---|
| Confirma na ausência | O simulador efetiva A17 quando a janela termina. | Após verificar o resultado, devolver o comprovante. Registrar que a efetivação ocorreu por regra do parceiro. |
| Desfaz na ausência | O simulador desfaz A17 no marco definido pelo parceiro. | Após comprovação, informar “desfeita”. Não enviar confirmação tardia às cegas. |
| Ainda sem regra comprovada | O simulador não dá resposta conclusiva. | Preservar a pendência. Bloquear habilitação desse perfil em produção até homologar o comportamento. |

**Fronteira.** O gateway acompanha o desfecho da transação. Transferência de recursos ao lojista, cálculo de repasses e liquidação financeira, a Base 2, ficam fora do sistema. O encerramento do período é um marco externo informado pela adquirente.

## Contrato candidato para o Forge

A base chama a mensagem ao parceiro de `X202` e a mantém interna no Huginn. É compatível com receber uma segunda requisição da aplicação. Falta definir essa entrada pública. A proposta abaixo preserva a abstração do parceiro.

```http
POST /api/v1/sales/A17/confirmations
X-Bifrost-Idempotency-Key: confirm-A17-01
Content-Type: application/json

{"client_completion_id":"fim-17","completed_at":"2026-12-15T18:02:00-03:00"}
```

- Localizar A17 pelo vínculo autenticado, mesmo que a loja tenha mudado de ambiente. Validar que existe autorização apta. Registrar o comando e a ação de saída na mesma transação.
- Distinguir `WAITING_CLIENT`, `RECEIVED`, `DISPATCH_UNKNOWN` e `RESOLVED` no acompanhamento do comando. Guardar à parte o resultado financeiro e a prova que o sustenta. O processo automático só pode enviar uma confirmação autorizada pelo cliente.
- Devolver `202` com referência consultável enquanto pendente e `200` com o estado conhecido para conclusão comprovada. Repetição idêntica retorna o estado do mesmo comando. Reuso com conteúdo diferente gera `409`. Disputas entre confirmar e desfazer são serializadas por versão da venda.
- Fixar na autorização o perfil da adquirente, versão, regra de silêncio, janela e fuso, modo de consulta, condição de confirmação e tratamento de mensagem tardia. A mera escrita no canal de comunicação não assegura desfecho financeiro. Uma mudança posterior de configuração não pode mudar as condições de A17.

## Prova mínima

Use um relógio controlado e duas adquirentes sintéticas com regras opostas. Execute aprovação sem conclusão local, conclusão com confirmação perdida, confirmação duplicada, pedido de desfazimento concorrente e aviso tardio. Compare o que a loja viu, o que o gateway registrou e o que cada parceiro efetivou. A mesma ausência deve produzir desfechos diferentes nos dois perfis, sem gerar nova cobrança.
