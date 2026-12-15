# Cobrar uma vez e devolver a prova

Uma consulta que recupera a compra vale tanto quanto a autorização. Em qualquer canal, o sistema que iniciou a venda guarda uma referência antes de enviar. Se o processo fechar, usa essa referência para retomar o atendimento.

## Caminho da compra A17

1. A integração Ponte cria A17 para R$ 100 na filial 05 da Aurora. O cliente integrado resolve o mapa válido e chega ao Huginn autorizado. Um exemplo de rota da base é `POST /api/v1/credit/authorize`.
2. Huginn cruza a identidade autenticada com o vínculo, valida produto, limites, modo de entrada e configuração. Usa Dragonfly e, se necessário, PostgreSQL local. Para integrações sem equipamento, o vínculo da aplicação precisa de contrato próprio.
3. **Proposta** — reservar a chave de operação em armazenamento durável antes do primeiro envio. Duas instâncias em corrida precisam observar o mesmo dono. Guardar o resumo dos dados de negócio, a rota e a versão do dialeto.
4. As regras assinadas primeiro eliminam operações inválidas. Entre as rotas permitidas, prioridade, custo e qualidade podem escolher a adquirente. O conector usa b8583 e o pool daquela rota. O simulador substitui a adquirente no laboratório.
5. No fluxo de três mensagens da base, `X200` pede a venda e `X210` traz o resultado. Quando aprovada, registrar o evento e a pendência de conclusão juntos. O cliente recebe os dados da via e, ao finalizar, envia a [segunda requisição de confirmação](../confirmacao.html). Huginn traduz essa requisição para a mensagem interna `X202` quando aplicável. Uma aprovação intermediária ainda pode exigir confirmação.
6. Persistir a prova de efetivação e a via recuperável, devolver o resultado e distribuir eventos para acompanhamento. O consumidor de relatórios pode atrasar sem obrigar o comprador a pagar novamente.

<a id="incerta"></a>

## Se a resposta se perder

```mermaid
flowchart TD
 A["Cliente integrado perdeu a resposta"] --> B["Consultar a mesma referência"]
 B --> C{"Há resultado conclusivo?"}
 C -->|Autorizada, ainda aberta| K["Recuperar dados e retomar a conclusão"]
 C -->|Efetivada| D["Devolver a venda e o comprovante"]
 C -->|Ausência comprovada| E["Informar que a venda não existe"]
 C -->|Recusada ou desfeita| F["Devolver o desfecho registrado"]
 C -->|Ainda não| G["Consultar origem e parceiro quando possível"]
 G -->|Encontrou a prova| C
 G -->|Sem resposta recuperável| H["Manter em conferência"]
 H -->|Último recurso solicitado pelo cliente integrado| I["Revalidar e arbitrar o desfazimento"]
 I -->|Comprovante recuperado a tempo| D
 I -->|Elegível conforme o parceiro| J["Enviar uma vez e acompanhar o resultado"]
 J -->|Sem confirmação| H
 J -->|Desfeita| F
```

**Regra confirmada.** O sistema tenta preservar a venda. O cliente integrado pede desfazimento como último recurso se não conseguir recuperar o resultado. Não há informação sobre a entrega do produto. A ausência de impressão, o tempo esgotado ou um retorno vazio da reserva não comprovam ausência da venda.

| O que se sabe | Resposta para a integração | Ação do sistema |
|---|---|---|
| Autorizada, ainda aberta | “Autorizada. Aguardando finalização.” e dados para emissão da via | Retomar a etapa local e enviar confirmação se concluída. |
| Venda efetivada com prova | “Venda realizada” e a via da mesma compra | Repetir a consulta devolve o mesmo conteúdo autorizado. |
| Venda efetivada, via indisponível | “Venda realizada. Recuperando comprovante.” | Buscar ou reconstruir a via conforme o contrato. Não cobrar outra vez nem cancelar só pela falta de impressão. |
| Fonte responsável comprova que não ocorreu e não existe envio aberto | “Venda não existe” | Liberar uma nova intenção se o cliente quiser comprar. |
| Recusa ou desfazimento confirmado | “Recusada” ou “Desfeita” | Preservar o fato e seu motivo. |
| Sem conclusão, inclusive origem inacessível | “Em conferência” e referência | Consultar com intervalos limitados. Se não recuperar a resposta, aceitar o pedido de último recurso da integração e verificar elegibilidade. |

## Contrato de recuperação proposto

Estes caminhos complementam o [Huginn da base](../huginn.html). São rascunhos para teste de contrato. O escopo do consultante vem do vínculo autenticado. A busca não deve revelar uma venda de outro cliente.

```http
GET /api/v1/sales/A17
GET /api/v1/sales/A17/receipt
POST /api/v1/sales/A17/recovery-requests
```

```json
{
  "sale_id": "A17",
  "outcome": "EFFECTIVE",
  "amount_minor": 10000,
  "currency": "BRL",
  "receipt": {"id": "via-17", "available": true},
  "revision": 4
}
```

- **Consulta.** Responder `200` para desfecho conhecido, inclusive `NOT_EFFECTED` quando houver prova de inexistência. `202` e `Retry-After` indicam apuração em curso. Erro de acesso ou indisponibilidade técnica nunca significa inexistência financeira.
- **Comprovante.** Disponibilizar a via permitida, valor, moeda, estabelecimento, horário, referências e autorização quando aplicável. Separar o conteúdo autorizado da forma de exibição em papel ou digital. Fixar prazo de guarda e regras por parceiro antes de usar dados reais.
- **Último recurso.** A integração registra intenção explícita com motivo, chave própria e referência original. O gateway tenta resolver de novo, escolhe no máximo uma ação compatível com o estado e retorna o identificador de acompanhamento. Repetir o pedido não pode abrir uma segunda compensação. Se já houver comprovação da venda, responder com o resultado recuperado. Casos contraditórios seguem para conferência.
- **Após mudança de ambiente.** Resolver a origem pela referência estável carregada pelo cliente ou por índice mínimo replicado. Exigir vínculo e verificar a autoria na origem. Consulta ao relatório é auxiliar. Se origem e adquirente não puderem confirmar o estado, preservar a pendência.

## O que gravar para sobreviver a uma interrupção

| Registro proposto | Identidade e regra de escrita | Falha que resolve |
|---|---|---|
| `operation_claim` | Restrição única sobre vínculo estável, operação e chave. Resumo canônico de valor, moeda e pedido. Excluir destino e geração da identidade. | Mesma chave e conteúdo devolvem estado existente. Outro conteúdo gera conflito. |
| `payment_events` | Um identificador por evento e sequência única por venda. Apenas acréscimos. | Reconstruir o histórico de aprovação, confirmação e devolução. |
| `sale_state` | Uma linha por venda, versão condicional, origem, rota, referência externa e saldo devolvível. | Serializar confirmação, desfazimento e devoluções parciais concorrentes. |
| `pending_actions` | Uma ação por comando lógico, prazo, estado, tentativas e motivo. | Diferenciar espera pelo cliente de envio autorizado e de resultado incerto. |
| `receipt_ref` | Venda, versão da via, referência restrita, origem e validade. | Recuperar o comprovante sem armazenar a mensagem bruta inteira. |
| `publication` | Evento e estado de entrega escritos junto do fato. Consumidor deduplica pelo evento. | Reiniciar após gravar a venda e antes de notificar o relatório. |

**Janela crítica.** Se o processo cair depois de transmitir e antes de registrar a resposta, a reserva local da chave não comprova o que a adquirente fez. Conservar a referência externa antes do envio e consultar pelo identificador aceito pelo parceiro. A ausência de consulta confiável é uma restrição de homologação daquele dialeto. [Referência sobre intenção e repetição](https://aws.amazon.com/builders-library/making-retries-safe-with-idempotent-APIs/).

## Operações diferentes que costumam ser confundidas

| Intenção | Caminho da base | Limite a preservar |
|---|---|---|
| Concluir | `X202` interna | Exigir a segunda requisição do cliente após a etapa final do canal. |
| Desfazer antes da confirmação | `/undo` · `X420/X430` | Cancelar o trabalho de confirmação de modo indivisível com a reserva da ação. |
| Recuperar sem conhecer a resposta original | `/reverse` · `X400/X410` na reserva | Último recurso após consulta frustrada e pedido da integração. Exige suporte do parceiro, correlação e arbitragem. |
| Devolver depois da confirmação | `/refund` · `X200` com operação específica | Comando próprio referenciando a compra. R$ 40 devolvidos de R$ 100 deixam no máximo R$ 60. Não iniciar por falha de comunicação. |

**Teste decisivo.** Derrubar a resposta após o simulador efetivar uma compra, reiniciar o cliente, consultar por outro destino e comparar valor, referência e comprovante. Contar no simulador uma venda e zero desfazimentos. Repetir no POS, no PDV via TEF e na integração web. Em outro teste, perder também as consultas e repetir o pedido de desfazimento. Exigir uma única ação elegível e comprovação do desfecho.
