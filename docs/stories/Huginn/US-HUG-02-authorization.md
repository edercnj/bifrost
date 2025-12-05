# História de Usuário: Autorização Síncrona (Orchestration)

**ID:** US-HUG-02
**TYPE:** Feature
**Epic:** Core Payment Engine
**Componente:** `huginn-core`

---

## Descrição

Como **Lojista**,
Eu quero **receber a aprovação da venda em tempo real**,
Para que **eu possa liberar o produto para o cliente com segurança**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Aprovação (Happy Path)

**Dado** uma transação válida e contexto carregado
**Quando** envio a requisição para o Conector da Adquirente
**E** recebo resposta "00 - APROVADA"
**Então** devo persistir o evento `AUTHORIZED` no Sidecar
**E** retornar `200 OK` para o SDK com o código de autorização

### Cenário 2: Negativa

**Dado** que o cartão do cliente não tem saldo
**Quando** a Adquirente responde "51 - SALDO INSUFICIENTE"
**Então** devo persistir o evento `DECLINED`
**E** retornar `402 Payment Required` para o SDK com mensagem amigável

### Cenário: Observabilidade

**Dado** que uma transação é processada
**Então** métricas de sucesso/falha de autorização devem ser incrementadas
**E** logs estruturados da transação (mascarados) devem ser persistidos

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Timeout:** Deadline rígido de 15s para todo o fluxo.
2.  **Protocolo:** gRPC para Conectores; HTTP/JSON para SDK.
3.  **ADR Compliance:** Seguir `ADR-HUGINN-05` (Zero-Latency).

---

## Dependências

- Conector ISO8583 funcional.
- Yggdrasil Sidecar para persistência.

## Referências

- [ADR-HUGINN-05] Zero-Latency (Write-Behind)
