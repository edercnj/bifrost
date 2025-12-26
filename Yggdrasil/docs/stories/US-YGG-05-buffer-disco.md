# História de Usuário: Bufferização em Disco (SiP Write)

**ID:** US-YGG-05
**TYPE:** Feature
**Epic:** Resilience & Offline Mode (SiP)
**Componente:** `yggdrasil-sidecar`

---

## Descrição

Como **Merchant**,
Eu quero **que minhas vendas sejam aceitas mesmo se o sistema central estiver fora do ar**,
Para que **eu não perca faturamento devido a falhas técnicas do Bifrost**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Escrita em Modo Offline

**Dado** que o Sidecar está em modo SiP (Circuit Breaker OPEN)
**E** existe espaço livre no volume PVC
**Quando** o Huginn envia um `PublishEvent`
**Então** o Sidecar deve serializar o evento e gravá-lo em um arquivo de log local (WAL) no disco
**E** retornar HTTP `202 Accepted` para a aplicação imediatamente

### Cenário 2: Buffer Cheio (Backpressure)

**Dado** que o disco local está cheio (ou atingiu a quota configurada de 1GB)
**Quando** chega um novo evento
**Então** o Sidecar deve rejeitar a requisição com erro `503 Service Unavailable`
**E** incrementar a métrica `sip_buffer_overflow`

### Cenário 3: Durabilidade

**Dado** que eventos foram gravados no buffer
**Quando** o Pod do Sidecar é reiniciado (Crash)
**Então** o novo Pod deve remontar o mesmo volume PVC
**E** identificar que existem arquivos de buffer pendentes para processamento

### Cenário: Observabilidade

**Dado** que o buffer em disco é utilizado
**Então** métricas de "sip_buffer_usage_bytes" devem ser coletadas
**E** logs devem registrar quando o buffer atinge limites críticos

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Storage:** Utilizar Local Persistent Volume (NVMe) montado em `/var/lib/yggdrasil/sip`.
2.  **Formato:** Gravar em formato binário append-only (ex: Protobuf delimitado ou WAL simples) para performance.
3.  **Segurança:** Os arquivos em disco devem ser legíveis apenas pelo usuário do Sidecar (chmod 600).
4.  **Métricas:** Expor `yggdrasil_sip_buffer_usage_bytes`.

---

## Dependências

- Infraestrutura Kubernetes com StorageClass para Local PV.
- US-YGG-04 (Circuit Breaker) para gatilho.

## Referências

- [ADR-YGGDRASIL-11] Stand-in Processing (SiP)
