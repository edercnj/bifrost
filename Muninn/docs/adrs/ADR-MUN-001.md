# ADR-MUN-001: Panic Mode — Recuperação Automática vs Reinstalação

**Status:** Accepted
**Data:** 2026-02-17
**Autor:** Eder

## Contexto

O Muninn SDK entra em **Panic Mode** quando a segurança é comprometida ou certificados expiram:

- Certificado X.509 expirou
- Assinatura de mapa inválida (tampering detectado)
- Device attestation falha (root/jailbreak detectado)
- CRL indica revogação do certificado

Atualmente, a documentação não especifica o **caminho de recuperação**: o SDK deve tentar recuperação automática (com retry/backoff) ou exigir reinstalação completa?

### Cenário Crítico

- **T=0:** Certificado expira (policy TTL expirado)
- **T=0+:** SDK entra em Panic Mode, bloqueia transações
- **Pergunta:** Quem reabilita o SDK? O comerciante précisa reinstalar?

Uma **reinstalação completa** exigindo novo onboarding é custosa (requer ativação via SMS/email), enquanto **retry cego** sem limite temporal é perigoso (pode mascarar problemas reais).

## Decisão

**Recuperação em Duas Fases com Escalação Temporal:**

### Fase 1: Recuperação Automática (0 a 72h)

O SDK tenta recuperação automaticamente por **até 72 horas**:

1. **Auto-Rotação de Certificado** (sem intervenção do usuário):
   - SDK valida se certificado está dentro de "renewal window" (< 30 dias para expirar)
   - Se sim, gera novo CSR e envia para Svalinn (usando cert antigo se ainda válido)
   - Nova tentativa a cada 6 horas durante 72h

2. **Download de CRL atualizado**:
   - Se CRL reporta revogação, SDK tenta atualizar CRL do Heimdall
   - Se versão mais recente é "válida" (não revogado), continua operando

3. **Backoff Exponencial**:
   - Retry #1: 1 hora
   - Retry #2: 4 horas
   - Retry #3: 12 horas
   - Retry #4: 24 horas
   - ... até 72h total

### Fase 2: Escalonamento (> 72h)

Após **72 horas contínuas em Panic Mode**, o SDK escalona:

1. **Push Notification ao Operador** (via app):
   - "Seu terminal está offline. Toque aqui para reativar"
   - Link direto para fluxo de re-onboarding (novo ActivationCode via SMS)

2. **Registro em Servidor**:
   - Métrica enviada: `muninn_panic_mode_duration_hours=72` + `device_id`
   - Svalinn/Huginn rastreiam devices em Panic prolongado

3. **Re-provisioning Necessário**:
   - Operador recebe novo ActivationCode por SMS/email
   - Digita código no app → novo onboarding (novo CSR, novo certificado)
   - Equivalente a "reset de fábrica" do ponto de vista criptográfico

## Implementação

### Máquina de Estados Expandida

```
Valid Cert
  ↓
[Check Expiry]
  ├─ < 30 dias → NearExpiry (auto-rotate)
  └─ >= 30 dias → Valid (continue)

NearExpiry
  ├─ [RotateIdentity OK] → Valid (new cert)
  ├─ [Network Error] → Retry (backoff)
  └─ [Rotation failed 4x/72h] → Panic Mode

PanicMode (< 72h)
  ├─ [Retry Auto-Rotate] → schedule next (backoff)
  └─ [72h elapsed] → NotifyOperator + BlockTransactions

Blocked (> 72h)
  ├─ [New ActivationCode entered] → Onboarding Flow
  └─ [No action] → stay Blocked
```

### Pseudocódigo SDK

```kotlin
// Panic Mode Handler
suspend fun handlePanicMode() {
    val startTime = panicModeStarted
    val elapsed = Clock.System.now() - startTime

    when {
        elapsed < 72.hours -> {
            logger.warn("Panic Mode: Attempting recovery (elapsed=$elapsed)")
            val nextRetry = calculateBackoff(attemptCount)
            scheduleRecoveryAttempt(nextRetry)

            // Continue attempting
            tryAutoRotation()
                .onSuccess { exitPanic() }
                .onFailure { /* retry later */ }
        }

        elapsed >= 72.hours && !notificationSent -> {
            logger.error("Panic Mode: 72h reached, escalating to operator")
            sendPushNotification(
                title = "Terminal offline",
                message = "Tap to reactivate",
                action = "REACTIVATE_DEVICE"
            )
            notificationSent = true

            // Block all transactions
            transactionHandler.block("panic_mode_72h_exceeded")
        }

        else -> {
            // Blocked state, await operator action
            logger.info("Panic Mode: Awaiting operator re-provisioning")
        }
    }
}
```

## Consequências

### Operacional

- **Comerciantes offline por < 72h:** Recuperação silenciosa (melhor UX)
- **Comerciantes offline > 72h:** Notificação + re-onboarding (envolvimento operacional)
- **Reduced MTTR:** 72h é agressivo (pode ser ajustado para 48h ou 30 dias conforme necessário)

### Métricas Obrigatórias

```
muninn_panic_mode_duration_seconds
  Labels: device_id, device_model, cert_issue_type (expired|revoked|tampered)

muninn_panic_mode_escalation_count
  = Número de devices que excederam 72h e exigem re-provisioning
```

### Impacto em Svalinn

Svalinn deve suportar **re-rotação com cert vencido**:
- Se cert ainda está em "grace period" (0-24h após expiração), aceitar CSR assinado com cert vencido
- Se cert está > 24h expirado, rejeitar e exigir novo fluxo de onboarding

## Alternativa Considerada

**Recuperação ilimitada (retry forever):** Rejeitado, pois:
- Pode mascarar compromissos de segurança duradouros
- Reduz accountability do operador
- Gera "zumbis" de dispositivos em estado indefinido

**Falha imediata (sem retry):** Rejeitado, pois:
- Pior UX (transação falha logo após expiração)
- Exige re-onboarding para qualquer glitch de rede

## Relacionado

- ADR-SDK-011: Panic Mode (definição conceitual)
- ADR-SDK-010: Auto-Enrollment (re-onboarding)
- Regra 04 (ISO 8583): Timeouts e thresholds
- Svalinn/docs/ADR-SAV-001: Certificate Lifecycle

## Referências

- Muninn/docs/ARCHITECTURE-OVERVIEW.md § 4.3 (Ciclo de Vida da Identidade)
- Muninn/docs/ARCHITECTURE-OVERVIEW.md § 5.3 (Timeouts e Thresholds)
