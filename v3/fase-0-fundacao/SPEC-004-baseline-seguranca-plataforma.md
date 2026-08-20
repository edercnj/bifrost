---
id: SPEC-004
title: Baseline de Segurança da Plataforma (Threat Model Consolidado)
phase: 0
services: [transversal]
depends_on: []
status: ready
sources:
  - v1/Bifrost/docs/security/Bifrost_Threat_Model.md
  - v1/Bifrost/docs/security/Bifrost_MITRE_Matrix.md
  - v1/Bifrost/docs/security/Bifrost_Risk_Register.md
  - v1/Bifrost/docs/security/Bifrost_Threat_Matrix.md
  - v1/Bifrost/docs/security/Bifrost_Security_Checklist.md
v2_refs:
  - v2/svalinn-gap-analysis.md
  - v2/02-padroes-globais.md
  - v2/services/svalinn.md
---

# SPEC-004 — Baseline de Segurança da Plataforma (Threat Model Consolidado)

## 1. Objetivo

Re-baselinear o threat model legado do Bifrost (STRIDE + MITRE ATT&CK + risk register + checklist de hardening) para a topologia v2: **remover** as superfícies de ataque de componentes extintos (Yggdrasil Sidecar, Mimir, Forseti, RabbitMQ, YugabyteDB, MinIO), **adicionar** as novas superfícies (Kafka Global, Dragonfly L2 compartilhado por Stamp, buffer SiP/`kafka_fallback` em PostgreSQL) e transformar o security checklist em **gate de CI/PR**. Os GAPs do `svalinn-gap-analysis` entram no risk register consolidado com dono e spec associada.

## 2. Valor de Negócio

- **Problema:** o threat model legado (2025-11-25) descreve um sistema que não existe mais — metade das mitigações protege componentes removidos, enquanto as superfícies novas (Kafka Global como via única de centralização de dados, cache L2 compartilhado entre Cells) não têm análise formal. Sem baseline, cada spec das Fases 1–4 decide segurança ad-hoc.
- **Beneficiários:** segurança/compliance (PCI-DSS, LGPD, ISO 27001), SRE, desenvolvedores (gate objetivo em PR), adquirentes e merchants (redução de risco de fraude).
- **Métrica de sucesso:** 100% dos riscos P0/P1 do registro consolidado com dono nomeado e spec associada; gate de segurança ativo em todos os pipelines de CI.

## 3. Escopo

1. **Threat model v2 (STRIDE)** re-baselineado por serviço da topologia v2 (Muninn, Heimdall, Svalinn, Vanir, Sindri, Brokkr, Huginn) + infraestrutura (K8s, PostgreSQL/CloudNativePG, Kafka, Dragonfly).
2. **Matriz MITRE ATT&CK consolidada** por serviço v2 (re-mapeamento da matriz legada — ver §6).
3. **Risk register consolidado** com riscos R-xx legados re-mapeados e novos riscos da topologia v2 (ver §6).
4. **Security checklist como gate de CI/PR** (ver §6.4).
5. **GAPs do `svalinn-gap-analysis`** rastreados como riscos no registro (GAP-01…GAP-15).
6. **Attack trees** atualizadas: "Fraudulent Payment Authorization" (sem ramo do Sidecar; novo ramo via cache L2/Kafka) e "Break PKI Chain" (mantida).

## 4. Fora de Escopo

- Implementação das mitigações de cada serviço — cada spec das Fases 1–4 referencia esta baseline na sua seção 10 e implementa os controles do seu escopo.
- Execução dos GAPs P0/P1 do Svalinn (OCSP/CRL Push, Multi-Key Trust Store, TLS com adquirentes) → specs da Fase 3 (Control Plane) e Fase 4 (Gateway); aqui apenas o rastreamento como risco.
- Pentest e certificação PCI-DSS formal (pós-Fase 4).
- Segurança do ambiente local (tratada na SPEC-001 §10).

## 5. Dependências

| Tipo | Dependência | Motivo |
| :-- | :-- | :-- |
| Serviço/Infra v2 | Topologia SAD v6.0.0 congelada | Superfícies de ataque estáveis para o baseline |
| Spec | SPEC-002 (não bloqueante) | O gate de CI acopla no pipeline de referência dos templates |
| Spec | SPEC-003 (não bloqueante) | Controles de IaC (OPA, RBAC, state) aplicados pela fundação |

## 6. Arquitetura e Design

### 6.1 Delta de superfícies de ataque (legado → v2)

| Superfície legada | Situação v2 | Destino das ameaças |
| :-- | :-- | :-- |
| Yggdrasil Sidecar (RCE, manipulação de SiP, escape de pod) | Removido | SiP re-mapeado para buffer `kafka_fallback` no PG Cell (R-10); acesso a dados agora é direto Huginn → PG com RBAC append-only |
| Mimir (protocolos) | Absorvido pelo Huginn | Ameaças ISO 8583 (injeção de payload) permanecem no Huginn |
| Forseti (settlement) | Removido | N/A — sem settlement na plataforma |
| RabbitMQ | Substituído por Kafka | Ameaças de mensageria re-mapeadas para Kafka Global (R-08) |
| YugabyteDB | Substituído por PostgreSQL 16/CNPG | R-05 re-mapeado (corrupção/ransomware em PG por Cell + Reporting) |
| MinIO / CDN de mapas | Removido | Mapas de topologia servidos pela API assinada do Heimdall; poisoning de CDN vira poisoning de resposta/discovery (R-03 mantido) |
| — (novo) | Kafka Global | Via única de centralização de dados: poisoning, consumer-lag DoS, ACLs |
| — (novo) | Dragonfly L2 por Stamp | Cache compartilhado entre Cells: poisoning e vazamento cross-cell (GAP-09) |
| — (novo) | Buffer SiP (`kafka_fallback`) | Janela de indisponibilidade do Kafka: tampering/perda (GAP-04) |

### 6.2 Risk register consolidado (v2)

Riscos legados R-01…R-07 re-avaliados + novos R-08…R-11; GAPs P0/P1 do Svalinn incorporados:

| ID | Risco | Serviço v2 | Prob. | Impacto | Prioridade | Controles existentes | Mitigações requeridas | Dono | Spec associada |
| :-- | :-- | :-- | :-- | :-- | :-- | :-- | :-- | :-- | :-- |
| R-01 | Comprometimento da CA intermediária (PKI) | Svalinn | Baixa | Crítico | **P0** | Root offline, Vault | Cloud KMS auto-unseal (GAP-07), rotação de intermediates, DR do Vault (GAP-12) | Security Eng. | Fase 3 (Svalinn) |
| R-02 | Tampering/clonagem do SDK | Muninn | Média | Alto | **P1** | Secure Enclave, mTLS | Pinning + Multi-Key Trust Store (GAP-01), anti-debug, cert TTL < 48h | Mobile/SDK | Fase 4 (Muninn) |
| R-03 | Envenenamento de topologia / MITM no discovery | Heimdall | Média | Alto | **P0** | Assinatura ECDSA dos mapas | Validação dupla (kid + hash + assinatura) no SDK, rotação mensal da signing key, revogação emergencial via Kafka (GAP-02, GAP-10) | Platform | Fase 3 (Heimdall) |
| R-04 | ~~RCE no Yggdrasil Sidecar~~ → comprometimento de pod transacional (Huginn) | Huginn | Baixa | Crítico | **P1** | Non-root, RBAC, PSS restricted | Seccomp/AppArmor, NetworkPolicy default-deny, RBAC append-only no PG | App Sec | Fase 1 (Huginn core) |
| R-05 | Corrupção/ransomware no banco (era YugabyteDB) | PostgreSQL/CNPG | Baixa | Alto | **P1** | Réplicas síncronas, backup contínuo CNPG | Imutabilidade via RBAC (sem UPDATE/DELETE), restore drill periódico, criptografia de PV | SRE | SPEC-003 |
| R-06 | CRD Injection nos Operators | Sindri, Brokkr | Média | Alto | **P1** | GitOps, RBAC | OPA/Gatekeeper com validação de CRDs, restrição por tenant, multi-party approval para Stamps | Platform | SPEC-003 / Fase 3 |
| R-07 | DDoS no gateway de pagamentos | Huginn | Alta | Alto | **P0** | CSLB no Muninn | WAF/Shield, rate limit por `merchant_id`, circuit breaker no SDK | SRE | Fase 4 (Huginn) |
| R-08 | Poisoning/abuso do Kafka Global (mensagens forjadas no Reporting, DoS por lag) | Kafka Global | Média | Alto | **P0** | mTLS interno | ACLs por serviço/tópico, autenticação mTLS de brokers e clients, alerta de lag > 5s, validação de assinatura de envelope | Platform | SPEC-003 / Fase 1 |
| R-09 | Poisoning/vazamento cross-cell no cache L2 (GAP-09) | Dragonfly | Média | Médio | **P1** | Rede interna do Stamp | AUTH + TLS no Dragonfly, namespacing de chaves por Cell, invalidação por eventos Kafka, sem dados PCI no cache | App Sec | Fase 1 |
| R-10 | Tampering/perda no buffer SiP `kafka_fallback` (GAP-04) | Huginn / PG Cell | Baixa | Alto | **P1** | PVC do PG, RBAC | Criptografia AES-256-GCM via Vault Transit, monitoração de drenagem, alerta `sip_data_loss = 0` | App Sec | Fase 1 |
| R-11 | Comunicação Huginn → adquirente sem TLS (GAP-03) | Huginn / conectores | Média | Crítico | **P0** | — (a auditar) | TLS/mTLS nos conectores ISO 8583, ADR de migração, IDS de tráfego ISO | App Sec | Fase 1 / Fase 4 |
| R-12 | Routing rule maliciosa assinada sem approval — falta separation of duties (GAP-05) | Svalinn / Huginn | Média | Alto | **P1** | GitOps, branch protection | Approval 2-of-N no pipeline de rules, policy engine (OPA/Rego) pré-assinatura, audit trail com `author_id`/`approvers` | Security Eng. | Fase 3 (Svalinn) |
| R-13 | Injeção do header `X-Merchant-ID` — cert binding só na camada de aplicação (GAP-06) | Ingress / Huginn | Média | Alto | **P1** | Validação cert × payload no Huginn | Strip de headers internos no Ingress, assinatura HMAC do header, pentest específico de bypass | App Sec | Fase 4 (Huginn) |
| R-14 | Keycloak como SPOF/complexidade no onboarding de devices (GAP-14) | Svalinn / Vanir | Média | Alto | **P1** | HA do Keycloak | ActivationCode assinado Ed25519 pelo Vanir, validação local no Svalinn, Keycloak restrito a humanos/admin | Platform | Fase 3 (Svalinn/Vanir) |
| R-15 | Defasagem criptográfica pós-quântica — "harvest now, decrypt later" (GAP-08) | Svalinn | Baixa | Médio | **P2** | `alg`/`kid` versionados nos artefatos | Crypto agility framework, assinaturas híbridas (ES256 + ML-DSA-65), roadmap 2026–2030 em ADR | Security Eng. | Fase 3 (Svalinn, roadmap) |
| R-16 | Abuso/exaustão da API do Svalinn sem rate limiting (GAP-11) | Svalinn | Média | Médio | **P2** | mTLS interno | Rate limit por SPIFFE ID (onboarding 100 req/s, signing 10 req/s por caller), circuit breaker no Vault, métrica de rejeições | App Sec | Fase 3 (Svalinn) |
| R-17 | Falta de observabilidade do fluxo de confiança end-to-end — MTTR alto em incidentes de PKI (GAP-13) | Transversal | Média | Médio | **P2** | Métricas por serviço isoladas | Trust Chain Dashboard, trace W3C do onboarding à 1ª transação, probe sintético a cada 5 min em staging | SRE | Fase 3 + §11 desta spec |
| R-18 | Payload signing sem formato canônico — replay/adulteração de campos (GAP-15) | Huginn / Muninn | Média | Médio | **P2** | Assinatura SHA-256 pelo SDK | Canonicalização RFC 8785, `nonce` + `timestamp` (janela 60 s, dedup no Dragonfly TTL 120 s), erro `403 PAYLOAD_SIGNATURE_INVALID` | App Sec | Fase 1 / Fase 4 |

Cobertura dos 15 GAPs: GAP-01→R-02, GAP-02/10→R-03, GAP-03→R-11, GAP-04→R-10, GAP-05→R-12, GAP-06→R-13, GAP-07/12→R-01, GAP-08→R-15, GAP-09→R-09, GAP-11→R-16, GAP-13→R-17, GAP-14→R-14, GAP-15→R-18 — nenhum GAP fica fora do registro.

### 6.3 Matriz MITRE ATT&CK consolidada (por serviço v2)

Re-mapeamento da matriz legada; linhas de Yggdrasil/YugabyteDB redistribuídas:

| Serviço v2 | Técnicas MITRE relevantes (legado re-mapeado) | Novos vetores v2 |
| :-- | :-- | :-- |
| Muninn | T1204 (app modificado), T1601, T1003 (roubo de leaf cert), T1548 (root/jailbreak), T1056, T1573 | — |
| Huginn | T1078, T1059 (injeção ISO 8583), T1505.003, T1548, T1070, T1213, T1489 (overload) | T1565 (manipulação de `payment_events`/`kafka_fallback` — ex-Sidecar) |
| Heimdall | T1218 (manifesto assinado falso), T1552 (vazamento de signing key), T1565.002 (MITM topologia) | T1190 (API de discovery exposta — sem CDN) |
| Svalinn | T1552.004 (CA), T1556 (certificados falsos), T1565, T1041 (exfiltração de shares) | T1078.004 (abuso de Cloud KMS seal) |
| Vanir | T1213 (master data), T1078 | T1565.001 (adulteração de placement/topologia) |
| Sindri | T1528 (credenciais cloud), T1609, T1098 (escalada IAM), T1578 | — |
| Brokkr | T1068, T1525/T1036 (CRDs maliciosos), T1496 (Cells para mineração) | — |
| PostgreSQL/CNPG | T1505.001, T1078, T1485, T1486 (ex-YugabyteDB) | T1490 (corromper backup contínuo) |
| Kafka Global | — (novo) | T1565 (injeção de eventos), T1498 (DoS por flood/lag), T1552 (credenciais SASL/certs) |
| Dragonfly L2 | — (novo) | T1565 (cache poisoning), T1005 (coleta de hot data cross-cell) |
| Infra K8s | T1190, T1556 (admission control malicioso), T1562, T1498 | — |

### 6.4 Security checklist como gate de CI/PR

Evolução do `Bifrost_Security_Checklist.md`: itens viram verificações automatizadas (bloqueantes) ou itens de review obrigatório no template de PR:

| Grupo | Verificação | Ferramenta / automação | Critério objetivo de falha | Bloqueante |
| :-- | :-- | :-- | :-- | :-- |
| Zero Trust | mTLS end-to-end; leaf certs TTL < 48 h; pinning no Muninn | Teste de contrato + policy check (Gatekeeper) | Qualquer endpoint interno aceitando TLS simples; cert emitido com TTL ≥ 48 h | Sim |
| PKI/Svalinn | Root CA offline; rotação de intermediates; auditoria WORM | Item de review no template de PR + auditoria trimestral | Checklist do PR sem os itens marcados; auditoria > 90 dias | Sim (review) |
| Huginn | Sanitização/harden de schemas REST e ISO 8583; bulkhead de conectores; rate limit por merchant | Testes de contrato + OWASP ZAP baseline scan no CI | Alerta ZAP de risco High; schema sem validação de tipo/tamanho | Sim (High) |
| Dados | RBAC append-only no PG; sem PAN/CVV/segredos em logs (DLP lint); criptografia do buffer SiP | SAST (Semgrep ruleset Bifrost) + lint de logging da common lib | Qualquer match da denylist (`pan`, `cvv`, `secret`, `token` em log); migration com GRANT UPDATE/DELETE em tabela append-only | Sim |
| Kafka | ACLs por serviço; tópicos só via IaC e ∈ catálogo canônico da SPEC-002; envelope com correlação | Policy check no `terraform plan` + teste de integração + `check-topics` | Tópico criado fora do módulo IaC ou fora do catálogo (ex.: `bifrost.topology.*`); mensagem sem headers obrigatórios | Sim |
| Infra | PSS `restricted`; NetworkPolicy default-deny; OPA ativo; imagens sem CVE crítico | Trivy + Gatekeeper (deny) | CVE crítico na imagem; pod fora de `restricted`; namespace sem default-deny | Sim |
| IaC | Sem segredos em `.tf`; `sensitive = true`; multi-party approval em prod | tfsec + tflint + branch protection (2 aprovadores em prod) | Qualquer finding tfsec HIGH/CRITICAL; secret literal detectado; PR de prod com < 2 aprovações | Sim |

Um PR só é mesclável com o gate verde ou com **exceção formal** registrada no registro de riscos, contendo obrigatoriamente: risco associado (R-xx), justificativa, dono nomeado, prazo de expiração ≤ 30 dias e aprovação do Security Eng. Exceção expirada volta a bloquear o merge automaticamente. Indisponibilidade de uma ferramenta do gate é **fail-closed** (o check falha, não é pulado).

## 7. Contratos

- **REST:** N/A — a baseline não expõe API (justificativa: é documento normativo + gate de CI). Exige que toda spec futura declare autenticação/autorização por endpoint no seu OpenAPI.
- **Eventos Kafka:** exige envelope com `metadata` de correlação (SPEC-002) para trilha de auditoria. Os contratos dos tópicos de segurança são definidos **normativamente aqui** e implementados na Fase 3 (Svalinn):
  - `bifrost.security.certs` — eventos `CertificateIssued`/`CertificateRevoked`; chave de partição `device_id`; 6 partições, retenção 30 dias. Exemplo (`CertificateRevoked`):

    ```json
    {
      "event_id": "1b7c…", "event_type": "CertificateRevoked", "version": 1,
      "occurred_at": "2026-08-20T12:00:00Z",
      "data": { "device_id": "dev_0001", "cert_serial": "4F:AB:…", "reason": "key_compromise" },
      "metadata": { "tenant_id": "tenant-1", "stamp_id": "br-south-1", "correlation_id": "corr-9", "causation_id": null }
    }
    ```

  - `bifrost.security.crl` — eventos `CRLPublished` (base 24 h + deltas 5 min) e `EmergencyCertRevoked` (revogação emergencial P0, GAP-02); chave `ca_id`; 1 partição (ordem total por CA), `cleanup.policy=compact`. Exemplo (`EmergencyCertRevoked`):

    ```json
    {
      "event_id": "9d2e…", "event_type": "EmergencyCertRevoked", "version": 1,
      "occurred_at": "2026-08-20T12:00:03Z",
      "data": { "ca_id": "svalinn-int-2026a", "cert_serial": "4F:AB:…", "fraud": true },
      "metadata": { "tenant_id": "tenant-1", "stamp_id": "global", "correlation_id": "corr-9", "causation_id": "1b7c…" }
    }
    ```

  - `bifrost.security.artifacts` — eventos `ArtifactSigned`/`ArtifactRevoked` (ARL, GAP-10); chave `artifact_type`; 3 partições, `cleanup.policy=compact`; payload `data` com `artifact_type`, `artifact_version`, `kid`, `supersedes[]`.

  Nomes alternativos (ex.: `bifrost.security.revocation.pushed`) são proibidos pelo catálogo canônico da SPEC-002.
- **ISO 8583:** superfícies de injeção em payloads ISO tratadas nas specs da Fase 1 com referência a [`v3/referencias/iso8583/`](../referencias/iso8583/).

## 8. Modelo de Dados

N/A como schema PostgreSQL próprio — justificativa: nesta fase o registro de riscos vive como documento versionado no repositório (auditável por Git), sem banco dedicado. Formato normativo do registro (`v3/fase-0-fundacao/risk-register.yaml`, um item por risco):

```yaml
- id: R-08                    # obrigatório, único
  titulo: "Poisoning/abuso do Kafka Global"
  servico: kafka-global       # componente v2
  probabilidade: media        # baixa | media | alta
  impacto: alto               # medio | alto | critico
  prioridade: P0              # P0 | P1 | P2
  dono: platform              # obrigatório para P0/P1
  spec_associada: SPEC-003    # ou fase (ex.: fase-3)
  gaps: [GAP-02]              # rastreio opcional
  status: aberto              # aberto | mitigando | aceito | fechado
  excecoes: []                # {pr, justificativa, dono, expira_em}
```

Requisitos sobre dados de terceiros: logs de auditoria em armazenamento WORM (recomendação legada mantida), eventos de pagamento imutáveis (append-only).

## 9. Requisitos Não-Funcionais

Herdar [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md); deltas:

- Gate de segurança adiciona no máximo 5 min (p95) ao pipeline de CI; taxa de falso positivo do lint de logs < 5% das falhas do gate (medida mensalmente sobre as exceções aprovadas).
- 100% dos riscos P0/P1 com dono nomeado e spec associada; idade máxima de risco P0 aberto sem plano de mitigação: 30 dias.
- Exceções formais expiram em ≤ 30 dias; nenhuma exceção ativa sem dono.
- Revisão do threat model a cada mudança de topologia (novo serviço, novo ADR) e no mínimo a cada 90 dias; alerta automático se a última revisão exceder 90 dias.
- `signature_integrity ≥ 99.99%` e `sip_data_loss = 0` (SLOs v2 §2.8) adotados como indicadores de eficácia da baseline.

## 10. Segurança

Esta spec **é** a referência de segurança da Fase 0. Princípios herdados do legado e mantidos: Zero Trust real (mTLS universal — dispositivos via Svalinn, workloads via SPIFFE/SPIRE, humanos via Keycloak apenas em APIs administrativas), PAN/CVV nunca visíveis a backends (`pan_token` E2EE opaco, fora de PCI-scope), minimização de dados, least privilege e execução non-root em todos os componentes.

## 11. Observabilidade

- Alertas de segurança obrigatórios: falha de validação de assinatura de mapa (> 0), tentativa de UPDATE/DELETE em `payment_events`, mensagens em DLT de tópicos de segurança, drift de Gatekeeper, expiração de certificado < 7 dias, drenagem de `kafka_fallback` estagnada.
- Dashboard de postura: cobertura do gate por repositório, riscos abertos por prioridade, idade dos P0/P1 (GAP-13 — observabilidade do fluxo de confiança end-to-end rastreado como risco P2).
- Auditoria: webhooks de auditoria do K8s + logs assinados das ações do Svalinn centralizados.

## 12. Critérios de Aceite

```gherkin
Cenário: Riscos P0/P1 com dono e spec associada
  Dado o risk register consolidado da topologia v2
  Quando o registro é publicado
  Então todo risco P0 e P1 possui dono nomeado, mitigação requerida e spec associada
  E nenhum risco referencia Yggdrasil, Mimir, Forseti, RabbitMQ, YugabyteDB ou MinIO como componente ativo

Cenário: GAPs do Svalinn rastreados como riscos
  Dado o documento v2/svalinn-gap-analysis.md com GAP-01 a GAP-15
  Quando o risk register é gerado
  Então cada GAP aparece como risco com a prioridade original (P0/P1/P2) preservada
  E os GAPs P0 (GAP-01, GAP-02, GAP-03) estão associados a specs das Fases 1 ou 3

Cenário: Gate de segurança bloqueia PR não conforme
  Dado um PR que introduz um log contendo um campo de dados sensíveis (ex.: pan)
  Quando o pipeline de CI executa o gate de segurança
  Então o gate falha com apontamento do arquivo e da regra violada
  E o merge permanece bloqueado até correção ou exceção formal com dono e prazo

Cenário: Novas superfícies v2 cobertas pelo threat model
  Dado o threat model re-baselineado
  Quando as seções por serviço são revisadas
  Então Kafka Global, Dragonfly L2 e o buffer kafka_fallback possuem análise STRIDE e técnicas MITRE mapeadas
  E cada um possui pelo menos um risco correspondente no registro (R-08, R-09, R-10)

Cenário: Imagem com CVE crítico é rejeitada
  Dado um PR que atualiza a imagem base de um serviço para uma versão com CVE crítico conhecido
  Quando o scan Trivy roda no CI
  Então o pipeline falha e reporta o CVE
  E a política de admissão (Gatekeeper) impede o deploy da imagem no cluster

Cenário: Exceção formal expirada volta a bloquear o merge
  Dado um repositório com exceção formal aprovada há 31 dias (prazo máximo: 30)
  Quando um novo PR é aberto e o gate executa
  Então o gate falha indicando a exceção expirada, o risco associado e o dono
  E o merge permanece bloqueado até renovação da exceção ou correção definitiva

Cenário: Ferramenta do gate indisponível é fail-closed
  Dado o serviço do scanner (ex.: Trivy DB) indisponível durante o CI
  Quando o gate de segurança executa
  Então o check correspondente falha com erro de indisponibilidade (não é pulado)
  E o merge permanece bloqueado até o scanner voltar e o check passar

Cenário: Revisão trimestral atrasada gera alerta
  Dado o threat model com última revisão registrada há 91 dias
  Quando o job diário de postura executa
  Então um alerta é aberto para o dono da baseline (Security Eng.)
  E o dashboard de postura exibe a revisão como vencida
```

## 13. Plano de Entrega

| Fatia | Conteúdo | Tamanho | DoR | DoD |
| :-- | :-- | :-- | :-- | :-- |
| **S1** | Threat model v2: STRIDE por serviço + attack trees atualizadas (sem Yggdrasil/Mimir/Forseti) | **M** | Topologia SAD v6.0.0 Final congelada | Cenário "Novas superfícies v2 cobertas" do §12 verde; nenhum componente extinto citado como ativo |
| **S2** | Risk register v2 (`risk-register.yaml`): R-01…R-18 completos + matriz MITRE consolidada | **M** | S1 mesclada; donos por área confirmados (Security Eng., App Sec, Platform, SRE, Mobile/SDK) | Cenários "Riscos P0/P1 com dono" e "GAPs rastreados" do §12 verdes; mapeamento dos 15 GAPs sem lacuna |
| **S3** | Checklist → gate de CI (Semgrep, lint de logs, Trivy, tfsec, `check-topics`) integrado ao pipeline de referência da SPEC-002 | **G** | SPEC-002 S6 disponível (pipeline de referência) | Cenários "Gate bloqueia PR", "Imagem com CVE" e "Fail-closed" do §12 verdes; gate ≤ 5 min p95 medido |
| **S4** | Policies OPA/Gatekeeper mínimas (PSS restricted, deny de imagens vulneráveis, fronteira IaC da SPEC-003) | **M** | SPEC-003 S1 disponível (cluster dev) | Policies em modo `deny` no cluster dev; cenário "Fronteira respeitada" da SPEC-003 §12 verde |
| **S5** | Processo vivo: template de exceção (campos do §6.4), job de expiração, cadência trimestral, dashboard de postura | **P** | S2 e S3 mescladas | Cenários "Exceção expirada" e "Revisão trimestral atrasada" do §12 verdes; dashboard publicado |

- **DoR global:** topologia v2 congelada (SAD v6.0.0 Final); `svalinn-gap-analysis` aceito como insumo; donos por área nomeados (tabela §6.2).
- **DoD global:** todos os cenários do §12 verdes; registro publicado e referenciado pelas seções 10 de SPEC-001/002/003; gate ativo no pipeline de referência; primeira revisão trimestral agendada com data.

## 14. Referências

- Fontes legadas transformadas: [`v1/Bifrost/docs/security/Bifrost_Threat_Model.md`](../../v1/Bifrost/docs/security/Bifrost_Threat_Model.md), [`v1/Bifrost/docs/security/Bifrost_MITRE_Matrix.md`](../../v1/Bifrost/docs/security/Bifrost_MITRE_Matrix.md), [`v1/Bifrost/docs/security/Bifrost_Risk_Register.md`](../../v1/Bifrost/docs/security/Bifrost_Risk_Register.md), [`v1/Bifrost/docs/security/Bifrost_Threat_Matrix.md`](../../v1/Bifrost/docs/security/Bifrost_Threat_Matrix.md), [`v1/Bifrost/docs/security/Bifrost_Security_Checklist.md`](../../v1/Bifrost/docs/security/Bifrost_Security_Checklist.md)
- Documentos v2 relacionados: [`v2/svalinn-gap-analysis.md`](../../v2/svalinn-gap-analysis.md), [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md), [`v2/services/svalinn.md`](../../v2/services/svalinn.md), [`v2/services/heimdall.md`](../../v2/services/heimdall.md)
