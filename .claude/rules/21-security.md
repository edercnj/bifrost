# Regra 21 — Segurança de Aplicação (Payment Systems)

## Princípios
- **Defense in Depth:** múltiplas camadas de proteção
- **Least Privilege:** mínimo acesso necessário
- **Fail Secure:** erros devem resultar em negação, não em aprovação
- **Zero Trust em Dados:** todo input é hostil até validado

## Dados Sensíveis — Classificação

| Dado | Classificação | Pode logar? | Pode persistir? | Pode retornar em API? |
|------|--------------|-------------|-----------------|----------------------|
| PAN (DE-2) | **RESTRITO** | Mascarado (6+4) | Mascarado (6+4) | Mascarado (6+4) |
| PIN Block (DE-52) | **PROIBIDO** | ❌ NUNCA | ❌ NUNCA | ❌ NUNCA |
| CVV/CVC | **PROIBIDO** | ❌ NUNCA | ❌ NUNCA | ❌ NUNCA |
| Track 1/2 (DE-35/36) | **PROIBIDO** | ❌ NUNCA | ❌ NUNCA | ❌ NUNCA |
| Card Expiry (DE-14) | **RESTRITO** | ❌ NUNCA | Permitido | ❌ NUNCA |
| STAN (DE-11) | Interno | ✅ Sim | ✅ Sim | ✅ Sim |
| Amount (DE-4) | Interno | ✅ Sim | ✅ Sim | ✅ Sim |
| MID (DE-42) | Interno | ✅ Sim | ✅ Sim | ✅ Sim |
| TID (DE-41) | Interno | ✅ Sim | ✅ Sim | ✅ Sim |

### Mascaramento de PAN
```java
// ✅ CORRETO — Máscara padrão: primeiros 6 + últimos 4
public static String maskPan(String pan) {
    if (pan == null || pan.length() < 13) return "****";
    return pan.substring(0, 6) + "****" + pan.substring(pan.length() - 4);
}
// "4111111111111111" → "411111****1111"

// ❌ ERRADO — PAN completo
LOG.info("Processing card {}", pan);
```

### Regra de Ouro
**Se tem dúvida se um dado é sensível, trate como PROIBIDO.**

## Input Validation

### Mensagens ISO 8583
Toda mensagem recebida via TCP DEVE ser validada ANTES do processamento:

| Validação | Onde | Ação se inválido |
|-----------|------|-----------------|
| Tamanho do frame (length header) | MessageFrameDecoder | Rejeitar, RC 96, manter conexão |
| MTI reconhecido | MessageRouter | Rejeitar, RC 12, manter conexão |
| Bitmap válido | Parser (b8583) | Rejeitar, RC 96, manter conexão |
| Campos obrigatórios presentes | Handler | Rejeitar, RC 30, manter conexão |
| Tipo/tamanho de cada campo | Parser (b8583) | Rejeitar, RC 96, manter conexão |
| Amount > 0 | Handler | Rejeitar, RC 13, manter conexão |

```java
// ✅ CORRETO — Validação antes de processar
public TransactionResult process(IsoMessage request) {
    validateRequiredFields(request);  // Lança exceção se inválido
    var amount = extractAndValidateAmount(request);
    // ...
}

// ❌ ERRADO — Processar sem validar
public TransactionResult process(IsoMessage request) {
    var amount = new BigDecimal(request.getField(4));  // E se field 4 for null? Ou não numérico?
}
```

### Limites de Tamanho
| Elemento | Limite | Configurável |
|----------|--------|-------------|
| ISO message body | 65535 bytes (2-byte header) | Via length header config |
| REST request body | 1 MB | `quarkus.http.limits.max-body-size` |
| PAN (DE-2) | 19 dígitos | Fixo (ISO spec) |
| STAN (DE-11) | 6 dígitos | Fixo (ISO spec) |
| MID (DE-42) | 15 caracteres | Fixo (ISO spec) |
| TID (DE-41) | 8 caracteres | Fixo (ISO spec) |

### REST API Validation
```java
// ✅ CORRETO — Bean Validation em Records
public record CreateMerchantRequest(
    @NotBlank @Size(max = 15) String mid,
    @NotBlank @Size(max = 100) String name,
    @NotBlank @Pattern(regexp = "\\d{11,14}") String document,
    @NotBlank @Size(min = 4, max = 4) @Pattern(regexp = "\\d{4}") String mcc
) {}
```

## Tratamento de Erros Seguro

### Respostas de Erro
```java
// ✅ CORRETO — Erro genérico para o cliente, detalhes no log
// Response ao cliente:
{ "type": "/errors/processing-error", "status": 500, "detail": "Internal processing error" }
// Log interno:
LOG.error("Transaction processing failed: mti={}, stan={}, error={}", mti, stan, e.getMessage());

// ❌ ERRADO — Stack trace exposta ao cliente
{ "error": "NullPointerException at TransactionHandler.java:42", "trace": "..." }
```

### Fail Secure
```java
// ✅ CORRETO — Na dúvida, negar
public String decide(BigDecimal amount) {
    try {
        return centsDecisionEngine.decide(amount);
    } catch (Exception e) {
        LOG.error("Decision engine failed, denying transaction", e);
        return RESPONSE_CODE_SYSTEM_ERROR;  // RC 96 — nega a transação
    }
}

// ❌ ERRADO — Erro resulta em aprovação
public String decide(BigDecimal amount) {
    try {
        return centsDecisionEngine.decide(amount);
    } catch (Exception e) {
        return RESPONSE_CODE_APPROVED;  // PERIGO: erro = aprovação
    }
}
```

## Conexões TCP — Segurança

| Controle | Configuração | Motivo |
|----------|-------------|--------|
| Max connections | `simulator.socket.max-connections=100` | Prevenir resource exhaustion |
| Idle timeout | `simulator.socket.idle-timeout=300` | Liberar conexões zumbis |
| Read timeout | `simulator.socket.read-timeout=30` | Prevenir slowloris |
| Max message size | Limitado pelo length header (2 bytes = 65535) | Prevenir buffer overflow |

## Credenciais e Secrets

### Onde armazenar
| Tipo | Local | Formato |
|------|-------|---------|
| DB password | Kubernetes Secret | `${DB_PASSWORD}` via env var |
| API keys | Kubernetes Secret | `${API_KEY}` via env var |
| TLS certificates | Kubernetes Secret (type: tls) | Montado como volume |

### Proibições
- ❌ Credenciais hardcoded em código Java
- ❌ Credenciais em `application.properties` (exceto defaults para dev local)
- ❌ Credenciais em ConfigMap (usar Secret)
- ❌ Credenciais em logs, traces, métricas
- ❌ Credenciais em Docker image layers

## Infraestrutura

### Container Security
- **Non-root:** `USER 1001` em todos os Dockerfiles
- **Read-only filesystem:** quando possível
- **No new privileges:** `securityContext.allowPrivilegeEscalation: false`
- **Minimal image:** `quarkus-micro-image` (native) ou `eclipse-temurin:21-jre-alpine` (JVM)

### Kubernetes Security
```yaml
securityContext:
  runAsNonRoot: true
  runAsUser: 1001
  readOnlyRootFilesystem: true
  allowPrivilegeEscalation: false
  capabilities:
    drop: ["ALL"]
```

## OpenTelemetry — Dados Sensíveis

Spans, métricas e logs NUNCA devem conter:
- PAN completo
- PIN Block
- CVV/CVC
- Track Data
- Card Expiry
- Credenciais

```java
// ✅ CORRETO — Span com dados seguros
span.setAttribute("iso.mti", "1200");
span.setAttribute("iso.stan", "123456");
span.setAttribute("merchant.id", "123456789012345");

// ❌ ERRADO — Span com dados sensíveis
span.setAttribute("card.pan", "4111111111111111");
span.setAttribute("card.pin_block", pinBlock);
```

## Anti-Padrões de Segurança (PROIBIDO)
- ❌ Logar PAN completo, mesmo em nível DEBUG/TRACE
- ❌ Persistir PIN Block ou CVV em qualquer forma
- ❌ Retornar stack traces em respostas REST de produção
- ❌ Aprovar transação em caso de erro no decision engine
- ❌ Aceitar mensagens ISO sem validar campos obrigatórios
- ❌ Hardcoded credentials em qualquer arquivo do repositório
- ❌ Container rodando como root
- ❌ Desabilitar validação de input "para simplificar"
