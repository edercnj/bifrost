---
name: quarkus-dev
description: "Quarkus development guide for the authorizer-simulator. Covers dev mode with hot reload, testing, building, and configuration. Use for: 'run dev mode', 'mvn quarkus:dev', 'setup development', 'configure quarkus'."
allowed-tools: Bash, Read, Write
argument-hint: "[optional command]"
context: fork
agent: general-purpose
---

# Quarkus Development Guide

## Descrição

Guia para desenvolvimento com Quarkus no contexto do simulador de autorizador ISO 8583.

## Comandos Essenciais

### Dev Mode (Hot Reload)

```bash
mvn quarkus:dev
```

Inicia o servidor em modo desenvolvimento com hot reload automático. Pressione `w` para alternar entre as opções:
- `w` — watch mode (recompila ao detectar mudanças)
- `d` — debug mode
- `q` — quit

### Build

```bash
# Build JAR
mvn clean package

# Build Native (GraalVM) — requer instalação do GraalVM
mvn package -Dnative

# Build Docker image
mvn quarkus:image-build
```

### Build Nativo (Produção)

```bash
# Build nativo em container (não requer GraalVM local)
mvn package -Dnative -Dquarkus.native.container-build=true

# Build nativo com Mandrel específico
mvn package -Dnative \
    -Dquarkus.native.container-build=true \
    -Dquarkus.native.builder-image=quay.io/quarkus/ubi-quarkus-mandrel-builder-image:jdk-21

# Rodar binário nativo localmente
./target/*-runner

# Docker build nativo
docker build -f src/main/docker/Dockerfile.native -t authorizer-simulator:native .

# Testar compatibilidade native (sem compilar)
mvn verify -Dnative -Dquarkus.native.enabled=false -Dquarkus.test.native-image-profile=test
```

### Testes

```bash
# Testes unitários apenas
mvn test

# Testes unitários + integração
mvn verify

# Rodar testes com profile específico
mvn test -Dquarkus.test.profile=test

# Rodar teste específico
mvn test -Dtest=TransactionRepositoryTest

# Rodar com cobertura
mvn clean verify jacoco:report
```

## Configuração (application.properties)

### Localização

- Dev: `src/main/resources/application-dev.properties`
- Test: `src/main/resources/application-test.properties`
- Prod: `src/main/resources/application.properties`

### Aplicação

```properties
quarkus.application.name=authorizer-simulator
quarkus.application.version=${project.version}
quarkus.http.port=8080
quarkus.http.ssl.certificate.path=${SSL_CERT_PATH:}
```

### Socket TCP ISO 8583

```properties
simulator.socket.port=8583
simulator.socket.timeout=30
simulator.socket.max-connections=100
simulator.socket.read-timeout=35000
simulator.socket.write-timeout=5000
```

### PostgreSQL

```properties
quarkus.datasource.db-kind=postgresql
quarkus.datasource.jdbc.url=jdbc:postgresql://localhost:5432/simulator
quarkus.datasource.username=simulator
quarkus.datasource.password=simulator
quarkus.datasource.jdbc.min-size=5
quarkus.datasource.jdbc.max-size=20
quarkus.datasource.jdbc.acquisition-timeout=5S
quarkus.datasource.jdbc.idle-removal-interval=15M
```

### Hibernate ORM

```properties
quarkus.hibernate-orm.database.generation=none
quarkus.hibernate-orm.log.sql=false
quarkus.hibernate-orm.log.bind-parameters=false
quarkus.hibernate-orm.second-level-caching-enabled=false
quarkus.hibernate-orm.packages=com.bifrost.simulator.adapter.outbound.persistence.entity
```

### Flyway

```properties
quarkus.flyway.migrate-at-start=true
quarkus.flyway.locations=db/migration
quarkus.flyway.baseline-on-migrate=false
quarkus.flyway.clean-disabled=true
quarkus.flyway.repair-at-start=false
```

### Health Checks

```properties
quarkus.smallrye-health.root-path=/q/health
quarkus.smallrye-health.liveness-path=/q/health/live
quarkus.smallrye-health.readiness-path=/q/health/ready
quarkus.smallrye-health.startup-path=/q/health/started
```

### OpenTelemetry

```properties
quarkus.otel.enabled=true
quarkus.otel.exporter.otlp.endpoint=http://localhost:4317
quarkus.otel.service.name=authorizer-simulator
quarkus.otel.traces.enabled=true
quarkus.otel.metrics.enabled=true
quarkus.otel.logs.enabled=true
```

### Logging

```properties
quarkus.log.level=INFO
quarkus.log.console.format=%d{HH:mm:ss} %-5p [%c{2.}] %m%n
quarkus.log.file.enable=true
quarkus.log.file.path=logs/authorizer-simulator.log
quarkus.log.file.format=%d{yyyy-MM-dd HH:mm:ss} %-5p [%c{2.}] %m%n
```

### Validation

```properties
quarkus.hibernate-validator.expression-language-feature-level=intermediate
```

## Profiles

### Dev Profile

```properties
# src/main/resources/application-dev.properties
quarkus.log.level=DEBUG
quarkus.datasource.devservices.enabled=true
quarkus.hibernate-orm.log.sql=true
quarkus.hibernate-orm.log.bind-parameters=true
simulator.socket.port=8583
```

### Test Profile

```properties
# src/main/resources/application-test.properties
quarkus.log.level=WARN
quarkus.datasource.devservices.enabled=false
quarkus.datasource.db-kind=h2
quarkus.datasource.jdbc.url=jdbc:h2:mem:test
quarkus.datasource.username=sa
quarkus.datasource.password=
quarkus.hibernate-orm.database.generation=drop-and-create
quarkus.flyway.migrate-at-start=true
simulator.socket.port=18583
simulator.socket.timeout=5
```

### Prod Profile

```properties
# src/main/resources/application.properties
quarkus.log.level=INFO
quarkus.log.json.enabled=true
quarkus.log.json.pretty-print=false
quarkus.datasource.jdbc.url=${DB_URL:jdbc:postgresql://postgresql:5432/simulator}
quarkus.datasource.username=${DB_USER:simulator}
quarkus.datasource.password=${DB_PASSWORD:simulator}
simulator.socket.port=${SOCKET_PORT:8583}
simulator.socket.timeout=${SOCKET_TIMEOUT:30}
```

## Extensões Quarkus Necessárias

Adicionadas ao `pom.xml`:

```xml
<!-- REST API -->
<dependency>
    <groupId>io.quarkus</groupId>
    <artifactId>quarkus-rest-jackson</artifactId>
</dependency>

<!-- Database -->
<dependency>
    <groupId>io.quarkus</groupId>
    <artifactId>quarkus-hibernate-orm-panache</artifactId>
</dependency>
<dependency>
    <groupId>io.quarkus</groupId>
    <artifactId>quarkus-jdbc-postgresql</artifactId>
</dependency>
<dependency>
    <groupId>io.quarkus</groupId>
    <artifactId>quarkus-flyway</artifactId>
</dependency>

<!-- Networking -->
<dependency>
    <groupId>io.quarkus</groupId>
    <artifactId>quarkus-vertx</artifactId>
</dependency>

<!-- Observability (OpenTelemetry) -->
<dependency>
    <groupId>io.quarkus</groupId>
    <artifactId>quarkus-opentelemetry</artifactId>
</dependency>
<dependency>
    <groupId>io.quarkus</groupId>
    <artifactId>quarkus-smallrye-health</artifactId>
</dependency>

<!-- Validation -->
<dependency>
    <groupId>io.quarkus</groupId>
    <artifactId>quarkus-hibernate-validator</artifactId>
</dependency>

<!-- Testing -->
<dependency>
    <groupId>io.quarkus</groupId>
    <artifactId>quarkus-junit5</artifactId>
    <scope>test</scope>
</dependency>
<dependency>
    <groupId>io.rest-assured</groupId>
    <artifactId>rest-assured</artifactId>
    <scope>test</scope>
</dependency>
<dependency>
    <groupId>org.testcontainers</groupId>
    <artifactId>testcontainers</artifactId>
    <scope>test</scope>
</dependency>
<dependency>
    <groupId>org.testcontainers</groupId>
    <artifactId>postgresql</artifactId>
    <scope>test</scope>
</dependency>
```

## Hot Reload Workflow

1. Inicie dev mode: `mvn quarkus:dev`
2. Modifique um arquivo Java (classe, recurso, etc.)
3. Salve o arquivo
4. Quarkus detecta a mudança e recompila automaticamente
5. Servidor reinicia com o novo código
6. Acesse `http://localhost:8080/api/v1/health` para verificar

## Debugging

No dev mode, pressione `d` para entrar em debug mode. O servidor aguardará conexão de um debugger.

Com IDE (IntelliJ, VS Code):

1. Configure "Debug" para localhost:5005 (debugger remoto)
2. Pressione `d` no console do Quarkus
3. Clique em "Debug" na IDE

## Variáveis de Ambiente

Configurações podem ser override com environment variables:

```bash
export DB_URL=jdbc:postgresql://my-postgres:5432/simulator
export DB_USER=admin
export DB_PASSWORD=secret
export SOCKET_PORT=9583
export SOCKET_TIMEOUT=60

mvn quarkus:dev
```

## Troubleshooting

### Porta já está em uso

```bash
# Mudar porta temporariamente
mvn quarkus:dev -Dquarkus.http.port=8081
```

### PostgreSQL não conecta

```bash
# Verificar se PostgreSQL está rodando
psql -h localhost -U simulator -d simulator

# Se não, iniciar com Docker
docker run --name postgres -e POSTGRES_PASSWORD=simulator -e POSTGRES_DB=simulator -p 5432:5432 postgres:16
```

### Flyway migration falha

```bash
# Limpar schema e recriar
mvn flyway:clean flyway:migrate

# (Apenas dev/test, nunca produção!)
```

### Hot reload não funciona

```bash
# Reiniciar dev mode
# Pressione Ctrl+C para parar
# mvn quarkus:dev novamente
```
