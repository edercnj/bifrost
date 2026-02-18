# Regra 08 — Configuração (Quarkus Profiles + SmallRye)

## Princípios
- **Configuração por perfil:** cada ambiente tem seu próprio arquivo de properties
- **Type-safe:** usar `@ConfigMapping` (SmallRye) em vez de `@ConfigProperty` para grupos
- **Hierarquia de override:** env var > profile property > base property > `@WithDefault`
- **Sem duplicação:** properties base ficam em `application.properties`, overrides específicos em `application-{profile}.properties`

## Estrutura de Arquivos

```
src/main/resources/
├── application.properties              # Base compartilhada (TODOS os perfis)
├── application-dev.properties          # Overrides para desenvolvimento local
├── application-test.properties         # Overrides para testes (H2, porta aleatória)
├── application-staging.properties      # Overrides para staging
└── application-prod.properties         # Overrides para produção
```

### Hierarquia de Override do Quarkus

```
1. Environment Variable (SIMULATOR_SOCKET_PORT=9583)     ← maior prioridade
2. System Property (-Dsimulator.socket.port=9583)
3. application-{profile}.properties                       ← override por perfil
4. application.properties                                 ← base compartilhada
5. @WithDefault("8583")                                   ← fallback em código
```

## application.properties (Base Compartilhada)

Contém APENAS configurações que são **iguais em todos os perfis** ou que servem como **default razoável**:

```properties
# Socket TCP
simulator.socket.port=8583
simulator.socket.host=0.0.0.0
simulator.socket.max-connections=100
simulator.socket.idle-timeout=300
simulator.socket.read-timeout=30
simulator.socket.length-header-bytes=2

# ISO 8583
simulator.iso.default-version=1993

# Datasource (PostgreSQL como padrão)
quarkus.datasource.db-kind=postgresql
quarkus.datasource.jdbc.url=${DB_URL:jdbc:postgresql://localhost:5432/authorizer_simulator}
quarkus.datasource.username=${DB_USER:simulator}
quarkus.datasource.password=${DB_PASSWORD:simulator}

# Hibernate
quarkus.hibernate-orm.database.default-schema=simulator
quarkus.hibernate-orm.database.generation=none

# Flyway
quarkus.flyway.enabled=true
quarkus.flyway.migrate-at-start=true
quarkus.flyway.default-schema=simulator

# Health
quarkus.health.extensions.enabled=true

# OpenTelemetry (desabilitado por padrão, habilitado em staging/prod)
quarkus.otel.enabled=false
```

## Diferenças por Perfil

| Configuração | dev | test | staging | prod |
|-------------|-----|------|---------|------|
| DB kind | postgresql (DevServices) | **h2** | postgresql | postgresql |
| Flyway | enabled | **disabled** | enabled | enabled |
| Hibernate generation | none | **drop-and-create** | none | none |
| Socket port | 8583 | **0** (aleatório) | 8583 | 8583 |
| OTel | disabled | disabled | **enabled** | **enabled** |
| Log format | text | text | **JSON** | **JSON** |
| Swagger UI | **included** | excluded | excluded | excluded |

### application-dev.properties
```properties
# DevServices gerencia PostgreSQL automaticamente
quarkus.devservices.enabled=true
quarkus.otel.enabled=false
quarkus.swagger-ui.always-include=true
```

### application-test.properties
```properties
# H2 em modo PostgreSQL — leve e rápido para testes
quarkus.datasource.db-kind=h2
quarkus.datasource.jdbc.url=jdbc:h2:mem:testdb;MODE=PostgreSQL;DATABASE_TO_LOWER=TRUE;DEFAULT_NULL_ORDERING=HIGH
quarkus.datasource.username=sa
quarkus.datasource.password=

# Hibernate gerencia schema (sem Flyway)
quarkus.hibernate-orm.database.generation=drop-and-create
quarkus.hibernate-orm.database.default-schema=simulator
quarkus.flyway.enabled=false

# Porta aleatória para evitar conflito em CI
simulator.socket.port=0

# Swagger desabilitado em testes
quarkus.swagger-ui.always-include=false
```

### application-staging.properties / application-prod.properties
```properties
quarkus.otel.enabled=true
quarkus.log.console.json=true
quarkus.log.level=INFO
```

## @ConfigMapping (SmallRye) — Padrão Obrigatório

Para **grupos de configuração** (3+ properties com prefixo comum), usar `@ConfigMapping` com interface:

```java
// ✅ CORRETO — @ConfigMapping com interface hierárquica
@ConfigMapping(prefix = "simulator")
public interface SimulatorConfig {

    SocketConfig socket();
    IsoConfig iso();

    interface SocketConfig {
        @WithDefault("8583")
        int port();

        @WithDefault("0.0.0.0")
        String host();

        @WithDefault("100")
        int maxConnections();

        @WithDefault("300")
        int idleTimeout();

        @WithDefault("30")
        int readTimeout();

        @WithDefault("2")
        int lengthHeaderBytes();
    }

    interface IsoConfig {
        @WithDefault("1993")
        String defaultVersion();
    }
}
```

**Uso no código:**
```java
@ApplicationScoped
public class TcpServer {
    private final SimulatorConfig config;

    @Inject
    public TcpServer(SimulatorConfig config) {
        this.config = config;
    }

    void start() {
        int port = config.socket().port();
        String host = config.socket().host();
        // ...
    }
}
```

### Quando Usar @ConfigProperty vs @ConfigMapping

| Cenário | Usar |
|---------|------|
| Propriedade isolada (1-2 properties) | `@ConfigProperty` |
| Grupo de 3+ properties com prefixo comum | `@ConfigMapping` (interface) |
| Configuração do simulador (`simulator.*`) | `SimulatorConfig` (já existe) |
| Propriedade do Quarkus (`quarkus.*`) | Apenas no `application.properties` |

```java
// ✅ CORRETO — property isolada
@ConfigProperty(name = "simulator.socket.port")
int port;

// ❌ ERRADO — grupo de properties sem @ConfigMapping
@ConfigProperty(name = "simulator.socket.port") int port;
@ConfigProperty(name = "simulator.socket.host") String host;
@ConfigProperty(name = "simulator.socket.max-connections") int maxConnections;
@ConfigProperty(name = "simulator.socket.idle-timeout") int idleTimeout;
// Deveria ser SimulatorConfig.socket()
```

## Anti-Padrões

- ❌ Duplicar property base em profiles — se é igual em todos os perfis, fica apenas em `application.properties`
- ❌ Usar `@ConfigProperty` para grupos de 3+ properties — usar `@ConfigMapping`
- ❌ Hardcodar valores de configuração no código Java — sempre externalizar
- ❌ Usar Testcontainers quando H2 `MODE=PostgreSQL` é suficiente para o teste
- ❌ Deixar OTel habilitado em dev/test — causa overhead desnecessário
- ❌ Usar `quarkus.hibernate-orm.database.generation=update` em produção — usar Flyway
- ❌ Esquecer `simulator.socket.port=0` no profile test — causa conflito de porta em CI
