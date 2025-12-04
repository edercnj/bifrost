# História de Usuário: Seed Server (Fallback DNS)

**ID:** US-HEIM-04
**TYPE:** Feature
**Epic:** Resilience & Fallback
**Componente:** `heimdall-seed-server`

---

## Descrição

Como **Muninn SDK**,
Eu quero **baixar a topologia de um servidor de emergência se a CDN falhar**,
Para que **eu não fique inoperante durante outages globais de CDN**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Servir Mapa Estático

**Dado** que o SDK conecta no endpoint `/topology` do Seed Server
**Quando** ele solicita o mapa do Merchant "M-100"
**Então** o servidor deve buscar o JSON mais recente no Object Storage (ou cache local)
**E** retornar com status 200 OK

### Cenário 2: Geo-Localização

**Dado** que o DNS `seed.bifrost.io` resolveu para o cluster do Brasil
**Quando** o servidor recebe a requisição
**Então** ele deve priorizar rotas otimizadas para a região (se aplicável)

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando


---

## Requisitos Técnicos

1.  **Stack:** Nginx ou Go (leve e rápido).
2.  **Escala:** Deve suportar picos repentinos de tráfego (Thundering Herd).
3.  **ADR Compliance:** Seguir `ADR-HEIMDALL-07` (Seed Nodes).

---

## Dependências

- Acesso de leitura ao Bucket S3 de topologia.

## Referências

- [ADR-HEIMDALL-07] Seed Nodes (DNS)
