# Mover uma loja com segurança

A pergunta “onde a Aurora vende agora?” é diferente de “onde foi feita a compra A17?”. Guardar as duas respostas é o que permite mover clientes sem perder o passado.

## O endereço da loja

A base já oferece Home, o destino habitual, e Spare, uma reserva. A [SPEC-035](../SPEC-035.html) muda a rota durante um incidente amplo e preserva a residência. **Proposta desta edição** — acrescentar política por cliente, quarentena explícita, uma geração de escrita e um procedimento para mudança definitiva.

| Perfil proposto | Onde entram novas vendas | Condição de saída |
|---|---|---|
| Compartilhado | Cell com outros estabelecimentos, orçamento por loja | Saturação persistente ou mudança de contrato |
| Estratégico | Cell dedicada ou capacidade contratada, com reserva em outro Stamp | Liberação explícita do compromisso e realocação ensaiada |
| Contido por volume | Cell de contenção em Stamp separado com cota, sem consumir a reserva dos demais | Causa corrigida, período estável e retorno gradual |
| Suspenso por risco | Ambiente isolado, sem novas vendas no escopo bloqueado, inclusive na reserva | Revisão registrada por autoridade de risco |

**Regra confirmada.** Desde o primeiro piloto, aceitar o recorte da integradora inteira e o da filial. Proposta de identificação — resolver o vínculo autenticado entre `integrator_id`, `merchant_id` e `store_id`. A mesma filial pode ter mais de uma integração. Uma regra de integradora vale para os vínculos daquela integradora. Uma regra de filial alcança todos os seus vínculos. Registrar também o canal e, quando existir, o equipamento.

Projetar as duas regras sobre cada vínculo. Bloqueio prevalece sobre contenção, que prevalece sobre preferência comercial. Liberar uma causa não apaga a outra. Uma nova filial herda a restrição vigente da sua integradora. O mapa atual por estabelecimento precisa distinguir vínculos que têm destinos diferentes. [Referência sobre granularidade da partição](https://docs.aws.amazon.com/wellarchitected/latest/reducing-scope-of-impact-with-cell-based-architecture/cell-partition.html).

## Como escolher o destino

1. Vanir verifica se integração, loja e dispositivo, quando houver, podem transacionar. Suspensão tem precedência sobre contrato, promoção e contingência.
2. Filtra região permitida, produto, conectividade com a adquirente, versão dos dados, prontidão e tipo de isolamento. Descarta reservas que compartilham a falha que se pretende tolerar.
3. Desconta a capacidade já comprometida. Reutiliza o destino apto atual para evitar trocas a cada oscilação. Em empate, aplica uma ordem estável por cliente. Se não couber, registra falta de capacidade.
4. Reserva de forma condicional contra a versão observada do inventário. Duas alocações simultâneas não podem prometer a mesma vaga. Brokkr prepara a Cell. Só a confirmação de prontidão permite divulgar o mapa.
5. Heimdall publica um mapa assinado. Muninn escolhe um caminho permitido. Huginn verifica, de forma independente, a autorização de escrita e o vínculo do cliente.

Exemplo ilustrativo de registro de controle para a Aurora. É uma proposta de dados internos, não um contrato já aceito.

```json
{
  "integrator_id": "ponte",
  "merchant_id": "aurora",
  "store_id": "loja-05",
  "home_cell": "A1",
  "effective_cell": "B1",
  "allowed_region": "BR",
  "service_class": "reserved",
  "restriction": "none",
  "cause": "stamp_evacuation",
  "placement_epoch": 42,
  "previous_epoch": 41,
  "change_id": "move-17",
  "review_at": "2026-12-15T22:00:00Z"
}
```

O mapa que circula no cliente integrado precisa apenas dos dados de roteamento, escopo, validade, versão e assinatura. Dados de risco ficam na gestão. A versão do mapa ordena publicações. A geração de escrita diz **quem pode iniciar uma venda**. Alterar o mapa não cancela sozinho a autoridade do destino antigo.

## Um corte com antes e depois

```mermaid
sequenceDiagram
    participant V as Vanir
    participant A as Origem A1
    participant B as Destino B1
    participant H as Heimdall
    participant M as Muninn
    V->>B: Reservar espaço e preparar dados
    B-->>V: Versões e capacidade verificadas
    V->>A: Fechar entrada de novas vendas da Aurora
    A-->>V: Corte 41, pendências e referências
    V->>B: Transferir índice de pedidos e conferir totais
    B-->>V: Marco de corte confirmado
    V->>V: Trocar autoridade 41 para 42 uma vez
    V->>B: Habilitar geração 42
    V->>H: Publicar nova rota autorizada
    H-->>M: Mapa assinado para B1
    M->>B: Nova venda com geração 42
```

**Antes do corte**, falha de preparo libera a reserva e mantém a origem. Se a entrada já tiver fechado, reabra apenas depois de verificar que B1 não assumiu. **Depois do corte**, conservar A1 para operações antigas. Voltar é uma nova transferência, com geração maior e inventário das vendas de B1. Reaplicar um mapa antigo pode criar dois donos.

**Se A1 não responder**, a falta de resposta sozinha não prova que A1 parou. Proposta para o piloto em duas Cells: autoridade com validade limitada por cliente, renovação antecipada, margem de relógio ensaiada e recusa local ao vencer. Antes de promover B1, exigir encerramento comprovado ou expiração segura da autoridade anterior. Sem garantia de tempo ou sem um registro confiável do corte, bloquear a promoção automática. Esse limite reduz a autonomia quando a gestão fica isolada.

**Se o histórico não chegou**, permitir apenas intenções comprovadamente novas, criadas sob a nova geração por um sistema integrado que preserva as pendências. Uma chave antiga nunca vira nova por ter mudado de endereço. Se não for possível distingui-las, segurar a compra e reconciliar. O registro de chaves por Cell não deduplica entre bancos.

<a id="quarentena"></a>

## Quarentena é uma ação com prazo

```mermaid
flowchart TD
    A["Sinal de comportamento anormal"] --> B{"Qual é a origem?"}
    B -->|Uma filial| C["Restringir vínculos da loja"]
    B -->|Integradora| D["Incluir todas as lojas atendidas"]
    C --> E{"Há decisão de risco?"}
    D --> E
    E -->|Sim| F["Bloquear vendas e isolar tráfego"]
    E -->|Excesso de chamadas| G["Conter consultas na entrada"]
    G --> H["Levar vendas para ambiente separado"]
    H --> I["Verificar clientes saudáveis e contidos"]
    F --> J["Revisão de risco"]
    I --> K["Reavaliar restrições sobrepostas"]
    J --> K
    K -->|Liberado| L["Retorno em grupos com nova versão"]
    K -->|Ainda restrito| M["Manter restrição e agendar revisão"]
```

| Passo | Por excesso de movimento | Por suspeita de uso indevido |
|---|---|---|
| Entrada | Operações mostra saturação e impacto em vizinhos. Aplica cota imediata. | Risco identifica equipamento, filial ou cliente e registra motivo restrito. |
| Contenção | Preparar Q1, mover somente o alvo, manter cota mesmo se Q1 lotar. | Isolar em ambiente separado, impedir novas vendas no escopo, distribuir a restrição e revogar identidade quando aplicável. |
| Durante | Comparar filas, recusas e latência de Aurora e Ipê. Sem transbordamento automático para o grupo saudável. | Verificar bloqueio na origem e reserva com mapa antigo. Restringir ações financeiras a revisão autorizada. |
| Saída | Medir estabilidade, reintroduzir gradualmente e interromper se a fila voltar a crescer. | Revisão com registro de quem liberou, identidade válida e confirmação regional. Vencimento gera alerta, sem desbloqueio silencioso. |

**Registro mínimo** — alvo, operador, justificativa, aprovador, início, prazo de revisão, versão anterior e nova, confirmações, resultado e evidência de retorno. Se uma região estiver desconectada, mostrar “bloqueio ainda não confirmado” e medir a janela até cessar a autoridade local.

**Teste de isolamento real.** Quatro integrações disparam consultas simultâneas. Reservar filas e orçamento distintos para consulta, venda e recuperação por cliente. Conter a rajada já na entrada, inclusive antes do recarregamento do mapa. Q1 deve usar outro conjunto de máquinas, cache, banco, filas e limites de saída. Nenhum cliente saudável é enviado para Q1. Reservar espaço para vender ali. Saturação de consultas não pode esgotar as vagas de venda. Medir também os recursos globais usados pelos dois grupos.

## Mudança definitiva

A evacuação altera apenas o destino efetivo. Para trocar a residência, copie contexto, permissões, índice de chaves e ponteiros das operações abertas. Compare totais por estado e valor, aplique a diferença final com escrita bloqueada e só então troque o vínculo no Vanir. Mantenha a origem consultável ou transfira o histórico sob política de retenção. Valide devolução, reserva em aberto e confirmação tardia antes de desativar qualquer acesso antigo. Esta extensão fica fora do primeiro piloto.
