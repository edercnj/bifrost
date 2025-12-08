# História de Usuário: Connection Pooling e Multiplexação

**ID:** US-YGG-02
**TYPE:** Feature
**Epic:** Core Data Plane & Connectivity
**Componente:** `yggdrasil-sidecar`

---

## Descrição

Como **SRE da Plataforma**,
Eu quero **que o Sidecar gerencie um pool de conexões persistentes com o YugabyteDB**,
Para que **o banco de dados não seja sobrecarregado por milhares de conexões efêmeras vindas de microserviços**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Reutilização de Conexões

**Dado** que o Sidecar inicializou com `min_conns: 5` e `max_conns: 20`
**Quando** o Huginn envia 100 requisições simultâneas
**Então** o Sidecar deve multiplexar essas requisições usando no máximo 20 conexões físicas ao DB
**E** as requisições excedentes devem aguardar na fila interna do Sidecar (até timeout)

### Cenário 2: Keep-Alive e Health Check

**Dado** que uma conexão no pool está ociosa por mais de 5 minutos
**Quando** o YugabyteDB fecha a conexão por timeout
**Então** o Sidecar deve detectar a queda e remover a conexão do pool
**E** criar uma nova conexão proativamente para manter o `min_conns`

### Cenário 3: Configuração Dinâmica

**Quando** o arquivo de configuração do Sidecar for atualizado (ConfigMap reload)
**Então** o tamanho do pool deve ser ajustado sem reiniciar o processo (Hot Reload)

### Cenário: Observabilidade

**Dado** que o pool opera
**Então** métricas de "pool_active_conns" e "pool_idle_conns" devem ser expostas
**E** logs de timeout de conexão devem ser gerados

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Biblioteca de Pool:** Utilizar `pgxpool` (Go) para gestão eficiente.
2.  **Parâmetros de Tuning:** Expor `MaxOpenConns`, `MaxIdleConns`, `ConnMaxLifetime` via variáveis de ambiente.
3.  **Observabilidade:** Expor métrica `yggdrasil_connection_pool_usage` (Gauge) conforme seção 7.1 do documento de arquitetura.
4.  **ADR Compliance:** Seguir estritamente `ADR-YGGDRASIL-07`.

---

## Dependências

- Nenhuma externa.

## Referências

- [ADR-YGGDRASIL-07] Connection Pooling Inteligente
