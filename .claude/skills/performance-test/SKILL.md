---
name: performance-test
description: "Skill for implementing and reviewing performance tests with Gatling for the authorizer-simulator. Use this when implementing performance test scenarios, load simulations, or analyzing performance metrics. Triggers include: 'performance test', 'load test', 'Gatling', 'SLA', 'latency', 'throughput', 'stress test', 'baseline test', or when performance requirements need validation."
allowed-tools: Read, Write, Edit, Bash, Grep, Glob
argument-hint: "[scenario-name: baseline|normal|peak|sustained]"
---

# Skill: Performance Testing com Gatling

## Quando Usar
Ao implementar ou revisar testes de performance para o authorizer-simulator.

## Stack
- **Gatling 3.x** — framework de teste de carga
- **Custom ISO 8583 Protocol** — extensão Gatling para TCP/ISO
- **Quarkus DevServices** — Testcontainers automático para PostgreSQL

## Arquitetura do Teste

### Custom Gatling Protocol para ISO 8583

O simulador usa TCP com framing (2-byte length prefix), não HTTP.
Gatling precisa de um protocol customizado:

```scala
// protocol/Iso8583Protocol.scala
class Iso8583Protocol(host: String, port: Int) {
  // Mantém pool de conexões TCP persistentes
  // Cada virtual user = 1 conexão persistente
  // Mensagens são enviadas sequencialmente por conexão
}

class Iso8583Action(
  message: Expression[IsoMessage],
  protocol: Iso8583Protocol
) extends Action {
  override def execute(session: Session): Unit = {
    // 1. Pegar conexão do pool (ou criar nova)
    // 2. Frame message: [2-byte length][ISO body]
    // 3. Enviar via TCP
    // 4. Ler resposta: [2-byte length][ISO body]
    // 5. Validar response code
    // 6. Registrar métricas (latência, status)
  }
}
```

### Feeders (Geração de Dados)

```scala
// feeders/TransactionFeeder.scala
val purchaseFeeder = Iterator.continually(Map(
  "pan" -> generatePAN(),
  "amount" -> generateAmount(),           // Centavos variados para mix de RC
  "stan" -> generateSTAN(),
  "terminalId" -> randomTerminal(),
  "merchantId" -> randomMerchant()
))

// Mix de transações realista:
// 70% Purchase (0200), 15% Auth (0100), 10% Reversal (0400), 5% Echo (0800)
val mixedFeeder = Iterator.continually {
  Random.nextInt(100) match {
    case n if n < 70 => purchaseTransaction()
    case n if n < 85 => authorizationTransaction()
    case n if n < 95 => reversalTransaction()
    case _           => echoTransaction()
  }
}
```

### Simulações

#### 1. Baseline (Warmup + Single User)
```scala
class BaselineSimulation extends Simulation {
  val protocol = Iso8583Protocol("localhost", 8583)

  val scn = scenario("Baseline")
    .feed(purchaseFeeder)
    .exec(iso8583("Purchase 0200")
      .send(buildPurchaseMsg("${pan}", "${amount}", "${stan}"))
      .check(responseCode.is("00")))
    .pause(100.milliseconds)
    .repeat(99)(exec(/* same */))

  setUp(scn.inject(atOnceUsers(1)))
    .protocols(protocol)
    .assertions(
      global.responseTime.percentile(99).lt(100),
      global.successfulRequests.percent.gte(99.9)
    )
}
```

#### 2. Normal Load
```scala
class NormalLoadSimulation extends Simulation {
  setUp(scn.inject(
    rampUsers(10).during(30.seconds),   // Ramp up
    constantUsersPerSec(10).during(2.minutes)  // Sustain
  )).assertions(
    global.responseTime.percentile(95).lt(150),
    global.requestsPerSec.gte(500)
  )
}
```

#### 3. Peak Load
```scala
class PeakLoadSimulation extends Simulation {
  setUp(scn.inject(
    rampUsers(50).during(10.seconds)
  )).assertions(
    global.responseTime.percentile(99).lt(500),
    global.failedRequests.percent.lte(0.1)
  )
}
```

#### 4. Sustained (Memory Leak Detection)
```scala
class SustainedLoadSimulation extends Simulation {
  setUp(scn.inject(
    constantUsersPerSec(10).during(30.minutes)
  )).assertions(
    global.responseTime.percentile(99).lt(200),
    global.failedRequests.percent.lte(0.1)
    // Memory é monitorada externamente via OpenTelemetry
  )
}
```

## Execução

```bash
# Compilar
mvn gatling:test -pl performance-tests

# Simulações individuais
mvn gatling:test -Dgatling.simulationClass=simulations.BaselineSimulation
mvn gatling:test -Dgatling.simulationClass=simulations.NormalLoadSimulation
mvn gatling:test -Dgatling.simulationClass=simulations.PeakLoadSimulation
mvn gatling:test -Dgatling.simulationClass=simulations.SustainedLoadSimulation

# Relatório
# Gerado automaticamente em target/gatling/results/
```

## SLAs (Service Level Agreements)

| Métrica | Baseline | Normal | Pico | Sustentado |
|---------|----------|--------|------|------------|
| p50 latência | < 10ms | < 20ms | < 50ms | < 25ms |
| p95 latência | < 50ms | < 150ms | < 300ms | < 150ms |
| p99 latência | < 100ms | < 300ms | < 500ms | < 200ms |
| TPS | N/A | > 500 | > 200 | > 500 |
| Error rate | 0% | < 0.1% | < 0.5% | < 0.1% |
| Memory growth | N/A | N/A | N/A | < 10% |

## Integração com CI/CD

```yaml
# Pipeline stage
performance-test:
  stage: test
  script:
    - mvn gatling:test -Dgatling.simulationClass=NormalLoadSimulation
  artifacts:
    paths:
      - target/gatling/results/
  only:
    - main
    - release/*
```

## Checklist de Review

- [ ] Custom protocol conecta via TCP (não HTTP)?
- [ ] Conexões são persistentes (reutilizadas entre mensagens)?
- [ ] Framing correto (2-byte length prefix)?
- [ ] Mix de transações realista (70/15/10/5)?
- [ ] Assertions de latência definidas por cenário?
- [ ] Cenário de timeout não afeta métricas gerais?
- [ ] Relatório Gatling gerado com sucesso?
- [ ] Nenhum erro de conexão no log?
