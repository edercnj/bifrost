# Regra 22 — Smoke Tests (Validação Externa)

## Princípios
- **Black-box testing:** O smoke test trata a aplicação como caixa preta
- **Ambiente real:** Testes rodam contra um ambiente Kubernetes (Minikube local ou cluster remoto)
- **Complementar:** Não substitui testes unitários ou de integração — é uma camada adicional
- **Idempotente:** Cada execução cria seus próprios dados de teste e limpa ao final
- **Fail-fast:** Se o health check não responde, abortar imediatamente

## Quando Rodar

| Momento | Obrigatório | Responsável |
|---------|-------------|-------------|
| Antes de merge (pós `mvn verify`) | Sob demanda | Desenvolvedor (via skill) |
| CI/CD pipeline | Recomendado | Pipeline automático |
| Pré-deploy em staging | Recomendado | DevOps |
| Pós-deploy em produção | Opcional (só health checks) | DevOps |

> **Nota:** Inicialmente os smoke tests são executados sob demanda. Conforme maturidade, promover para obrigatório no feature lifecycle.

## Smoke Tests REST API (Newman)

### Estrutura
```
smoke-tests/
└── api/
    ├── authorizer-simulator.postman_collection.json
    ├── environment.local.json
    ├── environment.minikube.json
    ├── environment.staging.json
    └── run-smoke-api.sh
```

### Execução
```bash
# Pré-requisito: npm install -g newman

# Rodar contra ambiente local (já rodando na porta 8080)
./smoke-tests/api/run-smoke-api.sh

# Rodar contra Minikube com port-forward automático
./smoke-tests/api/run-smoke-api.sh --k8s

# Rodar contra staging
./smoke-tests/api/run-smoke-api.sh --env staging

# Via dev-setup.sh (requer Minikube rodando)
./scripts/dev-setup.sh --smoke
```

### Cenários Obrigatórios (REST API)

| Cenário | Endpoint | Status Esperado | Criticidade |
|---------|----------|-----------------|-------------|
| Liveness probe | `GET /q/health/live` | 200 | CRÍTICO |
| Readiness probe | `GET /q/health/ready` | 200 | CRÍTICO |
| Criar merchant | `POST /api/v1/merchants` | 201 | CRÍTICO |
| Listar merchants | `GET /api/v1/merchants` | 200 | ALTO |
| Buscar merchant | `GET /api/v1/merchants/{id}` | 200 | ALTO |
| Atualizar merchant | `PUT /api/v1/merchants/{id}` | 200 | ALTO |
| Deletar merchant | `DELETE /api/v1/merchants/{id}` | 204 | ALTO |
| Criar terminal | `POST /api/v1/merchants/{id}/terminals` | 201 | CRÍTICO |
| Listar terminais | `GET /api/v1/merchants/{id}/terminals` | 200 | ALTO |
| Buscar terminal | `GET /api/v1/terminals/{tid}` | 200 | ALTO |
| Atualizar terminal | `PUT /api/v1/terminals/{tid}` | 200 | ALTO |
| MID duplicado | `POST /api/v1/merchants` | 409 | MÉDIO |
| Merchant inexistente | `GET /api/v1/merchants/999999` | 404 | MÉDIO |
| Payload inválido | `POST /api/v1/merchants` | 400 | MÉDIO |
| TID duplicado | `POST /api/v1/merchants/{id}/terminals` | 409 | MÉDIO |
| Terminal inexistente | `GET /api/v1/terminals/NOTEXIST` | 404 | MÉDIO |

### Critérios de Sucesso
- **100% dos cenários CRÍTICOS** devem passar
- **100% dos cenários ALTO** devem passar
- **≥ 80% dos cenários MÉDIO** devem passar
- **Exit code 0** do Newman

## Smoke Tests Socket ISO 8583 (STORY-014)

### Estrutura
```
smoke-tests/
└── socket/
    ├── pom.xml                                     # Build do client (fat JAR)
    ├── run-smoke-socket.sh                         # Script com suporte a --k8s
    └── src/main/java/com/bifrost/smoke/
        ├── SmokeTestRunner.java                    # Main: arg parsing, dispatch, results
        ├── SmokeSocketClient.java                  # TCP client: 2-byte framing, send/receive
        └── scenario/
            ├── SmokeScenario.java                  # Sealed interface para cenários
            ├── ScenarioResult.java                 # Record: pass/fail + message
            ├── IsoMessageHelper.java               # Packer/unpacker b8583 (package-private)
            ├── EchoTestScenario.java               # 1804 → 1814, RC=00
            ├── DebitApprovedScenario.java           # 1200 → 1210, RC=00 (cents .00)
            ├── DebitDeniedScenario.java             # 1200 → 1210, RC=51 (cents .51)
            ├── ReversalScenario.java                # 1420 → 1430, RC=00
            ├── TimeoutScenario.java                 # REST setup + 1200 → 1210 (delay ≥30s)
            ├── MalformedMessageScenario.java        # Garbage bytes → RC=96, connection alive
            └── PersistentConnectionScenario.java    # 5 msgs on same TCP socket
```

### Execução
```bash
# Pré-requisito: JAR construído (cd smoke-tests/socket && mvn package -DskipTests)

# Rodar contra ambiente local (já rodando nas portas 8080 e 8583)
./smoke-tests/socket/run-smoke-socket.sh

# Rodar contra Minikube com port-forward automático
./smoke-tests/socket/run-smoke-socket.sh --k8s

# Rodar cenário específico
./smoke-tests/socket/run-smoke-socket.sh --k8s --scenario echo

# Rodar contra host/porta customizados
./smoke-tests/socket/run-smoke-socket.sh --host 10.0.0.1 --port 8583

# Via dev-setup.sh (requer Minikube rodando)
./scripts/dev-setup.sh --smoke-socket
```

### Cenários Obrigatórios (Socket)

| Cenário | MTI | Response Esperado | Criticidade |
|---------|-----|-------------------|-------------|
| Echo test | 1804 → 1814 | RC 00 | CRÍTICO |
| Compra débito aprovada (.00) | 1200 → 1210 | RC 00 | CRÍTICO |
| Compra débito negada (.51) | 1200 → 1210 | RC 51 | CRÍTICO |
| Reversal | 1420 → 1430 | RC 00 | ALTO |
| Timeout (RULE-002) | 1200 → 1210 | RC 00 (após delay) | ALTO |
| Mensagem malformada | — | RC 96 | MÉDIO |
| Múltiplas mensagens (mesma conexão) | Vários | Todos respondidos | ALTO |

### Implementação (STORY-014)

**Arquitetura:**
- `SmokeScenario` é uma **sealed interface** com 7 implementações (uma por cenário)
- `IsoMessageHelper` encapsula `IsoPacker`/`IsoUnpacker` da lib `b8583` (BASE_1993)
- `SmokeSocketClient` é um wrapper de `Socket` com framing de 2 bytes big-endian
- `SmokeTestRunner` é o main class: parseia args CLI, despacha cenários, agrega resultados
- O cenário `timeout` cria merchant/terminal via REST API (`HttpClient`) com `forceTimeout=true`
- O cenário `malformed` envia bytes inválidos e verifica que a conexão permanece aberta
- O cenário `persistent` envia 5 mensagens alternando echo/debit na mesma conexão TCP

**Build:**
```bash
cd smoke-tests/socket && mvn package -DskipTests
# Produz: smoke-tests/socket/target/smoke-socket.jar (fat JAR com b8583)
```

**Flags do cenário `--scenario`:**
`echo`, `debit-approved`, `debit-denied`, `reversal`, `timeout`, `malformed`, `persistent`, `all`

## Newman — Convenções

### Collection
- Uma collection por domínio funcional (API REST, futuras APIs)
- Requests agrupados em folders por funcionalidade
- Cada request tem `test` scripts com assertions
- Dados dinâmicos gerados via `pre-request` scripts
- Variáveis de coleção para encadear requests (IDs criados em POST usados em GET/PUT/DELETE)

### Environments
- Um arquivo `.json` por ambiente
- Apenas `baseUrl` como variável de environment (demais são de collection)
- Naming: `environment.{nome}.json`

### Scripts de Execução
- Naming: `run-smoke-{tipo}.sh`
- Suportam flags: `--k8s`, `--env {nome}`, `--timeout {seconds}`
- `--k8s` cria port-forward automaticamente para o cluster K8s local (Minikube)
- Socket script: `--k8s` cria port-forward para **ambas** portas (8080 HTTP + 8583 ISO)
- Socket script: `--scenario {nome}` permite rodar cenário específico
- Exit codes padronizados: 0 (sucesso), 1 (falha de teste), 2 (falha de setup), 3 (JAR não encontrado, apenas socket)
- Sempre aguardam health check antes de rodar
- Cleanup automático de port-forwards via `trap EXIT`

## Anti-Padrões
- ❌ Smoke tests que dependem de dados pré-existentes no banco
- ❌ Rodar smoke tests sem aguardar health check
- ❌ Smoke tests que modificam dados de produção sem cleanup
- ❌ Assertions frágeis (validar campos exatos que mudam, como timestamps)
- ❌ Usar smoke tests como substituto de testes unitários
- ❌ Collection com requests interdependentes sem ordem explícita
