# Regra 02 — Padrões de Código Java 21 + Quarkus

## Java 21 — Features Obrigatórias

| Feature                   | Uso                                        |
| ------------------------- | ------------------------------------------ |
| Records                   | DTOs, Value Objects, Eventos, Responses    |
| Sealed Interfaces         | Estratégias de decisão, tipos de transação |
| Pattern Matching (switch) | Roteamento de MTI, decisões por tipo       |
| Text Blocks               | Queries SQL complexas, templates de log    |
| Optional                  | Retorno de buscas (NUNCA retornar null)    |
| var                       | Variáveis locais com tipo óbvio            |

## Anti-Padrões (PROIBIDO)

- ❌ Lombok (Quarkus tem suas próprias facilidades)
- ❌ Retornar `null` — usar `Optional<T>` ou coleção vazia
- ❌ Números/strings mágicos — usar constantes ou enums
- ❌ `System.out.println` — usar `java.util.logging` ou SLF4J via Quarkus
- ❌ Field injection com `@Inject` em campos privados sem construtor — preferir constructor injection
- ❌ Bloquear event loop do Vert.x com operações síncronas longas
- ❌ Estado mutável em beans CDI `@ApplicationScoped`
- ❌ Usar reflection direta em código que roda em native (usar `@RegisterForReflection`)
- ❌ Inicialização estática pesada (static blocks com I/O, conexões) — incompatível com native
- ❌ Proxy dinâmico sem registro prévio — incompatível com GraalVM

## Quarkus — Padrões Obrigatórios

### CDI (Contexts and Dependency Injection)

```java
// ✅ CORRETO — Constructor Injection (assinatura em uma linha)
@ApplicationScoped
public class TransactionService {
    private final TransactionRepository repository;
    private final AuthorizationEngine engine;

    @Inject
    public TransactionService(TransactionRepository repository, AuthorizationEngine engine) {
        this.repository = repository;
        this.engine = engine;
    }
}

// ❌ ERRADO — Field Injection sem construtor
@ApplicationScoped
public class TransactionService {
    @Inject
    TransactionRepository repository;
}
```

### Panache — Repository Pattern

```java
// ✅ CORRETO — Repository Pattern com Panache
@ApplicationScoped
public class MerchantRepository implements PanacheRepository<MerchantEntity> {
    public Optional<MerchantEntity> findByMid(String mid) {
        return find("mid", mid).firstResultOptional();
    }
}
```

### REST Endpoints

```java
// ✅ CORRETO — RESTEasy Reactive
@Path("/api/v1/merchants")
@Produces(MediaType.APPLICATION_JSON)
@Consumes(MediaType.APPLICATION_JSON)
public class MerchantResource {

    @GET
    public List<MerchantResponse> list() { ... }

    @POST
    @Transactional
    public Response create(CreateMerchantRequest request) { ... }
}
```

## Naming Conventions

| Elemento        | Convenção                                | Exemplo                        |
| --------------- | ---------------------------------------- | ------------------------------ |
| Classe          | PascalCase                               | `TransactionHandler`           |
| Interface       | PascalCase (sem prefixo I)               | `AuthorizationEngine`          |
| Método          | camelCase, verbo                         | `processTransaction()`         |
| Variável        | camelCase                                | `responseCode`                 |
| Constante       | UPPER_SNAKE                              | `MAX_TIMEOUT_SECONDS`          |
| Enum            | PascalCase (tipo), UPPER_SNAKE (valores) | `TransactionType.DEBIT_SALE`   |
| Package         | lowercase                                | `com.bifrost.simulator.domain` |
| Entity          | PascalCase + Entity suffix               | `TransactionEntity`            |
| Repository      | PascalCase + Repository suffix           | `TransactionRepository`        |
| Resource (REST) | PascalCase + Resource suffix             | `MerchantResource`             |
| DTO Request     | PascalCase + Request suffix              | `CreateMerchantRequest`        |
| DTO Response    | PascalCase + Response suffix             | `MerchantResponse`             |

## Formatação

- Indentação: **4 espaços** (sem tabs)
- Largura máxima: **120 caracteres** por linha (relaxado de 100 para Quarkus)
- Chaves: **K&R style** (chave de abertura na mesma linha)
- Imports: sem wildcard (`*`), organizados (java → jakarta → com.bifrost → outros)

### Assinatura de Métodos — UMA LINHA

Assinaturas de métodos DEVEM ficar em uma única linha, incluindo todos os parâmetros.
Só quebrar em múltiplas linhas se ultrapassar 120 caracteres.

```java
// ✅ BOM — assinatura em uma linha
private byte[] routeMessage(String mti, IsoMessage isoMessage, byte[] rawMessage, ConnectionContext context) {
    return switch (mti) {
        case MTI_ECHO_REQUEST -> handleEchoRequest(isoMessage, rawMessage, context);
        case MTI_DEBIT_REQUEST -> handleDebitRequest(isoMessage, rawMessage, context);
        default -> {
            LOG.warnf("Unsupported MTI: %s from connection %s", mti, context.connectionId());
            yield buildErrorResponse(RESPONSE_CODE_INVALID_TRANSACTION);
        }
    };
}

// ❌ RUIM — quebra desnecessária de parâmetros
private byte[] routeMessage(
        String mti,
        IsoMessage isoMessage,
        byte[] rawMessage,
        ConnectionContext context) {
```

### Código Limpo e Conciso — Sem Ruído

- ❌ **PROIBIDO** comentários óbvios que repetem o que o código já diz
- ❌ **PROIBIDO** Javadoc boilerplate vazio (`@param name the name`, `@return the result`)
- ✅ Código auto-documentável: nomes claros dispensam comentários
- ✅ Comentários APENAS quando explicam o **porquê**, nunca o **o quê**

```java
// ❌ RUIM — comentário que repete o código
/** Returns the response code. */
public String getResponseCode() { return responseCode; }

// ❌ RUIM — Javadoc boilerplate sem valor
/**
 * Process the transaction.
 * @param request the request
 * @return the result
 */
public TransactionResult process(IsoMessage request) { ... }

// ✅ BOM — sem comentário, o nome já explica tudo
public TransactionResult processDebitTransaction(IsoMessage request) { ... }

// ✅ BOM — comentário explica regra de negócio não óbvia
// Cents .00 to .50 = approved, .51+ maps to specific RC (RULE-001)
var responseCode = centsDecisionEngine.decide(amount);
```

## Clean Code (CC-01 a CC-07)

### CC-01: Nomes Reveladores de Intenção

```java
// ✅ BOM
TransactionResult authorizeTransaction(IsoMessage request)
// ❌ RUIM
Object process(Object msg)
```

**Regras de Naming (Clean Code Cap. 2):**

- Nomes devem revelar intenção: `elapsedTimeInMs` não `d`
- Evitar desinformação: não usar `accountList` se não é `List` — usar `accounts` ou `accountGroup`
- Distinções significativas: `source` / `destination` não `a1` / `a2`
- Nomes pronunciáveis: `createdAt` não `crtdTmst`
- Nomes buscáveis: constantes nomeadas, não literais soltos no código
- Sem prefixos húngaros: `name` não `strName`, `count` não `iCount`
- Sem mapeamento mental: `merchant` não `m`, `transaction` não `t` (exceto lambdas curtas com contexto óbvio)
- Verbos para métodos: `processTransaction()`, `extractAmount()`, `buildResponse()`
- Substantivos para classes: `TransactionHandler`, `CentsDecisionEngine`, `MerchantRepository`

### CC-02: Funções Fazem UMA Coisa

- Máximo **25 linhas** por método (relaxado de 20 para incluir CDI boilerplate)
- Máximo **4 parâmetros** (relaxado de 3 para incluir injeções)
- Se precisa de mais → criar um Record como parâmetro
- **Um nível de abstração por função** (Stepdown Rule): leia o método de cima para baixo como uma narrativa
- ❌ **PROIBIDO** `boolean` flag como parâmetro — criar dois métodos distintos
- ❌ **PROIBIDO** efeitos colaterais ocultos: método `validateTransaction()` NÃO deve persistir

```java
// ✅ BOM — um nível de abstração, lê como narrativa
public TransactionResult authorizeDebitTransaction(IsoMessage request) {
    var amount = extractAmount(request);
    var responseCode = centsDecisionEngine.decide(amount);
    var transaction = buildTransaction(request, responseCode);
    persistencePort.save(transaction);
    return buildResponse(request, responseCode, transaction);
}

// ❌ RUIM — mistura níveis de abstração
public TransactionResult authorizeDebitTransaction(IsoMessage request) {
    byte[] field4 = request.getField(4);
    String amountStr = new String(field4, StandardCharsets.US_ASCII);
    var amount = new BigDecimal(amountStr).movePointLeft(2);
    // ... 30 linhas misturando parsing baixo-nível com lógica de negócio
}

// ❌ RUIM — flag argument
public void processTransaction(IsoMessage msg, boolean isReversal) { ... }
// ✅ BOM — métodos separados
public void processDebitSale(IsoMessage msg) { ... }
public void processReversal(IsoMessage msg) { ... }
```

### CC-03: Responsabilidade Única

- Máximo **250 linhas** por classe (relaxado de 200 para Entities com JPA annotations)
- Uma classe = um motivo para mudar

### CC-04: Sem Valores Mágicos

```java
// ✅ BOM
private static final String RESPONSE_APPROVED = "00";
private static final int TIMEOUT_SECONDS = 35;
// ❌ RUIM
if (responseCode.equals("00")) ...
Thread.sleep(35000);
```

### CC-05: DRY (Don't Repeat Yourself)

- Se copia código → extrair método ou classe utilitária

### CC-06: Tratamento de Erros Rico

```java
// ✅ BOM — Exceção com contexto
throw new TransactionProcessingException(
    "Failed to authorize transaction",
    Map.of("mti", mti, "stan", stan, "mid", merchantId)
);
```

- NUNCA retornar `null` — usar `Optional<T>` ou coleção vazia
- NUNCA passar `null` como argumento — usar overload ou Optional
- Preferir unchecked exceptions (RuntimeException) — checked exceptions poluem a assinatura
- Catch no nível certo: capturar exceções onde você pode tratar, não onde é conveniente

### CC-07: Código Auto-Documentável

- Javadoc APENAS quando agrega valor real (interfaces públicas de port, regras de negócio complexas)
- **PROIBIDO** Javadoc boilerplate que repete o nome do método ou parâmetros
- Comentários inline APENAS para lógica de negócio não óbvia (ex: regra de centavos)
- Se o nome do método já explica o que faz → NÃO adicionar Javadoc

### CC-08: Formatação Vertical (Clean Code Cap. 5)

**Linhas em branco separam CONCEITOS. Ausência de linhas em branco agrupa RELACIONADOS.**

```java
// ✅ BOM — linhas em branco entre conceitos diferentes
@ApplicationScoped
public class DebitAuthorizationHandler {

    private static final Logger LOG = Logger.getLogger(DebitAuthorizationHandler.class);
    private static final String MTI_DEBIT_RESPONSE = "1210";

    private final CentsDecisionEngine decisionEngine;
    private final PersistencePort persistencePort;

    @Inject
    public DebitAuthorizationHandler(CentsDecisionEngine decisionEngine, PersistencePort persistencePort) {
        this.decisionEngine = decisionEngine;
        this.persistencePort = persistencePort;
    }

    public TransactionResult process(IsoMessage request) {
        var amount = extractAmount(request);
        var responseCode = decisionEngine.decide(amount);

        var transaction = buildTransaction(request, responseCode);
        persistencePort.save(transaction);

        return buildResponse(request, responseCode, transaction);
    }

    private BigDecimal extractAmount(IsoMessage request) {
        // ...
    }

    private Transaction buildTransaction(IsoMessage request, String responseCode) {
        // ...
    }

    private TransactionResult buildResponse(IsoMessage request, String responseCode, Transaction tx) {
        // ...
    }
}
```

**Regras de espaçamento vertical:**

| Onde                                   | Linha em branco? | Motivo                                |
| -------------------------------------- | ---------------- | ------------------------------------- |
| Entre constantes e campos              | ✅ Sim           | Separa configuração de estado         |
| Entre campos e construtor              | ✅ Sim           | Separa estado de inicialização        |
| Entre construtor e métodos públicos    | ✅ Sim           | Separa inicialização de comportamento |
| Entre métodos                          | ✅ Sim, sempre   | Cada método é um conceito             |
| Dentro de método: entre blocos lógicos | ✅ Sim           | Separa etapas de processamento        |
| Dentro de método: linhas relacionadas  | ❌ Não           | Mantém coesão visual                  |
| Entre import groups                    | ✅ Sim           | java → jakarta → com.bifrost          |
| Após abertura de classe `{`            | ❌ Não           | Linha em branco logo após `{` é ruído |
| Antes de fechamento `}`                | ❌ Não           | Linha em branco antes de `}` é ruído  |

**Ordenação dentro da classe (Newspaper Rule):**

1. Constantes (`private static final`)
2. Logger
3. Campos de instância (`private final`)
4. Construtor(es)
5. Métodos públicos (API da classe)
6. Métodos package-private
7. Métodos privados (na ordem em que são chamados pelos públicos)

### CC-09: Lei de Demeter (Não Fale com Estranhos)

```java
// ❌ RUIM — train wreck, acopla 3 objetos
var mcc = transaction.getMerchant().getTerminal().getMcc();

// ✅ BOM — pede direto para quem sabe
var mcc = transaction.getMerchantMcc();
```

### CC-10: Organização de Classes (Clean Code Cap. 10)

- Classes devem ser **pequenas** — medidas por responsabilidades, não por linhas
- Alta coesão: métodos usam a maioria dos campos da classe
- Se um subgrupo de métodos usa apenas um subgrupo de campos → extrair classe
- Preferir muitas classes pequenas a poucas classes grandes

## SOLID

### SRP — Single Responsibility

Cada classe tem UMA razão para mudar:

- `SocketServer` → gerencia conexões TCP
- `MessageRouter` → roteia por MTI
- `DebitAuthorizationHandler` → processa débito
- `CentsDecisionEngine` → decide RC por centavos

### OCP — Open/Closed

Novo tipo de transação = nova classe Handler, NUNCA modifica handlers existentes.
Usar `sealed interface TransactionHandler` com `permits`.

### LSP — Liskov Substitution

Todo `TransactionHandler` deve ser substituível sem quebrar o `MessageRouter`.

### ISP — Interface Segregation

Interfaces pequenas e focadas:

- `TransactionHandler` → processTransaction()
- `Persistable` → persist(), find()
- `HealthCheckable` → healthCheck()

### DIP — Dependency Inversion

- Domínio NUNCA depende de infraestrutura
- Use CDI `@Inject` com interfaces, não implementações concretas

## Mapper Pattern (Classes Utilitárias Estáticas)

Mappers convertem entre camadas da arquitetura hexagonal. Existem dois tipos:

### DTO Mappers (Adapter Inbound REST)

Localização: `adapter.inbound.rest.mapper`
Responsabilidade: Converter entre DTOs REST (request/response) e modelos de domínio.

```java
// ✅ CORRETO — final class + private constructor + métodos static
public final class MerchantDtoMapper {

    private MerchantDtoMapper() {}

    public static Merchant toDomain(CreateMerchantRequest request) {
        return new Merchant(
            request.mid(),
            request.name(),
            request.tradeName(),
            request.document(),
            List.of(request.mcc()),
            mapAddress(request.address()),
            mapConfiguration(request.configuration()),
            MerchantStatus.ACTIVE
        );
    }

    public static MerchantResponse toResponse(Merchant merchant) {
        return new MerchantResponse(
            merchant.id(),
            merchant.mid(),
            merchant.legalName(),
            maskDocument(merchant.document()),  // Masking no mapper de saída
            merchant.mccs(),
            mapAddressResponse(merchant.address()),
            mapConfigurationResponse(merchant.configuration()),
            merchant.status().name(),
            merchant.createdAt(),
            merchant.updatedAt()
        );
    }

    private static String maskDocument(String document) {
        if (document == null || document.length() < 5) return "****";
        return document.substring(0, 3) + "****" + document.substring(document.length() - 2);
    }
}
```

### Entity Mappers (Adapter Outbound Persistence)

Localização: `adapter.outbound.persistence.mapper`
Responsabilidade: Converter entre modelos de domínio e JPA Entities.

```java
// ✅ CORRETO — final class + private constructor + métodos static
public final class MerchantEntityMapper {

    private MerchantEntityMapper() {}

    public static MerchantEntity toEntity(Merchant merchant) {
        var entity = new MerchantEntity();
        entity.setMid(merchant.mid());
        entity.setLegalName(merchant.legalName());
        entity.setDocument(merchant.document());
        entity.setMccs(String.join(",", merchant.mccs()));
        // ...
        return entity;
    }

    public static Merchant toDomain(MerchantEntity entity) {
        return new Merchant(
            entity.getId(),
            entity.getMid(),
            entity.getLegalName(),
            entity.getDocument(),
            Arrays.asList(entity.getMccs().split(",")),
            // ...
        );
    }
}
```

**Regras de Mapper:**

| Regra | Detalhe |
|-------|---------|
| Estrutura | `final class` + `private` constructor + métodos `static` |
| CDI | SEM `@ApplicationScoped` — não é bean CDI |
| Reflection | SEM `@RegisterForReflection` — não é serializado |
| MapStruct | **PROIBIDO** — incompatível com native build sem configuração extra |
| Masking | Lógica de masking (documento, PAN) vive no mapper que **expõe** dados externamente |
| Null safety | Verificar nulls em campos opcionais (address, configuration) antes de mapear |
| Localização | DTO Mapper em `adapter.inbound.rest.mapper`, Entity Mapper em `adapter.outbound.persistence.mapper` |

> **Exceção:** Mappers que precisam de dependências injetadas (ex: `ObjectMapper` para JSON) PODEM ser `@ApplicationScoped` com constructor injection. Nesse caso, usam métodos de instância em vez de `static`.

## Domain Exception com Contexto

Exceções de domínio seguem um padrão consistente:

```java
// ✅ CORRETO — RuntimeException + contexto + getter + String.formatted()
public class MerchantNotFoundException extends RuntimeException {

    private final String identifier;

    public MerchantNotFoundException(String identifier) {
        super("Merchant not found: %s".formatted(identifier));
        this.identifier = identifier;
    }

    public String getIdentifier() {
        return identifier;
    }
}

// ✅ CORRETO — Masking de dados sensíveis na mensagem
public class InvalidDocumentException extends RuntimeException {

    private final String document;

    public InvalidDocumentException(String document) {
        super("Invalid document: %s****%s".formatted(
            document.substring(0, 3),
            document.substring(document.length() - 2)));
        this.document = document;
    }

    public String getDocument() {
        return document;
    }
}
```

**Regras de Domain Exception:**

| Regra | Detalhe |
|-------|---------|
| Herança | Extends `RuntimeException` (unchecked) — NUNCA checked exceptions |
| Contexto | Campo privado com o valor que causou o erro (mid, tid, identifier) |
| Getter | Getter para o campo de contexto — usado pelo ExceptionMapper |
| Mensagem | `String.formatted()` — NUNCA concatenação com `+` |
| Dados sensíveis | Mascarar na mensagem da exceção (documento, PAN) |
| Localização | `domain.model` ou `domain.exception` package |
| Naming | `{Entidade}{Problema}Exception` — ex: `MerchantNotFoundException`, `TerminalAlreadyExistsException` |

## @RegisterForReflection em DTOs REST

**Obrigatório** em TODOS os records usados em serialização/desserialização REST (Jackson):

```java
// ✅ Obrigatório em requests
@RegisterForReflection
public record CreateMerchantRequest(...) {}

// ✅ Obrigatório em responses
@RegisterForReflection
public record MerchantResponse(...) {}

// ✅ Obrigatório em error responses
@RegisterForReflection
public record ProblemDetail(...) {}

// ✅ Obrigatório em wrappers genéricos
@RegisterForReflection
public record PaginatedResponse<T>(...) {
    @RegisterForReflection
    public record PaginationInfo(...) {}  // Nested record TAMBÉM precisa
}

// ✅ Obrigatório em nested records de request/response
@RegisterForReflection
public record AddressRequest(...) {}
```

**Onde é obrigatório:**
- Requests REST (records com `@NotBlank`, `@Size`, etc.)
- Responses REST (records retornados por endpoints)
- ProblemDetail e variantes de erro
- PaginatedResponse e PaginationInfo
- Nested records usados dentro de requests/responses
- Enums desserializados via Jackson

**Onde NÃO é necessário:**
- JPA Entities (Hibernate/Panache registra automaticamente)
- Domain models internos que nunca passam por Jackson
- Mappers e classes utilitárias (não serializadas)

## Quarkus Native — Restrições Obrigatórias

O projeto usa **Quarkus Native Build** (GraalVM/Mandrel) para produção. Isso impõe restrições adicionais no código:

### Compatibilidade com Native

| Permitido                                            | Proibido                                |
| ---------------------------------------------------- | --------------------------------------- |
| CDI (`@ApplicationScoped`, `@Inject`)                | Reflection sem `@RegisterForReflection` |
| Records (nativamente suportados)                     | `Class.forName()` dinâmico              |
| Sealed interfaces (nativamente suportados)           | Proxies dinâmicos sem configuração      |
| Jackson serialization (com `@RegisterForReflection`) | Inicialização estática com I/O          |
| Panache repositories                                 | Classloading dinâmico em runtime        |
| Vert.x handlers                                      | `java.lang.reflect.Proxy` sem registro  |

### Anotações Obrigatórias para Native

```java
// ✅ DTOs que serão serializados via Jackson (REST API)
@RegisterForReflection
public record MerchantResponse(String mid, String name, String status) {}

// ✅ Entities JPA (Hibernate já registra automaticamente via Panache)
// NÃO precisa de @RegisterForReflection se usar Panache

// ✅ Enums usados em desserialização
@RegisterForReflection
public enum TransactionStatus { PENDING, APPROVED, DENIED, REVERSED }
```

### Build Profiles

```properties
# Dev (JVM mode — hot reload)
mvn quarkus:dev

# Test (JVM mode — Testcontainers)
mvn verify

# Produção (Native — GraalVM/Mandrel)
mvn package -Dnative -Dquarkus.native.container-build=true
```

### Targets de Performance (Native)

| Métrica               | Target     |
| --------------------- | ---------- |
| Startup time          | < 100ms    |
| RSS Memory (idle)     | < 128MB    |
| First request latency | < 50ms     |
| Throughput (ISO 8583) | > 1000 TPS |

## Clean Code — Referência Expandida

O projeto segue rigorosamente os princípios de **Clean Code** (Robert C. Martin). As regras CC-01 a CC-07 acima são OBRIGATÓRIAS, mas seguem diretrizes expandidas:

### Funções Limpas

```java
// ✅ BOM — Função pequena, faz UMA coisa, nome descritivo
public TransactionResult authorizeDebitTransaction(IsoMessage request) {
    var amount = extractAmount(request);
    var responseCode = centsDecisionEngine.decide(amount);
    var transaction = buildTransaction(request, responseCode);
    persistencePort.save(transaction);
    return buildResponse(request, responseCode, transaction);
}

// ❌ RUIM — Função faz muitas coisas, nome genérico
public Object process(Object msg) {
    // 50 linhas de código misturando parsing, validação, persistência e resposta
}
```

### Tratamento de Erros como Cidadão de Primeira Classe

```java
// ✅ BOM — Hierarquia de exceções rica, contexto completo
public sealed interface SimulatorException permits
    TransactionProcessingException,
    MessageParsingException,
    MerchantNotFoundException,
    TimeoutSimulationException {

    String message();
    Map<String, Object> context();
}

// ✅ BOM — Cada exceção carrega contexto suficiente para debug
throw new TransactionProcessingException(
    "Cents rule returned denial",
    Map.of("mti", "1200", "amount", "100.51", "rc", "51", "stan", "123456")
);
```

### Command-Query Separation (CQS)

```java
// ✅ BOM — Comandos não retornam, queries não modificam estado
void persistTransaction(Transaction tx);                     // Command
Optional<Transaction> findByStanAndDate(String stan, String date); // Query

// ❌ RUIM — Mistura comando e query
Transaction saveAndReturn(Transaction tx); // Command que retorna = ambíguo
```

## SOLID — Referência Expandida com Exemplos do Projeto

### SRP — Single Responsibility (Exemplos Concretos)

```java
// ✅ Cada classe tem UMA razão para mudar
class TcpServer { }                    // Razão: protocolo de rede muda
class MessageFrameDecoder { }          // Razão: framing protocol muda
class MessageRouter { }                // Razão: regras de roteamento mudam
class CentsDecisionEngine { }          // Razão: regra de centavos muda
class TransactionRepository { }        // Razão: schema do banco muda
class MerchantResource { }             // Razão: contrato da API REST muda

// ❌ RUIM — Classe faz tudo (God Class)
class TransactionManager {
    void receiveFromSocket() { }       // Rede
    void parseIsoMessage() { }         // Parsing
    void validateMcc() { }             // Negócio
    void saveToDatabase() { }          // Persistência
    void buildResponse() { }           // Serialização
}
```

### OCP — Open/Closed (Strategy Pattern para Handlers)

```java
// ✅ Novo tipo de transação = NOVA classe, ZERO mudança nas existentes
public sealed interface TransactionHandler permits
    DebitSaleHandler,
    CreditSaleHandler,
    ReversalHandler,
    PreAuthHandler,
    EchoTestHandler,
    VoucherHandler,
    TransportHandler {

    boolean supports(String mti, String processingCode);
    TransactionResult process(IsoMessage request);
}

// ✅ Router usa polimorfismo, NUNCA switch/if-else em MTI
@ApplicationScoped
public class MessageRouter {
    private final List<TransactionHandler> handlers;

    public TransactionResult route(IsoMessage message) {
        return handlers.stream()
            .filter(h -> h.supports(message.getMti(), message.getProcessingCode()))
            .findFirst()
            .orElseThrow(() -> new UnsupportedTransactionException(message.getMti()))
            .process(message);
    }
}
```

### DIP — Dependency Inversion (Ports & Adapters na Prática)

```java
// ✅ Domain define PORT (interface)
// domain/port/outbound/PersistencePort.java
public interface PersistencePort {
    void save(Transaction transaction);
    Optional<Transaction> findByStanAndDate(String stan, String date);
}

// ✅ Adapter IMPLEMENTA o port
// adapter/outbound/persistence/PostgresPersistenceAdapter.java
@ApplicationScoped
public class PostgresPersistenceAdapter implements PersistencePort {
    private final TransactionRepository repository;
    private final TransactionEntityMapper mapper;
    // ...
}

// ✅ Application usa o PORT, não o adapter
// application/AuthorizeTransactionUseCase.java
@ApplicationScoped
public class AuthorizeTransactionUseCase {
    private final PersistencePort persistence; // Interface, não PostgresAdapter
    // ...
}
```
