# História de Usuário: Evacuação de Região (DR)

**ID:** US-SIN-11
**TYPE:** Feature
**Epic:** Infrastructure Management & Governance
**Componente:** `sindri-controller`

---

## Descrição

Como **Operador**,
Eu quero **evacuar todos os Stamps de uma região falha (ex: us-east-1 down)**,
Para que **o tráfego seja redirecionado para outras regiões saudáveis**.

> [!NOTE]
> Detalhamento técnico do fluxo: [Fluxo de Evacuação de Stamp](../../Bifrost/docs/flows/FLUXO-EVACUACAO-STAMP.md)

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Comando de Evacuação

**Dado** que a região `us-east-1` está fora do ar
**Quando** executo `sindri evacuate --region us-east-1`
**Então** o Sindri deve atualizar o status de todos os Stamps daquela região para `Draining` ou `Unhealthy`
**E** notificar o Heimdall para remover essas rotas da topologia global

### Cenário 2: Retorno (Failback)

**Dado** que a região voltou
**Quando** executo `sindri restore --region us-east-1`
**Então** os Stamps devem voltar a ser considerados saudáveis gradualmente

### Cenário: Observabilidade

**Dado** que a evacuação é acionada
**Então** um alerta crítico deve ser disparado
**E** logs de auditoria devem registrar quem autorizou a evacuação

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1. **Integração:** Comunicação com Heimdall e Vanir.
2. **Segurança:** Comando protegido por "Two-Person Rule" (aprovação dupla) para execução manual.
3. **Automação:** Suporte a "Sindri Watchdog" para evacuação automática baseada em Heartbeat/Métricas, respeitando Circuit Breakers.

---

## Dependências

- Heimdall API.

## Referências

- [Bifrost.md] Seção 5.2 - Recuperação de Desastres
