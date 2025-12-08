# História de Usuário: Mecanismo de Circuit Breaker e Detecção de Falha

**ID:** US-YGG-04
**TYPE:** Feature
**Epic:** Resilience & Offline Mode (SiP)
**Componente:** `yggdrasil-sidecar`

---

## Descrição

Como **Arquiteto de Resiliência**,
Eu quero **que o Sidecar detecte automaticamente quando o banco de dados está indisponível ou lento**,
Para que **o sistema pare de tentar conexões falhas e ative o modo de proteção (SiP) rapidamente**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Abertura do Circuito (Falha Total)

**Dado** que o YugabyteDB está fora do ar
**Quando** o Sidecar recebe 3 erros consecutivos de conexão (TCP Refused ou Timeout)
**Então** o estado do Circuit Breaker deve mudar de `CLOSED` para `OPEN`
**E** o Sidecar deve logar "Entering Offline Mode (SiP)"

### Cenário 2: Abertura do Circuito (Latência Alta)

**Dado** que o banco está respondendo, mas muito lento
**Quando** a latência P99 das últimas 100 requisições exceder 500ms
**Então** o Circuit Breaker deve abrir preventivamente para proteger o banco

### Cenário 3: Half-Open e Recovery

**Dado** que o circuito está `OPEN` há 30 segundos
**Quando** o timer de _Cool Down_ expira
**Então** o estado deve mudar para `HALF-OPEN`
**E** o Sidecar deve permitir 1 requisição de teste (Probe) passar para o banco
**Se** a requisição tiver sucesso, o circuito fecha (`CLOSED`)
**Se** falhar, volta para `OPEN`

### Cenário: Observabilidade

**Dado** que o estado do circuito muda
**Então** um evento crítico de "CircuitBreakerStateChanged" deve ser emitido
**E** métricas de "circuit_state" (0=Closed, 1=Open, 2=Half-Open) devem ser atualizadas

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Algoritmo:** Implementar padrão Circuit Breaker (ex: biblioteca `gobreaker` ou similar).
2.  **Configuração:**
    - `FailureThreshold`: 3 erros.
    - `Timeout`: 100ms.
    - `ResetTimeout`: 30s.
3.  **Integração SiP:** A mudança de estado para `OPEN` deve disparar o evento interno `EnableSiPMode`.
4.  **ADR Compliance:** Seguir `ADR-YGGDRASIL-11`.

---

## Dependências

- US-YGG-02 (Connection Pool) implementado.

## Referências

- [ADR-YGGDRASIL-11] Stand-in Processing (SiP)
