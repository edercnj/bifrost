# ADR-BIF-003: mTLS Universal via Svalinn como Única Identidade

**Status:** Accepted
**Data:** 2026-02-17
**Autor:** Eder
**Deciders:** Equipe de Arquitetura Bifrost

## Contexto

A plataforma Bifrost oferece suporte a 11 componentes distribuídos (Huginn, Yggdrasil, Muninn, Vanir, Heimdall, Sindri, Brokkr, Svalinn, Mimir, Forseti e Bifrost Control Plane), todos operando em um modelo de confiança Zero Trust. A comunicação inter-serviços ocorre em diferentes camadas:

1. **Camada de Dados Plane:** Transações financeiras entre Muninn SDK e Huginn (via Ingress)
2. **Camada de Controle:** Serviços internos (Svalinn, Vanir, Yggdrasil, Heimdall) coordenando metadata
3. **Camada de Validação:** Sidecars, Validators e orquestração Kubernetes

**Problema:** Cada um destes componentes e workloads necessita se autenticar uns com os outros. Anteriormente, a autenticação era baseada em:
- **Tokens JWT** (efêmeros, propensos a expiração e revogação complexa)
- **API Keys** (estáticos, difíceis de rotacionar em escala)
- **TLS com Service Mesh** (acoplamento a Istio/Linkerd, overhead de operação)

Estes mecanismos apresentam limitações críticas:
- **Tokens JWT:** Requerem banco de dados central para validação em tempo real, criando SPOF
- **API Keys:** Sem rotação automática, aumentam superfície de ataque
- **Service Mesh TLS:** Tightens coupling a componentes proprietários, dificulta migration

**Solução Requerida:** Um sistema de identidade **criptograficamente forte, descentralizado, auto-renovável** que:
- Elimine a necessidade de login/tokens no caminho crítico de transações
- Permita que cada workload (Pod, SDK, dispositivo) possua uma identidade irrefutável
- Oferba revogação rápida sem depender de checagem online
- Funcione offline (Sidecars validam CRL localmente)

## Decisão

**Svalinn torna-se a única Autoridade Certificadora (PKI) global para identidade Zero Trust em Bifrost.** Todos os 11 componentes e workloads utilizam **mTLS baseado em certificados X.509 emitidos pelo Svalinn** como mecanismo ÚNICO de autenticação inter-serviços.

### Componentes de Svalinn e Papéis

#### 1. **Svalinn Core (Trust Broker)**
- **Papel:** Autoridade de Certificação Intermediária e Motor de Políticas
- **Responsabilidades:**
  - Emissão de certificados X.509 para todos os workloads (Huginn, Sidecars, Collectors, etc.)
  - Emissão de certificados Device para Muninn SDK (computadores de mão, PoA)
  - Emissão de Validator IDs para Stamps autorizados a assinar blocos (Proof-of-Authority)
  - Validação de políticas (OPA/Rego) antes de assinar (ex: merchant status, namespace permitido)
  - Assinatura de Regras de Negócio (JSON) via Release Keys

- **Infraestrutura:** HashiCorp Vault como PKI Engine
  - Vault armazena chaves privadas intermediárias com Encryption Barrier (AES-256-GCM)
  - Unseal via Shamir's Secret Sharing (3 de 5 operadores)
  - Root CA permanece offline em cofre ar-gapped

#### 2. **Svalinn Issuer (Workload Identity Service)**
- **Papel:** Agente local em cada Stamp que traduz identidades Kubernetes em certificados mTLS
- **Responsabilidades:**
  - Integração com cert-manager para automação de ciclo de vida
  - Validação de Service Account Tokens do Kubernetes
  - Geração de SPIFFE IDs padronizados (ex: `spiffe://bifrost.io/ns/payments/sa/checkout-api`)
  - Injeção de certificados em Pods via Secret/ConfigMap montado
  - Rotação automática 33% antes de expiração (sem downtime)

- **Infraestrutura:** K8s-native com cert-manager
  - Suporta múltiplos Stamps regionais (issuer por região)
  - Sem dependência de HSM (usa Vault Transit via gRPC)

#### 3. **Svalinn CRL Distributor (The Town Crier)**
- **Papel:** Worker que distribui revogações para a borda
- **Responsabilidades:**
  - Gera periodicamente lista de revogação (CRL) assinada
  - Publica CRL em MinIO Global (cache com TTL = 15 minutos)
  - Aciona invalidação de CDN quando há revogação crítica
  - Permite validação offline (Sidecars fazem download de CRL e valem localmente)

- **Infraestrutura:** Cron job + MinIO S3-compatible
  - Executa a cada 15 minutos (configurável)
  - Suporta multi-regional CRL (`crl/{region}/crl.pem`)

#### 4. **OPA (Open Policy Agent)**
- **Papel:** Motor de política descentralizado
- **Responsabilidades:**
  - Validar requisições de certificado baseado em contexto (merchant status, namespace, role)
  - Aplicar políticas de revogação em massa (bulk suspend)
  - Auditoria de decisões de emissão

### Modelo de Emissão

```
Workload (Pod/SDK/Device)
  → Gera chave privada (ECDSA P-256 para dispositivos, P-384 para CAs)
  → Cria CSR (Certificate Signing Request)
  → Envia CSR + credencial de prova (ServiceAccount Token ou Activation Code)
    ↓
Svalinn Core (Trust Broker)
  → Valida CSR (sintaxe, Prova de Posse da chave)
  → Checa política OPA (status do merchant, limite de dispositivos, etc.)
  → Valida credencial (Keycloak para ActivationCode, Kubernetes API para Token)
  ↓
HashiCorp Vault (PKI Engine)
  → Assina CSR com chave intermediária
  → Retorna certificado X.509 + chain completo
  ↓
Svalinn Core → Workload
  → Retorna certificado + CA chain
  → Loga auditoria em YugabyteDB (Sidecar)
```

### Fluxos de Autenticação Mútua (mTLS)

#### **Fluxo 1: Muninn SDK → Huginn (Transação Financeira)**

```
1. SDK possui certificado X.509 (emitido durante onboarding)
2. SDK-inicia TLS Handshake com Ingress Controller (mTLS term)
3. Ingress valida certificado:
   - Checa assinatura contra Root CA (embarcada no binário do SDK)
   - Valida contra CRL cacheada (fetch via Heimdall se necessário)
   - Extrai identidade (merchant_id, device_id) do Subject Alternative Name
4. Ingress desableia TLS, injeta headers (X-Merchant-ID, X-Client-Cert-SPIFFE)
5. Huginn lê headers, autoriza requisição baseado em identidade
   → Sem chamada ao Svalinn em tempo de request (validação na borda)
```

#### **Fluxo 2: Huginn → Sidecar (I/O de Dados)**
```
1. Huginn e Sidecar ambos possuem certificados emitidos pelo Svalinn
2. mTLS: Ambos apresentam certificados durante handshake
3. Validação mútua:
   - Huginn verifica que Sidecar é SPIFFE/bifrost.io/ns/payments/sa/yggdrasil
   - Sidecar verifica que Huginn é SPIFFE/bifrost.io/ns/payments/sa/huginn-core
4. Sem troca de credenciais efêmeras (tokens, API keys)
```

#### **Fluxo 3: Yggdrasil Sidecar → Validação de Bloco**
```
1. Sidecar propõe novo bloco (micro-batch de transações)
2. Assina BlockHeader com chave privada (Validator ID)
3. Timestamp + signature publicados ao ledger
4. Global Ledger (immuDB) valida:
   - Checa assinatura contra certificado Validator ID
   - Consulta Svalinn/CRL para garantir que Validator ainda é válido
   → Se revogado = bloco rejeitado, consensus falha para aquele Stamp
```

### Ciclo de Vida do Certificado

| Fase | Duração | Ação |
|------|---------|------|
| **Emissão** | T=0 | CSR → Svalinn → Vault → Cert devolvido |
| **Uso** | T=0 até T=TTL-33% | Certificado válido, mTLS estabelecido |
| **Renovação** | T=TTL-33% | Svalinn/Issuer auto-renova antes de expiração |
| **Revogação** | Anytime | CRL atualizada a cada 15min, Sidecars buscam periodicamente |
| **Expiração** | T=TTL | Certificado sem validez, mTLS fail |

**TTLs Padrão:**
- **Device Cert (Muninn):** 90 dias (configurável)
- **Workload Cert (K8s Pods):** 24 horas
- **CA Intermediária:** 5 anos
- **Root CA:** 20 anos (offline, nunca renova)

### Revogação e Distribuição de Confiança

**Revogação em Cascata:**
1. Merchant suspenso em Vanir → evento publicado em RabbitMQ
2. Svalinn consome evento → marca todos os certs do merchant como REVOKED em DB
3. CRL Distributor (cron 15min) regenera CRL assinada
4. Publica `crl.pem` em MinIO Global com Cache-Control: max-age=900
5. Heimdall CDN distribui CRL globalmente
6. Sidecars fazem download periódico (cache local) e validam contra CRL

**Distribuição de Root CA:**
- **Mobile App:** Embarcada no binário (Certificate Pinning contra hash SHA-256)
- **Serviços K8s:** Injetada via ConfigMap/Secret durante deploy
- **Rotação de Root:** Break-glass procedure (requer quórum de operadores)

### Impacto na Arquitetura

#### **Eliminação de Mecanismos Legados**

| Mecanismo | Status | Razão |
|-----------|--------|-------|
| JWT Tokens | ❌ Removido | mTLS no TLS layer é mais seguro, não requer validação online |
| API Keys | ❌ Removido | Certificados auto-rotativos dispensam key management manual |
| Basic Auth | ❌ Removido | Credenciais estáticas incompatíveis com Zero Trust |
| OAuth2 (inter-serviço) | ❌ Removido | mTLS + SPIFFE substitui token-based auth |
| Keycloak (humanos) | ✅ Mantido | Apenas para ativação de Merchant/SDKs (bootstrap) |

#### **Novos Fluxos de Autorização**

```
                   ┌─────────────────────────────────────┐
                   │   PRÉ-AUTENTICAÇÃO (mTLS no Ingress) │
                   │  ✓ Certificado válido?              │
                   │  ✓ Não revogado?                    │
                   │  ✓ Extrair identidade               │
                   └────────────┬────────────────────────┘
                                │
                   ┌────────────▼──────────────┐
                   │  AUTORIZAÇÃO (OPA Policy)  │
                   │  ✓ Merchant=ACTIVE?       │
                   │  ✓ Rate limit OK?         │
                   │  ✓ Rota permitida?        │
                   └────────────┬──────────────┘
                                │
                   ┌────────────▼──────────────┐
                   │  NEGÓCIO (Huginn)         │
                   │  ✓ Processar request      │
                   └───────────────────────────┘
```

### Benefícios de Svalinn como Única Identidade

1. **Zero Tokens:** Sem TTL de expiração, sem revogação assíncrona de token
2. **Validação Descentralizada:** Cada Sidecar valida localmente contra CRL cacheada
3. **Escalabilidade Horizontal:** Novos Stamps adicionam Issuer localmente, sem mudança central
4. **Resiliência:** Se Svalinn Core cai, certificados existentes continuam válidos (CRL em cache)
5. **Auditoria Criptográfica:** Cada transação carrega identidade assinada digitalmente
6. **Conformidade:** PCI-DSS exige autenticação forte — mTLS com X.509 satisfaz
7. **Compatibilidade PoA:** Validator IDs emitidos por Svalinn habilitam Consenso descentralizado

## Consequências

### Positivas

1. **Simplicidade Operacional:** Um único mecanismo (mTLS) substitui JWT, API Keys, OAuth2
   - Menos código de validação
   - Menos superfícies de ataque (autenticação na camada TLS, não aplicação)
   - Operadores precisam gerenciar apenas Svalinn (PKI), não múltiplos provedores

2. **Segurança por Design:** Certificados X.509 são padrão de indústria
   - Impossível forjar identidade sem acesso ao HSM/Vault
   - Revogação rápida via CRL (15 minutos)
   - Suporte a constraints de extensão (ex: Validator=true para blocksealers)

3. **Performance Extrema:** Sem chamadas síncronas para validação de token
   - Ingress valida certificado offline (CRL em cache)
   - Nenhuma latência adicional por autenticação
   - Reduz SPOF Svalinn (só necessário para emissão/renovação, não para validação)

4. **Integração Kubernetes-Native:** cert-manager + SPIFFE/SPIRE padrão da indústria
   - Werkt com qualquer cloud provider (EKS, GKE, AKS)
   - Tooling maduro (cert-manager community, 10+ anos desenvolvimento)
   - Fácil migração para serviços gerenciados se necessário (AWS ACM, etc.)

5. **Suporte Offline:** Dispositivos (Muninn SDK) funcionam sem conexão
   - SDK armazena certificado localmente (Keychain/Secure Enclave)
   - CRL cached permite validação offline por até 15 minutos
   - SiP (Stand-in Processing) suporta revogação eventual

6. **Blockchain-Ready:** Validator IDs habilitam assinatura de blocos
   - Cada Sidecar pode proposer bloco (PoA descentralizado)
   - Assinatura digital + X.509 substitui consensus eletrônico

### Negativas

1. **Operação Crítica do Svalinn Core:** Vault é SPOF para emissão de novos certificados
   - Se Svalinn + Vault offline, nenhum novo certificado pode ser emitido
   - Novos Pods não conseguem iniciar (cert-manager espera certificado)
   - **Mitigação:** Shamir's Secret Sharing (3 de 5) para Unseal, Vault HA com Raft quorum
   - **Procedimento:** Unseal Ceremony executável em < 15 minutos com 3 operadores

2. **Complexidade de Implementação Inicial:** Integração Vault + cert-manager + OPA
   - Requer conhecimento de PKI, Kubernetes, cryptografia
   - Configuração de CRL distribution chain (MinIO + Heimdall)
   - **Mitigação:** Documentação detalhada, playbooks de operação, testes smoke validando pipeline

3. **Armazenamento de Root CA:** Proteção física/lógica do cofre Air-gapped
   - Acesso restritos a 3-5 operadores de segurança
   - Procedimento de rotação de raiz é disruptivo (exige cooperação humana)
   - **Mitigação:** Auditorias regulares, plano DR documentado, simulação anual

4. **Overhead de Certificado:** Cada Pod/workload consome storage para cert + privkey
   - Pequeno (< 5KB por workload)
   - Multiplied por 10k+ Pods em cluster grande
   - **Mitigação:** Armazenamento em Secrets K8s (managed service), não disco local

### Riscos Residuais

1. **Svalinn Core é SPOF para Emissão (não para Validação)**
   - Risco: Se Vault selado por > 15 min, novos Pods não conseguem certificado
   - Probabilidade: Baixa (HSM dedidado, Raft quorum = tolerância a falhas)
   - Impacto: Alto (bloqueia scaling de aplicação)
   - Mitigação: Unseal automático via split secrets, runbook de emergência, teste periódico

2. **Revogação Eventual (não Imediata)**
   - Risco: Certificado revogado pode ser aceito por até 15 minutos (CRL TTL)
   - Probabilidade: Média (revogação por roubo de chave é rara)
   - Impacto: Médio (janela de exposição, não compromete todos os dados)
   - Mitigação: CRL geração can be accelerated (trigger imediato em caso de breach), alert + pushforward

3. **Distribuição de CRL Depende de Heimdall + MinIO**
   - Risco: Se ambos offline, Sidecars usam CRL em cache (eventual stale)
   - Probabilidade: Baixa (ambos stateless, fácil replicar)
   - Impacto: Médio (aceita certificados revogados até expiração)
   - Mitigação: CRL em cache por 24 horas mínimo, geo-redundância MinIO

## Alternativas Consideradas

### Alternativa 1: Service Mesh TLS (Istio/Linkerd)
- **Descrição:** Proxy sidecar (Envoy) termina TLS automaticamente, gera certificados via cert-manager
- **Vantagens:**
  - Transparente para aplicação (sem código mTLS)
  - Integração com Prometheus, observabilidade rica
- **Desvantagens:**
  - Overhead de CPU/memória (2-3x por workload)
  - Acoplamento a Istio (vendor lock-in)
  - Difícil debugar (proxy intercepta tudo)
  - Não suporta validação offline (Sidecar precisa acessar Svalinn em tempo real)
- **Decisão:** Rejeitado em favor de Svalinn (menos overhead, vendor-agnostic)

### Alternativa 2: cert-manager + Let's Encrypt (Interno)
- **Descrição:** cert-manager solicita certificados de CA interna via ACME
- **Vantagens:**
  - Tooling familiar (cert-manager padrão)
  - Suporta automação de renovação
- **Desvantagens:**
  - ACME adiciona latência (extra roundtrip vs gRPC)
  - Let's Encrypt externo (requer internet, não offline-ready)
  - Sem suporte a extensões customizadas (ex: Validator flag, OPA policies)
  - CA interna exige Vault de qualquer forma (move complexidade, não remove)
- **Decisão:** Rejeitado em favor de Svalinn (OPA policies, offline support, gRPC performance)

### Alternativa 3: API Keys / JWT entre Serviços
- **Descrição:** Continuar com tokens JWT efêmeros + token store central
- **Vantagens:**
  - Simples de implementar (JWT libraries ubíquas)
  - Familiar para times
- **Desvantagens:**
  - Token validation requer chamada síncrona para Svalinn (SPOF)
  - Revogação assíncrona (TTL = risco de segurança)
  - Escalabilidade limitada (token validation é gargalo)
  - Não suporta validação offline
  - Incompatível com Consenso PoA (assinatura de bloco)
- **Decisão:** Rejeitado (não atende requisito Zero Trust, cria SPOF)

## Referências

- **ADR-SEC-001:** Svalinn como PKI Global
- **ADR-SEC-002:** Vault + Shamir's Secret Sharing
- **ADR-SEC-003:** Offline Root CA
- **ADR-SEC-004:** Validação Descentralizada (CRL cache)
- **ADR-SEC-005:** Onboarding via CSR (no token bootstrap)
- **ADR-SEC-006:** Renovação Automática (33% TTL)
- **ADR-SEC-007:** Fluxo Zero Trust (mTLS + assinatura de payload)
- **ADR-SEC-008:** Governança de Revogação (bulk suspend)
- **ADR-SEC-009:** API gRPC para Svalinn

**Documentação Detalhada:**
- `Svalinn/docs/ARCHITECTURE-OVERVIEW.md` — Visão geral, componentes, glossário
- `Svalinn/docs/components/svalinn-core.md` — Motor de políticas, assinatura
- `Svalinn/docs/components/svalinn-issuer.md` — Integração K8s/SPIFFE
- `Svalinn/docs/components/svalinn-crl-distributor.md` — Distribuição de revogação
- `Bifrost/docs/ARCHITECTURE-OVERVIEW.md` — Matriz de Autenticação Zero Trust
