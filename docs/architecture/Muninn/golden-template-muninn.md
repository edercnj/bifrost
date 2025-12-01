# 🪶 Bifrost — Golden Template Muninn (v1.0)
**Tipo:** Client-SDK-Spec (Golden Template)  
**Domínio:** Edge Integration & Client-Side Load Balancing  
**Responsável:** Bifrost SDK Team  
**Status:** Draft

## 0. Propósito deste Golden Template
Define o padrão canônico do Muninn — SDK oficial que implementa roteamento, mTLS, CSLB, failover e segurança na borda.  
Serve como blueprint para evolução, integração e governança de dispositivos no ecossistema Bifrost.

## 1. Sumário Executivo
Muninn é o Mensageiro da plataforma.  
Executa:
- mTLS via Svalinn  
- Roteamento direto (Client-Side Load Balancing)  
- Failover inteligente  
- Transmissão segura do panToken  
- Boot resiliente via cache + Seed Nodes

## 2. Glossário Ubíquo
| Termo | Definição |
|-------|-----------|
| Muninn | SDK Cliente oficial |
| Heimdall | Provê mapa de topologia assinado |
| Svalinn | PKI e certificação de dispositivos |
| CSLB | Roteamento direto pelo cliente |
| Home Cell | UBC primária |
| Spare Cell | UBC alternativa |
| panToken | Blob criptográfico opaco |
| Panic Mode | Estado crítico sem rede |

## 3. Papel do Muninn
Responsável por transporte seguro, roteamento determinístico e resiliência em ambiente hostil (3G/4G).  
Interage com Heimdall, Svalinn, Yggdrasil e UBCs.

## 4. Drivers Arquiteturais
- Zero Trust  
- Determinismo via topologia assinada  
- Failover com jitter  
- Idempotência absoluta  
- Minimização de blast radius  
- SDK unificado multi‑plataforma  

## 5. Arquitetura Lógica
Componentes principais:
- muninn-core (C++17)  
- muninn-android / ios / pos-cpp  
- muninn-node / muninn-go  
- topology-cache  
- offline-queue  

## 6. Fluxos Essenciais
### 6.1 Onboarding
Geração de chave → CSR → Certificado via Svalinn (90 dias) → Armazenamento seguro.

### 6.2 Discovery e CSLB
Mapa assinado → validação ES256 → Home Cell → Spare Cells → Seed Nodes com jitter.

### 6.3 Transação
SDK envia apenas dados de jornada (amount, panToken, produto, IDs, idempotency-key).

### 6.4 Failover
Failover → header x-failover-origin → reconciliação via journal.

### 6.5 Auto-Rotation
Validade < 30 dias → nova chave → CSR → novo certificado.

## 7. Deployment e Distribuição
SemVer, suporte N-2, distribuição via Maven/SPM/npm/go modules.

## 8. Observabilidade
### Métricas
- sdk_initialization_time_ms  
- sdk_topology_fetch_success_rate  
- sdk_transaction_latency_ms  
- sdk_security_violation_count  

### Logs
Nunca logar PAN/CVV/EMV.

### SLOs
- Init P99 < 2s  
- Topology fetch > 99.5%  
- Error < 0.1%

## 9. Contratos
### API (exemplo Kotlin)
```kotlin
interface MuninnClient {
    suspend fun authorize(req: AuthorizeRequest): Result<AuthorizeResponse>
    suspend fun confirm(req: ConfirmRequest): Result<ConfirmResponse>
}
```

### panToken
Envelope criptográfico (KSN, algoritmo, Track2, EMV tags, PIN Block).  
Nunca aberto pelo SDK.

### Mapa de Topologia
Home + Spare Cells + assinatura ES256.

## 10. Dependências
| De | Para | Tipo |
|----|------|------|
| Muninn | Heimdall | Crítica |
| Muninn | Svalinn | Crítica |
| Muninn | Secure Enclave | Crítica |
| Muninn | UBC | Runtime |
| Muninn | Seed Nodes | Emergência |

## 11. ADRs
ADR-MUNINN-01 a 12  
(Smart SDK, Thin Client, CSLB, Assinatura obrigatória, Cache, Seed Nodes, Jitter, Idempotência, panToken opaco, mTLS, Offline First parcial, Auto-Rotation).

## 12. Uso
Referência oficial para evolução do SDK, testes, auditoria e integração entre Muninn ↔ Heimdall ↔ Svalinn ↔ Yggdrasil.
