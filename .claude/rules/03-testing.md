# Regra 03 — Padrões de Teste

## Thresholds de Cobertura (JaCoCo)
| Métrica | Mínimo |
|---------|--------|
| Line Coverage | ≥ 95% |
| Branch Coverage | ≥ 90% |

## Frameworks de Teste
| Framework | Uso |
|-----------|-----|
| JUnit 5 (5.11+) | Framework base |
| AssertJ (3.26+) | Assertions (ÚNICO permitido) |
| Testcontainers | PostgreSQL para integration tests |
| REST Assured | Testes de API REST |
| Quarkus Test | @QuarkusTest, @QuarkusIntegrationTest |
| JaCoCo (0.8+) | Cobertura |
| Awaitility | Testes assíncronos (socket, timeout) |

## Proibições
- ❌ **NUNCA** usar `assertEquals`, `assertTrue`, `assertFalse` do JUnit — SEMPRE AssertJ
- ❌ **NUNCA** usar Mockito ou qualquer framework de mock para lógica de domínio
- ✅ Mockito PERMITIDO apenas para: clientes externos, serviços de rede, clock
- ✅ Testcontainers para PostgreSQL real nos testes de integração

## Categorias de Teste

### 1. Testes Unitários (domain + engine)
```java
@Test
void authorizeTransaction_approvedCents_returnsResponseCode00() {
    // Arrange
    var engine = new CentsDecisionEngine();
    var amount = new BigDecimal("100.00"); // centavos .00 = aprovado

    // Act
    var result = engine.decide(amount);

    // Assert
    assertThat(result.responseCode()).isEqualTo("00");
    assertThat(result.isApproved()).isTrue();
}
```

### 2. Testes de Integração (Quarkus + DB)
```java
@QuarkusTest
@TestTransaction
class TransactionRepositoryTest {

    @Inject
    TransactionRepository repository;

    @Test
    void persist_validTransaction_savesToDatabase() {
        var entity = TransactionEntityFixture.aDebitSale();
        repository.persist(entity);

        assertThat(repository.findById(entity.getId())).isNotNull();
    }
}
```

### 3. Testes de API REST
```java
@QuarkusTest
class MerchantResourceTest {

    @Test
    void createMerchant_validPayload_returns201() {
        given()
            .contentType(ContentType.JSON)
            .body(MerchantFixture.validCreateRequest())
        .when()
            .post("/api/v1/merchants")
        .then()
            .statusCode(201)
            .body("mid", notNullValue());
    }
}
```

### 4. Testes de Socket TCP
```java
@QuarkusTest
class EchoTestIntegrationTest {

    @ConfigProperty(name = "simulator.socket.port")
    int port;

    @Test
    void echoTest_validMessage1804_returns1814() {
        try (var client = new TcpTestClient("localhost", port)) {
            byte[] request = buildEchoRequest(); // MTI 1804
            byte[] response = client.sendAndReceive(request);

            var isoResponse = unpack(response);
            assertThat(isoResponse.getMti()).isEqualTo("1814");
        }
    }
}
```

### 5. Testes de Contrato ISO 8583
```java
@ParameterizedTest
@CsvSource({
    "100.00, 00, APPROVED",
    "100.51, 51, INSUFFICIENT_FUNDS",
    "100.05, 05, GENERIC_ERROR",
    "100.14, 14, INVALID_CARD"
})
void centsRule_variousAmounts_correctResponseCode(
        String amount, String expectedRc, String expectedDescription) {
    var result = engine.decide(new BigDecimal(amount));
    assertThat(result.responseCode()).isEqualTo(expectedRc);
}
```

## Naming Convention
```
[methodUnderTest]_[scenario]_[expectedBehavior]
```
Exemplos:
- `processDebit_approvedAmount_returnsRC00`
- `parseReversal_missingOriginalData_throwsException`
- `findMerchant_nonExistentMid_returnsEmpty`

## Estrutura de Diretórios de Teste
```
src/test/java/com/bifrost/simulator/
├── domain/          # Testes unitários do domínio
├── engine/          # Testes do engine de decisão
├── adapter/
│   ├── inbound/
│   │   ├── socket/  # Testes de socket TCP
│   │   └── rest/    # Testes de API REST
│   └── outbound/
│       └── persistence/  # Testes de repositório
├── fixture/         # Test fixtures e builders
└── integration/     # Testes end-to-end
```

### 6. Testes de Performance (Gatling)

Framework: Gatling 3.x (Scala DSL ou Java DSL)
Objetivo: Validar SLAs de latência e throughput sob carga.

**Cenários Obrigatórios:**
- **Baseline:** 1 conexão, 100 mensagens sequenciais — p99 < 100ms
- **Carga Normal:** 10 conexões, 1000 msgs/conexão — p95 < 150ms, throughput > 500 TPS
- **Pico:** 50 conexões simultâneas, 100 msgs/conexão — sem erros, p99 < 500ms
- **Sustentado:** 10 conexões, 30 minutos contínuos — sem memory leak, latência estável
- **Timeout:** Conexões com cenário de timeout (RULE-002) — não bloqueia outras

**Métricas Coletadas:**
- Latência: p50, p75, p95, p99
- Throughput: transações por segundo (TPS)
- Erros: taxa de erro < 0.1%
- Memória: RSS não deve crescer > 10% durante teste sustentado
- Conexões: todas devem ser reutilizadas (persistent)

**Estrutura de Diretório:**
```
src/test/gatling/
├── simulations/
│   ├── BaselineSimulation.scala
│   ├── NormalLoadSimulation.scala
│   ├── PeakLoadSimulation.scala
│   └── SustainedLoadSimulation.scala
├── protocol/
│   └── Iso8583Protocol.scala    # Custom Gatling protocol for TCP/ISO
└── feeders/
    └── TransactionFeeder.scala  # Gerador de dados ISO 8583
```

**Execução:**
```bash
mvn gatling:test -Dgatling.simulationClass=BaselineSimulation
mvn gatling:test -Dgatling.simulationClass=NormalLoadSimulation
```

### 7. Testes de Integração com Banco de Dados

#### Padrão Atual: H2 MODE=PostgreSQL (desde STORY-015)

O projeto usa **H2 em modo PostgreSQL** como padrão para testes de integração. Isso elimina a necessidade de Docker/Testcontainers e acelera significativamente o ciclo de testes.

**Configuração em `application-test.properties`:**
```properties
quarkus.datasource.db-kind=h2
quarkus.datasource.jdbc.url=jdbc:h2:mem:testdb;MODE=PostgreSQL;DATABASE_TO_LOWER=TRUE;DEFAULT_NULL_ORDERING=HIGH
quarkus.datasource.username=sa
quarkus.datasource.password=
quarkus.hibernate-orm.database.generation=drop-and-create
quarkus.hibernate-orm.database.default-schema=simulator
quarkus.flyway.enabled=false
```

**Quando usar H2 vs Testcontainers:**
| Cenário | Banco |
|---------|-------|
| Testes unitários de repositório | H2 (padrão) |
| Testes de API REST (`@QuarkusTest`) | H2 (padrão) |
| Testes de socket TCP (`@QuarkusTest`) | H2 (padrão) |
| Validação de Flyway migrations | Testcontainers (PostgreSQL real) |
| Queries com features exclusivas PostgreSQL | Testcontainers (PostgreSQL real) |
| Performance/volume (EXPLAIN ANALYZE) | Testcontainers (PostgreSQL real) |

#### Alternativa: Testcontainers (Quando Necessário)

Framework: Testcontainers 1.19+ com PostgreSQL
Objetivo: Validar integração REAL com banco de dados quando H2 não é suficiente.

**Configuração Base:**
```java
@QuarkusTest
@TestProfile(TestcontainersProfile.class)
class TransactionRepositoryIT {

    @Container
    static PostgreSQLContainer<?> postgres = new PostgreSQLContainer<>("postgres:16-alpine")
        .withDatabaseName("authorizer_test")
        .withUsername("test")
        .withPassword("test")
        .withInitScript("db/init-test.sql");

    // Quarkus DevServices pode gerenciar isso automaticamente
    // mas explícito garante controle total
}
```

**Cenários Obrigatórios:**
- **CRUD completo:** Criar, ler, atualizar, deletar transações
- **Concorrência:** Transações simultâneas no mesmo merchant — sem deadlock
- **Migration:** Flyway migrations executam sem erro em banco limpo
- **Rollback:** Migration com erro faz rollback correto
- **Volume:** Inserir 10.000 transações — query por merchant < 50ms
- **Índices:** Queries usam índices planejados (EXPLAIN ANALYZE)
- **Constraints:** Violações de unique/FK/check retornam erro adequado

**Isolamento:**
- `@TestTransaction` para rollback automático por teste
- Cada teste class pode ter dados de setup em `@BeforeEach`
- Testcontainers reutiliza container entre testes da mesma classe

**Naming:**
```
[repository/entity]_[operation]_[scenario]
transactionRepository_findByMerchant_returnsPagedResults
flyway_migration_appliesAllVersionsCleanly
```

### 8. Testes End-to-End (E2E)

Framework: @QuarkusIntegrationTest + TcpTestClient + Testcontainers
Objetivo: Validar fluxo completo: TCP → Parse → Process → DB → Response

**Cenário E2E Completo:**
```
Client TCP → [2-byte header + ISO msg] → Servidor
    → RecordParser (framing)
    → Unpack ISO 8583
    → Validar campos
    → Decision Engine (cents rule)
    → Persistir transação (PostgreSQL real)
    → Pack resposta ISO 8583
    → [2-byte header + ISO resp] → Client TCP
```

**Cenários Obrigatórios:**
- **Happy Path:** 0200 compra aprovada (centavos=00) → 0210 com RC=00 + transação no DB
- **Recusa:** 0200 com centavos=51 → 0210 com RC=51 + transação no DB com status DECLINED
- **Reversal completo:** 0200 aprovado → 0400 reversal → ambos no DB
- **Echo:** 0800 → 0810 (sem persistência)
- **Múltiplas mensagens:** 5 transações na mesma conexão TCP
- **Conexão persistente:** Enviar msg, esperar, enviar outra — conexão mantida
- **Timeout:** Mensagem com flag timeout → resposta após 35s, conexão mantida
- **Erro de parse:** Mensagem malformada → resposta de erro, conexão mantida
- **Multi-version:** Mesmo cenário com ISO 1987, 1993, 2021

**Estrutura:**
```
src/test/java/.../integration/
├── e2e/
│   ├── PurchaseE2ETest.java         # Fluxo compra completo
│   ├── ReversalE2ETest.java         # Fluxo cancelamento
│   ├── NetworkManagementE2ETest.java # Echo test
│   ├── PersistentConnectionE2ETest.java # Multi-msg, idle, timeout
│   └── MultiVersionE2ETest.java     # Mesmo cenário, 3 versões ISO
├── fixture/
│   ├── TcpTestClient.java          # Client TCP com framing
│   ├── IsoMessageBuilder.java      # Builder para mensagens de teste
│   └── TestTransactionData.java    # Dados de teste centralizados
└── config/
    └── TestcontainersProfile.java   # Profile com PostgreSQL container
```

**TcpTestClient para E2E:**
```java
public class TcpTestClient implements AutoCloseable {
    private final Socket socket;
    private final DataInputStream in;
    private final DataOutputStream out;

    public TcpTestClient(String host, int port) {
        this.socket = new Socket(host, port);
        this.socket.setKeepAlive(true);
        this.in = new DataInputStream(socket.getInputStream());
        this.out = new DataOutputStream(socket.getOutputStream());
    }

    public byte[] sendAndReceive(byte[] isoMessage) {
        // Write: 2-byte length + message
        out.writeShort(isoMessage.length);
        out.write(isoMessage);
        out.flush();

        // Read: 2-byte length + response
        int responseLength = in.readUnsignedShort();
        byte[] response = new byte[responseLength];
        in.readFully(response);
        return response;
    }

    // Permite enviar sem receber (para testes de pipeline)
    public void send(byte[] isoMessage) { ... }
    public byte[] receive() { ... }

    // Mantém conexão aberta entre chamadas (persistent)
    public boolean isConnected() { return socket.isConnected() && !socket.isClosed(); }

    @Override
    public void close() { socket.close(); }
}
```

## Test Fixtures

### Padrão de Fixture — Classes Utilitárias Estáticas

Centralizar dados de teste em classes `final` com construtor privado e métodos `static`:

```java
// ✅ CORRETO — Domain fixture (dados de domínio)
public final class MerchantFixture {

    private MerchantFixture() {}

    public static final String VALID_CNPJ = "12345678000190";
    public static final String VALID_CPF = "12345678901";

    public static Merchant aMerchant(String mid) {
        return new Merchant(mid, "Test Store LTDA", "TestStore", VALID_CNPJ, List.of("5411"),
            new Address("Test St", "100", null, "Test City", "SP", "01000000"),
            new MerchantConfiguration(false, 0), MerchantStatus.ACTIVE);
    }

    public static Terminal aTerminal(String tid, Long merchantId) {
        return new Terminal(tid, merchantId, "PAX-A920", "SN123456",
            new TerminalConfiguration(false, 0), TerminalStatus.ACTIVE);
    }

    public static Terminal aTerminalWithTimeout(String tid, Long merchantId) {
        return new Terminal(tid, merchantId, "PAX-A920", "SN123456",
            new TerminalConfiguration(true, 35), TerminalStatus.ACTIVE);
    }
}
```

```java
// ✅ CORRETO — ISO fixture (mensagens ISO 8583)
public final class IsoMessageFixture {

    private IsoMessageFixture() {}

    private static final String DEFAULT_PAN = "4111111111111111";
    private static final String DEFAULT_TID = "TERM0001";
    private static final String DEFAULT_MID = "MID000000000001";

    // Overloads com especificidade crescente
    public static byte[] anEchoRequest() { ... }
    public static byte[] anEchoRequestWithStan(String stan) { ... }
    public static byte[] anEchoRequestWithFields(Map<Integer, String> fields) { ... }

    public static byte[] aDebitSaleRequest() { ... }
    public static byte[] aDebitSaleRequestWithAmount(String amount) { ... }
    public static byte[] aDebitSaleRequestWithAmountAndStan(String amount, String stan) { ... }
    public static byte[] aDebitSaleRequestWithAmountAndMerchant(String amount, String tid, String mid) { ... }
}
```

**Regras de Fixture:**
- `final class` + `private` constructor (nunca instanciar)
- Todos os métodos `static`
- Naming: `a{Entity}()` ou `a{Entity}With{Variação}()`
- Constantes para valores default (PAN, TID, MID, CNPJ)
- Domain fixtures em `fixture/` package do teste
- ISO fixtures separadas das domain fixtures

## Unicidade de Dados em Testes REST

Testes REST que criam recursos (POST) DEVEM gerar identificadores únicos para evitar conflitos entre testes:

```java
// ✅ CORRETO — MID/TID único por execução
private String uniqueMid() {
    return String.valueOf(System.nanoTime() % 1_000_000_000L);
}

@Test
void createMerchant_validPayload_returns201() {
    var mid = uniqueMid();
    given()
        .contentType(ContentType.JSON)
        .body("""
            {"mid": "%s", "name": "Test", "document": "12345678000190", "mcc": "5411"}
            """.formatted(mid))
    .when()
        .post("/api/v1/merchants")
    .then()
        .statusCode(201);
}
```

**Regras:**
- `System.nanoTime() % 1_000_000_000L` gera valores únicos dentro do tamanho de MID (15 chars) e TID (8 chars)
- NUNCA usar MIDs/TIDs fixos em testes que fazem POST — causa `409 Conflict` ao re-executar
- Testes que validam duplicidade (409) devem criar o recurso no próprio teste antes de tentar duplicar

## Awaitility para Recursos Assíncronos

Testes que dependem de recursos assíncronos (socket TCP, conexões) DEVEM usar Awaitility:

```java
// ✅ CORRETO — Aguardar socket estar listening antes de conectar
@QuarkusTest
class SocketIntegrationTest {

    @Inject
    TcpServer server;

    @ConfigProperty(name = "simulator.socket.port")
    int port;

    @BeforeEach
    void waitForServer() {
        await().atMost(10, SECONDS).until(() -> server.isListening());
    }

    @Test
    void echoTest_validMessage_returnsResponse() {
        try (var client = new TcpTestClient("localhost", port)) {
            // ... teste seguro, socket garantidamente ready
        }
    }
}
```

**Regras:**
- `await().atMost(10, SECONDS)` como timeout padrão para startup de recursos
- Usar em `@BeforeEach` para garantir pré-condição antes de cada teste
- NUNCA usar `Thread.sleep()` para aguardar recursos — usar Awaitility com condição
- Exceção: `Thread.sleep()` é permitido em testes que validam timeout (RULE-002)
