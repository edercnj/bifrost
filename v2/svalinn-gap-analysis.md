---
document: svalinn-gap-analysis
version: v1.0
date: 2026-03-14
scope: Svalinn + Bifrost Ecosystem
---

# Svalinn — Gap Analysis & Plano de Melhoria

---

## 1. Contexto

Esta análise foi conduzida a partir da leitura integral de todos os serviços do Bifrost v2 (Svalinn, Heimdall, Huginn, Muninn, Vanir, Sindri, Brokkr), dos fluxos cross-service, das ADRs e dos padrões globais. O foco é identificar lacunas de segurança, resiliência, operação e consistência arquitetural — priorizando o papel do Svalinn como autoridade central de identidade e confiança da plataforma.

Os gaps estão organizados por criticidade (P0 a P3), cada um com diagnóstico, impacto, e plano de correção detalhado.

---

## 2. Gaps Identificados

### GAP-01 — Rotação de Chave Pública no Muninn SDK (P0)

**Diagnóstico:** A chave pública do Svalinn é embarcada estaticamente no binário do SDK Muninn. O documento menciona `Certificate Pinning contra este arquivo ou seu hash` e atualização via Store. O campo `kid` (Key ID) existe no contrato de assinatura, mas o SDK não documenta suporte a múltiplas chaves públicas simultâneas.

**Impacto:** Se a chave privada de assinatura do Svalinn for comprometida (ou precisar de rotação planejada), todos os SDKs em campo continuarão confiando na chave antiga até receberem update via Play Store / App Store / TMS. Em um cenário de comprometimento, isso cria uma janela de vulnerabilidade proporcional à velocidade de adoção do update — que em dispositivos PoA (POS) com TMS pode ser de semanas.

**Plano de Correção:**

1. **Multi-Key Trust Store no SDK:** Embarcar um Trust Store com N chaves públicas indexadas por `kid` (ex: `svalinn-sign-2026a`, `svalinn-sign-2026b`). O SDK valida a assinatura usando o `kid` indicado no artefato. Se o `kid` não existir no Trust Store local, o SDK tenta atualizar o Trust Store via endpoint seguro (Heimdall ou endpoint dedicado).

2. **Endpoint de Trust Anchor Discovery:** Criar `GET /api/v1/trust-anchors` no Svalinn (ou via Heimdall CDN), que retorna a lista de chaves públicas ativas, assinadas pela Root CA. O SDK faz pull periódico (ex: a cada 24h) e atualiza o Trust Store local. O endpoint é servido via CDN com cache longa (1h) para não gerar carga.

3. **Overlap Period obrigatório:** Toda rotação de chave de assinatura deve manter a chave antiga ativa por pelo menos 90 dias. O Svalinn assina com a nova chave, mas SDKs com Trust Store antigo ainda validam pela chave anterior. O `kid` permite coexistência.

4. **Revogação de Chave de Assinatura via CRL:** Estender o conceito de CRL para incluir `kid` revogados. Se um `kid` aparece na CRL (que o SDK já consome via Heimdall CDN), ele é removido do Trust Store local.

5. **Atualizar Muninn.md:** Documentar o fluxo de Trust Store Discovery, o comportamento de fallback (usa última chave conhecida se endpoint indisponível), e o ciclo de vida do `kid`.

---

### GAP-02 — Ausência de OCSP Stapling / CRL Push Ativo (P0)

**Diagnóstico:** A CRL é gerada periodicamente (SLO < 1h de freshness) e publicada no Object Storage + Heimdall CDN. Os ingress controllers fazem pull periódico. Não há menção a OCSP (Online Certificate Status Protocol) nem a mecanismo push para invalidação imediata.

**Impacto:** Entre a revogação de um certificado e a próxima CRL pull pelo ingress controller, um dispositivo comprometido pode continuar transacionando. No pior caso, isso é 1h (SLO de freshness) + tempo de propagação CDN. Para um cenário de fraude ativa em dispositivo comprometido, 1h de janela é inaceitável em fintech.

**Plano de Correção:**

1. **OCSP Responder embutido no Svalinn Core:** Implementar `GET /api/v1/ocsp` (RFC 6960). O Vault já possui engine OCSP nativa. O Svalinn expõe como proxy, cacheando respostas por 5 min (balanceia entre freshness e carga).

2. **OCSP Stapling no Ingress Controller:** Configurar os ingress controllers para fazer OCSP stapling — eles consultam o OCSP responder e anexam a resposta no TLS handshake. O SDK não precisa fazer chamadas adicionais; a resposta OCSP vem no handshake.

3. **CRL Delta (RFC 5280 §5.2.4):** Em vez de gerar a CRL completa a cada ciclo, implementar CRL Deltas. A CRL base é publicada a cada 24h; CRL Deltas (apenas novos revogados desde a última base) são publicadas a cada 5 min. Ingress controllers aplicam deltas sobre a CRL base cacheada.

4. **Emergency Revocation Push via Kafka → Ingress:** Para cenários P0 (ex: `MerchantSuspended` com flag `fraud=true`), o Svalinn publica um evento `EmergencyCertRevoked` no topic `bifrost.security.crl`. Ingress controllers (via sidecar) consomem esse evento e adicionam o serial à blocklist local imediatamente, sem esperar o ciclo de CRL.

5. **Métricas adicionais:**
   - `svalinn_ocsp_latency_ms` — P99 < 50ms
   - `svalinn_crl_delta_age_seconds` — alert se > 600s
   - `svalinn_emergency_revocation_propagation_ms` — tempo entre publish e enforcement no ingress

---

### GAP-03 — Segurança da Comunicação Huginn → Adquirente (P0)

**Diagnóstico:** O documento do Huginn descreve a comunicação com adquirentes como `ISO 8583 / TCP`. Não há menção explícita a TLS wrapping, certificate pinning com o adquirente, ou mecanismo de autenticação mútua nessa conexão.

**Impacto:** Se a comunicação com o adquirente é plaintext TCP, um atacante posicionado na rede entre o Stamp e o adquirente pode fazer MITM, capturando dados de transação (incluindo PAN tokenizado e PIN block). Mesmo com PIN block criptografado (DUKPT), a exposição de metadados transacionais e a possibilidade de replay é um risco grave.

**Plano de Correção:**

1. **Documentar explicitamente no Huginn.md:** Esclarecer se ISO 8583 opera sobre TLS (ISO 8583 over TLS é prática padrão em adquirentes modernos) ou se há VPN/tunnel dedicado. Se plaintext, criar ADR para migração.

2. **TLS obrigatório para novos adquirentes:** Toda nova integração deve ser ISO 8583 over TLS 1.3. O `huginn-protocol-module` deve validar o certificado do adquirente (certificate pinning ou trust store dedicado).

3. **Certificate Pinning por Adquirente:** No `routing_rules` ou em configuração do `huginn-protocol-module`, incluir o fingerprint (SHA-256 do certificado ou da chave pública) do adquirente esperado. Conexão rejeitada se o fingerprint não corresponder.

4. **Mutual TLS com Adquirentes (onde suportado):** Para adquirentes que suportam mTLS, o Huginn apresenta certificado emitido pelo Svalinn com role `ACQUIRER_CLIENT`. Isso estende o modelo Zero Trust até a fronteira da rede.

5. **Monitoramento de integridade da conexão:** Métrica `huginn_acquirer_tls_version` (gauge por adquirente) para detectar downgrade. Alerta se TLS < 1.2.

---

### GAP-04 — Algoritmo de Criptografia do Buffer SiP (P1)

**Diagnóstico:** O Huginn documenta que o buffer de Stand-in Processing (SiP) é criptografado em PVC, mas não especifica o algoritmo, modo de operação, derivação de chave, ou política de rotação.

**Impacto:** Sem especificação, não é possível auditar a conformidade PCI-DSS do SiP. O buffer contém dados de transação (incluindo PAN tokenizado), e se a criptografia for fraca (ex: AES-CBC sem HMAC, ou chave estática), um atacante com acesso ao node/PVC pode extrair dados.

**Plano de Correção:**

1. **Especificar no Huginn.md:**
   - Algoritmo: AES-256-GCM (AEAD — confidencialidade + integridade)
   - Key Derivation: HKDF-SHA256 a partir de secret gerenciado pelo Vault
   - IV: Aleatório por registro (nunca reutilizado)
   - Key Rotation: A cada 24h ou a cada 10k registros (o que ocorrer primeiro)

2. **Key Management via Vault Transit Engine:** O Huginn solicita chaves de criptografia do SiP via Vault Transit (envelope encryption). A chave mestra (KEK) fica no Vault; o Huginn recebe uma DEK (Data Encryption Key) efêmera. Rotação da KEK é automática via Vault policy.

3. **Secure Deletion:** Quando o buffer é drenado, os blocos criptografados são sobrescritos (não apenas deletados) e o DEK é destruído. Documentar no Huginn.md.

4. **Teste de validação:** Adicionar cenário de chaos engineering: `compromised-node-sip-extraction` — atacante com acesso ao PVC tenta extrair dados. Critério de sucesso: dados ilegíveis sem KEK.

---

### GAP-05 — Governance de Routing Rules: Separation of Duties (P1)

**Diagnóstico:** O fluxo de Routing Rules é: `Engineer push Rules JSON via CI/CD → Svalinn assina hash → publicado via Kafka → Huginn consome`. O Svalinn assina automaticamente qualquer regra que chega via pipeline. Não há evidência de approval workflow, peer review, ou separation of duties entre quem escreve a regra e quem a aprova.

**Impacto:** Um engenheiro com acesso ao pipeline pode criar uma routing rule maliciosa que desvia transações para um adquirente específico (ou modifica condições de roteamento), e o Svalinn assina sem questionar. A assinatura do Svalinn confere legitimidade criptográfica a uma regra potencialmente fraudulenta.

**Plano de Correção:**

1. **Approval Gate no CI/CD:** O pipeline de rules deve exigir aprovação de pelo menos 2 revisores (quorum 2-of-N) antes de enviar para o Svalinn. Git-based approval (PR com required reviewers) é suficiente se o pipeline só publica a partir de branches protegidas.

2. **Svalinn Rule Policy Engine:** Antes de assinar, o Svalinn valida a regra contra um conjunto de políticas (OPA/Rego ou lógica interna):
   - Regra não pode rotear 100% do tráfego para um único adquirente (threshold configurável)
   - Regra não pode alterar roteamento de merchants com flag `high_risk`
   - Diff da regra anterior: mudanças que excedem threshold (ex: > 30% de merchants afetados) requerem flag `bulk_change=true` no request, senão rejeitado

3. **Audit Trail de Autoria:** O request de assinatura deve incluir `author_id` (OIDC claim do CI/CD service account) e `approvers` (lista de IDs dos revisores). Esses campos são persistidos no `svalinn_audit_log` junto com o evento `RULE_SIGNED`.

4. **Rollback de Regras:** Implementar `POST /api/v1/artifacts/sign` com `artifact_version` decremental para permitir rollback assinado. O Huginn aceita a versão mais recente (maior `artifact_version`), mas pode ser instruído a reverter via evento Kafka `RuleRollback`.

5. **Alertas:** Regra assinada sem `approvers` → alerta P2. Regra com `bulk_change=true` → notificação ao canal de segurança.

---

### GAP-06 — Certificate Binding apenas na Application Layer (P1)

**Diagnóstico:** O fluxo transacional (Jornada 5.3) mostra que o Ingress Controller extrai o `MerchantID` do certificado e repassa via header `X-Merchant-ID`. O Huginn valida `cert merchant_id == payload merchant_id` (401 CERT_MISMATCH). Porém, essa validação é inteiramente na camada de aplicação.

**Impacto:** Se o Ingress Controller for comprometido ou mal configurado (ex: header `X-Merchant-ID` injetado externamente), o Huginn pode processar transações com merchant_id forjado. O Ingress é um componente de infraestrutura, não de aplicação — bugs de configuração são mais prováveis que bugs de código.

**Plano de Correção:**

1. **Defense in Depth no Ingress Controller:** Configurar o Ingress para rejeitar requests que já contenham o header `X-Merchant-ID` no request original (strip de headers internos). O header só pode ser injetado pelo próprio Ingress após extração do certificado.

2. **Assinatura do Header pelo Ingress:** O Ingress assina o header `X-Merchant-ID` com uma chave HMAC compartilhada com o Huginn (ou via mTLS interno). O Huginn valida a assinatura do header antes de usá-lo. Isso previne injeção por componentes intermediários.

3. **Validação Dupla no Huginn:** Manter a validação existente (cert merchant_id == payload merchant_id) como segunda camada. Documentar como defense-in-depth.

4. **Teste de penetração específico:** Cenário: atacante injeta header `X-Merchant-ID` arbitrário em request direto ao Huginn (bypassing Ingress). Critério de sucesso: request rejeitado.

---

### GAP-07 — Proteção de Chaves da CA Intermediária via Cloud KMS (P1)

**Diagnóstico:** O Vault utiliza Shamir's Secret Sharing (3/5) para unseal, e a Root CA é offline/air-gapped. As chaves privadas das CAs Intermediárias residem no Vault em modo software. Não há menção a proteção adicional da chave mestra (seal key) nem das chaves de CA via backend criptográfico externo.

**Impacto:** Dois riscos distintos. Primeiro, em modo software-only, as chaves da CA Intermediária existem em memória do Vault e no storage backend (encrypted, mas em disco) — um atacante com acesso ao node pode extrair a chave via memory dump. Segundo, o Shamir unseal é um risco operacional: se 3 de 5 operadores não estiverem disponíveis quando o Vault precisa de unseal (restart, upgrade, falha de node), a CA inteira fica offline e nenhum certificado pode ser emitido.

**Análise de Alternativas:**

O espectro de opções para proteger chaves de CA vai de HSM dedicado (máxima segurança, máximo custo) até Vault software-only (mínima proteção, mínimo custo). A análise a seguir considera o contexto multi-cloud do Bifrost.

**Opção 1 — HSM Dedicado (CloudHSM, Luna, YubiHSM):** A chave privada nunca sai do hardware. Mesmo com root access no node, o atacante não extrai a chave — apenas pode chamar a API de assinatura enquanto mantiver acesso. Custo: $1,100-2,200/mês (CloudHSM em HA) ou $20k-50k capex (Luna on-prem). Exige HSM em cada cloud provider e no site de DR. Inviável para desenvolvimento local. Melhor opção se regulatório exigir FIPS 140-2 Level 3 explicitamente para CA keys.

**Opção 2 — Cloud KMS como Vault Seal (Recomendada):** A chave mestra do Vault é protegida pelo KMS do cloud provider, que internamente usa HSM (FIPS 140-2 Level 3 em todos os major providers). O Vault faz auto-unseal via KMS — elimina a cerimônia Shamir no dia-a-dia. As chaves da CA existem no Vault storage, criptografadas pela master key protegida pelo KMS. Um atacante precisaria comprometer simultaneamente o Vault E o KMS para extrair as chaves. Custo: ~$1-5/mês. Funcionalidade equivalente ao HSM dedicado para o vetor de ataque mais provável (backup compromise), com custo 100x menor.

**Opção 3 — Vault Transit Auto-Unseal (multi-cloud sem KMS):** Uma instância Vault "primária" protege a master key da instância "operacional". Útil para providers sem seal type nativo (ex: Blue Ocean). Sem dependência de cloud provider, mas adiciona um segundo cluster Vault para operar.

**Opção 4 — SoftHSM (desenvolvimento e CI):** Implementação software do PKCS#11. Zero proteção adicional, mas implementa a mesma API que HSM real. Garante que código e pipelines funcionem identicamente com HSM/KMS em produção.

**Decisão: Cloud KMS como caminho principal.** HSM dedicado apenas se exigido por auditor/regulatório. O Vault é a camada de abstração — o Svalinn Core não sabe qual seal type está por baixo.

**Matriz Multi-Cloud:**

| Ambiente      | Vault Seal Type   | Provider              | FIPS Level | Custo/mês  |
| :------------ | :---------------- | :-------------------- | :--------- | :--------- |
| **Dev/CI**    | shamir (dev mode) | SoftHSM (PKCS#11)    | N/A        | $0         |
| **Staging**   | transit           | Vault primário        | N/A        | ~$50       |
| **Prod AWS**  | `awskms`          | AWS KMS (CMK)         | Level 3    | ~$1        |
| **Prod GCP**  | `gcpckms`         | GCP Cloud KMS         | Level 3    | ~$1        |
| **Prod Azure**| `azurekeyvault`   | Azure Key Vault (Premium) | Level 2* | ~$5    |
| **Prod OCI**  | `ocikms`          | OCI KMS (Virtual Private Vault) | Level 3 | ~$3  |
| **Prod Blue Ocean** | `transit` ou `pkcs11` | Transit Vault ou PKCS#11 HSM | Variável | Variável |

> \* Azure Key Vault Premium usa HSM-backed keys (Level 2). Para Level 3, Azure oferece Managed HSM (~$4,800/mês) — só justificável se regulatório exigir.

**Análise de Vetores de Ataque:**

| Vetor de Ataque                         | Vault Software | Cloud KMS | HSM Dedicado |
| :-------------------------------------- | :------------- | :-------- | :----------- |
| RCE no container do Vault (memory dump) | Chave extraída permanentemente | Chave extraída enquanto Vault unsealed | Chave nunca extraída (só API calls) |
| Insider com acesso ao node              | Idem acima     | Idem acima | Idem HSM — chave protegida |
| Comprometimento de backup (snapshot)    | Atacante precisa Shamir shares | Atacante precisa KMS access | Snapshot contém apenas key handles |
| Indisponibilidade operacional           | Shamir ceremony (3/5 humanos, RTO ~15min) | Auto-unseal (RTO ~30s) | Auto-unseal via PKCS#11 (RTO ~30s) |
| Perda total do datacenter               | Restore snapshot + Shamir | Restore snapshot + KMS cross-region | Restore snapshot + HSM no site DR |

O vetor mais provável em produção é o comprometimento de backup e a indisponibilidade operacional. Cloud KMS resolve ambos a custo negligível. O vetor de RCE no container é mitigado por hardening (seccomp, no-ptrace, read-only rootfs, non-root) e é idêntico entre Cloud KMS e Vault software — apenas HSM dedicado protege contra esse vetor. A diferença prática é: com Cloud KMS, o atacante extrai a chave e pode assinar offline para sempre. Com HSM, o atacante só assina enquanto tem acesso. Para o Bifrost, isso é mitigado por CRL — se detectado, revoga-se a CA Intermediária e emite-se nova (cross-sign).

**Plano de Correção:**

1. **Migração de Shamir para Cloud KMS Auto-Unseal (Prioridade Máxima):** Esse é o ganho operacional imediato — elimina a cerimônia humana de unseal, reduz RTO de 15min para 30s, e protege backups com chave KMS.
   - Criar KMS key no cloud provider do Stamp-MGMT
   - Configurar Vault: `seal "awskms" { kms_key_id = "..." }` (ou equivalente por provider)
   - Executar `vault operator unseal -migrate` para migrar de Shamir para KMS
   - Manter Shamir shares como break-glass (se KMS indisponível, fallback manual)

2. **Módulo Crossplane para Seal Config:** Encapsular a configuração do seal como módulo de infraestrutura que recebe `cloud_provider` como input e gera o seal config correto. O Sindri provisiona o Stamp-MGMT com o seal type adequado automaticamente.
   ```yaml
   # Exemplo: crossplane composition
   spec:
     cloud_provider: aws    # aws | gcp | azure | oci | blue_ocean
     vault_seal:
       type: auto           # auto = resolve para cloud KMS; manual = shamir
       kms_key_alias: bifrost-vault-seal
   ```

3. **DR Cross-Cloud:** Documentar o procedimento de disaster recovery quando DR está em cloud diferente do primário. O snapshot do Vault criptografado com KMS-A não pode ser restaurado diretamente com KMS-B. Procedimento:
   - Restore snapshot em ambiente temporário com acesso a KMS-A (cross-account/cross-cloud IAM)
   - `vault operator seal -migrate` para KMS-B
   - Validar integridade da CA (emitir cert de teste, verificar chain)
   - Promover como novo primário

4. **Hardening do Node do Vault (defesa em profundidade):** Independente do seal type, aplicar:
   - Container: `securityContext.readOnlyRootFilesystem: true`, `allowPrivilegeEscalation: false`
   - Seccomp profile: block `ptrace`, `process_vm_readv` (previne memory dump)
   - Pod Security Standard: `restricted`
   - Node dedicado: taint/toleration para isolar o Vault em nodes dedicados (sem co-tenancy)
   - Audit: `audit.k8s.io` + Falco para detecção de comportamento anômalo no node

5. **SoftHSM para Desenvolvimento:**
   - Incluir SoftHSM no docker-compose de dev do Svalinn
   - Vault em dev mode configura `seal "pkcs11"` apontando para SoftHSM
   - Dev gera CA de teste localmente com mesma API que produção
   - CI pipeline usa SoftHSM para validar que o Svalinn Core funciona com PKCS#11
   - Benefício: código é idêntico entre dev, staging e prod — só muda infra

6. **Escalação para HSM Dedicado (condicional):** Se auditor PCI-DSS ou regulador Bacen exigir FIPS 140-2 Level 3 especificamente para as chaves da CA (não apenas para a master key), escalar para CloudHSM. A migração é transparente: Vault já fala PKCS#11 via SoftHSM em dev — trocar o provider para CloudHSM é configuração, não código. Criar ADR-SEC-010 nesse momento.

7. **Criar ADR-SEC-002:** Registrar a decisão: Cloud KMS como seal type padrão, Shamir como break-glass, HSM dedicado como escalação condicional. Trade-offs documentados: custo ($1-5/mês vs $1,100+/mês), proteção contra vetor RCE (KMS não protege, HSM protege), operacionalidade (auto-unseal vs cerimônia humana), multi-cloud (tabela de seal types por provider).

---

### GAP-08 — Agilidade Criptográfica e Pós-Quântico (P2)

**Diagnóstico:** O Svalinn usa ECDSA P-256 (devices), ECDSA P-384 (CA), Ed25519 (Validators), ES256 (artefatos). Não há menção a plano de migração para algoritmos pós-quânticos, nem a versionamento de algoritmos que permita transição gradual.

**Impacto:** O NIST finalizou os padrões pós-quânticos (CRYSTALS-Dilithium/ML-DSA, CRYSTALS-Kyber/ML-KEM) em 2024. Embora a ameaça quântica prática esteja a anos de distância, a estratégia "harvest now, decrypt later" já é realidade. Dados de transação capturados hoje podem ser descriptografados no futuro. Para uma plataforma com horizonte de 20 anos (TTL da Root CA), isso é relevante.

**Plano de Correção:**

1. **Crypto Agility Framework:** Criar abstração no Svalinn Core que permita trocar algoritmos sem redeployar os consumidores. O campo `alg` nos artefatos já existe; estender para suportar: `ES256`, `Ed25519`, `ML-DSA-65` (Dilithium), `COMPOSITE-ES256-ML-DSA` (híbrido).

2. **Assinaturas Híbridas (Transição):** Durante o período de transição, o Svalinn pode emitir assinaturas híbridas — dual signature com algoritmo clássico + pós-quântico. SDKs antigos validam a assinatura clássica; SDKs novos validam ambas. O `kid` indica qual par de chaves usar.

3. **Timeline:**
   - 2026-2027: Pesquisa e PoC com ML-DSA-65 no Vault (Vault 1.16+ já possui suporte experimental)
   - 2027-2028: Emissão de certificados híbridos para novos devices
   - 2028-2030: Migração gradual (deprecação de certificados pré-quânticos conforme expiram)

4. **Criar ADR-SEC-011:** Documenta a estratégia de agilidade criptográfica e o roadmap pós-quântico.

---

### GAP-09 — Segurança do Dragonfly L2 Cache (P2)

**Diagnóstico:** Dragonfly é compartilhado entre todas as Cells de um Stamp. Armazena merchant context, idempotency keys, routing rules cacheadas, e BIN tables. Não há menção a encryption at rest, namespacing por Cell, ou autenticação na conexão Huginn → Dragonfly.

**Impacto:** Se um pod de uma Cell comprometida acessa o Dragonfly, pode ler dados de outras Cells (cross-tenant data leak). Adicionalmente, um atacante pode envenenar o cache de routing rules (cache poisoning), causando roteamento incorreto.

**Plano de Correção:**

1. **Namespacing por Cell:** Todas as chaves no Dragonfly devem ser prefixadas com `cell_id`. O Huginn já usa `context:merchant_id:device_id` — estender para `cell-{id}:context:merchant_id:device_id`. Network Policies no K8s restringem acesso ao Dragonfly apenas a pods da Cell correspondente.

2. **Autenticação no Dragonfly:** Habilitar `requirepass` no Dragonfly com secret injetado via Vault. Cada Cell recebe um password diferente (derivado de `cell_id` + secret base). O Dragonfly suporta ACLs por user — mapear um user por Cell.

3. **Encryption in Transit:** mTLS entre Huginn e Dragonfly (Dragonfly suporta TLS). Certificados emitidos pelo Svalinn via SPIFFE/SPIRE (já existente para workload identity).

4. **Cache Integrity para Routing Rules:** As routing rules cacheadas no L2 mantêm a assinatura ES256 original. O Huginn revalida a assinatura ao ler do cache (não apenas na primeira ingestão). Isso previne cache poisoning — se a assinatura não bater, a rule é descartada e re-fetched da fonte.

5. **Encryption at Rest:** Se o Dragonfly persistir snapshots (RDB/AOF), habilitar criptografia do PVC (via StorageClass com encryption). Para dados in-memory, a proteção principal é isolation de namespace + network policy.

---

### GAP-10 — Revogação Emergencial de Artefatos Assinados (P2)

**Diagnóstico:** Mapas de topologia e routing rules têm `expires_at` mas não há mecanismo de revogação antecipada. Se uma routing rule maliciosa for assinada e publicada, ela permanece válida até o TTL expirar. A CRL cobre apenas certificados, não artefatos assinados.

**Impacto:** Uma regra de roteamento comprometida pode desviar transações por horas (dependendo do TTL configurado) sem possibilidade de invalidação imediata.

**Plano de Correção:**

1. **Artifact Revocation List (ARL):** Análogo à CRL, mas para artefatos. O Svalinn publica uma ARL que lista `artifact_type + artifact_version + kid` revogados. O Huginn e o Muninn consultam a ARL antes de aplicar um artefato.

2. **Emergency Override via Kafka:** Evento `ArtifactRevoked` no topic `bifrost.security.artifacts`. O Huginn consome e remove imediatamente a regra do cache compartilhado (Dragonfly L2). O Muninn consome (via Heimdall CDN ou push) e descarta o mapa de topologia revogado.

3. **Versão Forçada (Force Version):** O Svalinn pode publicar um artefato com flag `supersedes=[version_list]`. O consumidor, ao receber o novo artefato, invalida todas as versões listadas. Isso funciona como revogação implícita.

4. **Endpoint de verificação:** `GET /api/v1/artifacts/status?type=ROUTING_RULE&version=X` — retorna `ACTIVE` ou `REVOKED`. O Huginn pode consultar periodicamente (polling) ou reagir a eventos Kafka (push).

---

### GAP-11 — Ausência de Rate Limiting e Abuse Protection no Svalinn API (P2)

**Diagnóstico:** Os endpoints do Svalinn (`/sign`, `/revoke`, `/rotate`, `/artifacts/sign`) não mencionam rate limiting, throttling, ou proteção contra abuso. O Svalinn é singleton — um único ponto de escrita.

**Impacto:** Um serviço comprometido ou uma pipeline CI/CD descontrolada pode bombardear o Svalinn com requests de assinatura, causando degradação de performance (afetando onboarding e assinatura de artefatos para toda a plataforma) ou exaustão de recursos do Vault.

**Plano de Correção:**

1. **Rate Limiting por Role/Caller:**
   - Onboarding (device cert): 100 req/s global (burst 200)
   - Artifact signing: 10 req/s por caller (burst 20)
   - Revocation: 50 req/s global (burst 500 para bulk)
   - Admin endpoints: 10 req/s por user

2. **Implementação:** Quarkus SmallRye Fault Tolerance (`@RateLimit`) ou API Gateway (se existir) com quotas por SPIFFE ID do caller (extraído do mTLS).

3. **Circuit Breaker no Vault:** Se Vault responde com latência > 2s, o Svalinn ativa circuit breaker e retorna 503 para novos requests de assinatura (evita cascata). Operações de revogação são prioritárias (fila separada).

4. **Métricas:** `svalinn_rate_limit_rejections_total` (counter, labels: caller, endpoint). Alert se > 10/min (indica possível abuso ou pipeline descontrolada).

---

### GAP-12 — Disaster Recovery do Vault e Backup de Chaves (P1)

**Diagnóstico:** O Svalinn documenta failover do Vault (Raft consensus, unseal ceremony), mas não há menção explícita a backup strategy do Vault storage, recuperação de desastre completo (perda total do Stamp-MGMT), ou teste de DR.

**Impacto:** Perda total do Vault (ex: corrupção do Raft storage, desastre no datacenter) sem backup significa perda das chaves privadas das CAs Intermediárias. Isso invalida toda a hierarquia de confiança — nenhum novo certificado pode ser emitido, e certificados existentes se tornam órfãos (sem CA para gerar CRLs).

**Plano de Correção:**

1. **Vault Snapshot Automatizado:** `vault operator raft snapshot save` executado a cada 6h via CronJob no K8s. Snapshot armazenado em Object Storage (S3-compatible) com encryption at rest (KMS do cloud provider). Retenção: 30 snapshots (7.5 dias).

2. **Cross-Region Replication:** Manter uma réplica read-only do Vault em outra região (Vault Performance Replication, Enterprise). Se o primário cai, promover a réplica. RPO < 6h, RTO < 1h.

3. **Key Escrow da CA Intermediária:** Backup da chave privada da CA Intermediária (encrypted com chave derivada de Shamir shares) em cofre físico (safety deposit box). Procedimento documentado com quórum de 3 operadores para recuperação. Testado anualmente.

4. **DR Runbook:** Documentar procedimento completo de disaster recovery:
   - Cenário 1: Vault corrupted → restore from snapshot
   - Cenário 2: Stamp-MGMT lost → rebuild + restore from snapshot + key escrow
   - Cenário 3: CA Intermediária comprometida → revoke + new CA (cross-sign) + redistribute trust

5. **DR Drill:** Teste de DR trimestral. Métrica: `svalinn_dr_drill_last_success_timestamp`. Alerta se > 120 dias sem drill.

---

### GAP-13 — Observabilidade do Fluxo de Confiança End-to-End (P2)

**Diagnóstico:** Cada serviço tem suas métricas individuais, mas não há dashboard ou métrica que cubra o fluxo de confiança end-to-end: desde a emissão do certificado no Svalinn, passando pela assinatura do mapa no Heimdall, até a validação no Muninn e a verificação de regras no Huginn.

**Impacto:** Quando um dispositivo falha ao transacionar com erro de certificado, o troubleshooting requer correlação manual entre logs de 4+ serviços. Sem visibilidade end-to-end, o MTTR de incidentes de segurança é alto.

**Plano de Correção:**

1. **Trust Chain Dashboard:** Dashboard Grafana dedicado que correlaciona:
   - Certificados emitidos vs ativos vs revogados (Svalinn)
   - Mapas assinados vs validados vs rejeitados (Heimdall → Muninn)
   - Rules assinadas vs aplicadas vs rejeitadas (Svalinn → Huginn)
   - CRL freshness por região (Svalinn Distributor → Heimdall CDN → Ingress)
   - Validation failures por tipo (cert expired, cert revoked, signature invalid)

2. **Distributed Trace para Operações PKI:** Garantir que o `trace_id` do W3C Trace Context propague desde o onboarding (Muninn → Svalinn → Vault) até a primeira transação (Muninn → Ingress → Huginn). Um único trace cobre: geração de chave → CSR → emissão → handshake mTLS → transação.

3. **Métrica Sintética:** Probe sintético que executa o fluxo completo a cada 5 min em staging: ativa device → obtém certificado → consulta topologia → valida assinatura → executa transação → verifica mTLS. Qualquer falha gera alerta P2.

---

### GAP-14 — Eliminação do Keycloak do Fluxo de Onboarding (P1)

**Diagnóstico:** O onboarding de dispositivos depende do Keycloak para validação do ActivationCode. Isso introduz um componente stateful (sessões, tokens OIDC) exatamente no momento em que o Bifrost está bootstrapando uma identidade criptográfica que substitui sessões e tokens. O Keycloak adiciona complexidade operacional (HA, Infinispan, JDBC, upgrades) no path crítico de ativação, e sua indisponibilidade bloqueia completamente o onboarding de novos merchants/devices.

O Vanir já é a source of truth de merchants e devices. O Svalinn já é a autoridade criptográfica. O Keycloak é um intermediário desnecessário neste fluxo.

**Impacto:** Simplificação arquitetural significativa — remove uma dependência síncrona do path de onboarding, elimina um componente do blast radius de falhas, e alinha o onboarding com a filosofia Zero Trust do Bifrost (identidade criptográfica, não tokens de sessão).

**Decisão:** Keycloak permanece **apenas** para autenticação de humanos (Portal, Backoffice, APIs admin via OIDC). Agrega valor real nesse contexto: SSO, MFA, federation com IdPs corporativos (SAML/LDAP/Okta), self-service password reset. Não faz sentido reimplementar isso.

**Plano de Correção:**

1. **ActivationCode Assinado pelo Vanir (Caminho Principal):** O Vanir gera o ActivationCode durante o cadastro do merchant e o assina criptograficamente com Ed25519 (chave de assinatura dedicada, gerenciada pelo Svalinn). O código contém: `merchant_id`, `device_type`, `expires_at`, `nonce`. Formato: `base64url(payload).base64url(signature)`. O código é entregue ao lojista via backoffice (canal já existente).

2. **Validação Local no Svalinn (sem Keycloak):** Ao receber o CSR + ActivationCode, o Svalinn:
   - Decodifica e verifica a assinatura Ed25519 usando a chave pública do Vanir (já conhecida via Trust Store interno)
   - Verifica `expires_at` (rejeita se expirado — TTL sugerido: 72h)
   - Faz `INSERT ... ON CONFLICT DO NOTHING` na `activation_codes_used` e aborta se não inserir (reserva atômica do nonce)
   - Consulta Vanir para confirmar `merchant_id` status = ACTIVE (chamada REST, já existente no fluxo atual)
   - Se tudo válido, assina o CSR normalmente via Vault e atualiza `cert_serial` da linha reservada

3. **Modelo de Dados — Tabela de Códigos Consumidos:**
   ```sql
  CREATE TABLE activation_codes_used (
      nonce           VARCHAR(64) PRIMARY KEY,    -- Nonce do ActivationCode
      merchant_id     VARCHAR(36) NOT NULL,
      device_type     VARCHAR(30) NOT NULL,
      consumed_at     TIMESTAMPTZ NOT NULL DEFAULT NOW(),
      cert_serial     VARCHAR(128)               -- Serial do certificado emitido
  );
   -- Cleanup: DELETE WHERE consumed_at < NOW() - INTERVAL '90 days'
   -- (código já expirou há muito tempo, nonce não será reutilizado)
   ```

4. **Atualizar Fluxo no Svalinn.md (Jornada 5.1):** O diagrama de sequência muda — Keycloak sai do fluxo. Novo fluxo:
   ```
   Lojista digita código → SDK envia CSR + ActivationCode → Svalinn verifica assinatura Ed25519
   → Svalinn consulta Vanir (merchant status) → Svalinn assina CSR via Vault → Certificado emitido
   ```

5. **Migração Gradual:**
   - Fase 1: Implementar novo fluxo de validação no Svalinn (suporte dual: aceita Keycloak OU assinatura Ed25519)
   - Fase 2: Vanir passa a gerar ActivationCodes assinados para novos merchants
   - Fase 3: Deprecar validação via Keycloak no Svalinn (feature flag)
   - Fase 4: Remover dependência do Keycloak no path de onboarding

6. **Keycloak permanece para:**
   - Portal administrativo (OIDC + MFA)
   - Backoffice de operações (SSO com IdP corporativo)
   - APIs admin (token introspection)
   - Esses fluxos não são path crítico transacional e se beneficiam dos recursos do Keycloak

7. **Criar ADR-SEC-012:** Registrar a decisão de remover Keycloak do onboarding, motivação (simplificação, alinhamento Zero Trust, eliminação de SPOF), e o escopo restante do Keycloak (admin-only).

---

### GAP-15 — Ausência de Payload Signing Verification Detalhada no Huginn (P2)

**Diagnóstico:** A Jornada 5.3 menciona que o SDK assina o payload (`SHA256 com PrivKey`) e o Huginn valida a assinatura. Porém, o documento do Huginn não detalha quais campos do payload são incluídos no cálculo do hash, como o Huginn obtém a chave pública do device para verificação, ou o que acontece se a verificação falhar.

**Impacto:** Sem especificação clara, a implementação pode ter inconsistências (ex: campos opcionais incluídos/excluídos do hash entre SDK e Huginn, permitindo replay com campos modificados).

**Plano de Correção:**

1. **Canonical Payload Format:** Documentar no Huginn.md e no Muninn.md o formato canônico do payload para assinatura: quais campos, em qual ordem, serialização (JSON canonicalizado RFC 8785 ou binary protobuf). Nenhum campo opcional deve ser ignorado no cálculo.

2. **Chave Pública via Certificado:** O Huginn extrai a chave pública do certificado mTLS apresentado pelo device (disponível no contexto TLS). Não é necessário buscar em outro lugar — a chave está no certificado que já foi validado pelo Ingress.

3. **Resposta de Erro Específica:** Se a verificação de assinatura falhar, retornar `403 PAYLOAD_SIGNATURE_INVALID` (distinto de `401 CERT_MISMATCH`). Logar com detalhes: `expected_hash`, `received_hash`, `fields_signed`.

4. **Replay Protection:** O payload deve incluir `nonce` (UUID) e `timestamp`. O Huginn rejeita payloads com timestamp > 60s de diferença do server time, e verifica unicidade do nonce via Dragonfly L2 (TTL 120s). Documentar no contrato.

---

## 3. Tabela de Priorização

| ID     | Gap                                          | Prioridade | Esforço   | Impacto Segurança |
| :----- | :------------------------------------------- | :--------- | :-------- | :----------------- |
| GAP-01 | Rotação de chave pública no SDK              | P0         | Alto      | Crítico            |
| GAP-02 | OCSP / CRL Push / Emergency Revocation       | P0         | Alto      | Crítico            |
| GAP-03 | TLS na comunicação Huginn → Adquirente       | P0         | Médio     | Crítico            |
| GAP-04 | Criptografia do buffer SiP                   | P1         | Baixo     | Alto               |
| GAP-05 | Governance de Routing Rules                  | P1         | Médio     | Alto               |
| GAP-06 | Certificate Binding no Ingress               | P1         | Baixo     | Alto               |
| GAP-07 | Cloud KMS Seal + Proteção de CA Keys         | P1         | Médio     | Alto               |
| GAP-12 | Disaster Recovery do Vault                   | P1         | Médio     | Alto               |
| GAP-08 | Agilidade criptográfica / pós-quântico       | P2         | Alto      | Médio (futuro)     |
| GAP-09 | Segurança do Dragonfly L2                    | P2         | Médio     | Médio              |
| GAP-10 | Revogação de artefatos assinados             | P2         | Médio     | Médio              |
| GAP-11 | Rate Limiting no Svalinn API                 | P2         | Baixo     | Médio              |
| GAP-13 | Observabilidade end-to-end                   | P2         | Médio     | Operacional        |
| GAP-15 | Payload signing specification                | P2         | Baixo     | Médio              |
| GAP-14 | Eliminação do Keycloak do onboarding         | P1         | Médio     | Alto (simplificação)|

---

## 4. Plano de Execução por Sprint

### Sprint 1-2 (P0 — Foundational Security)

**GAP-03:** Auditar e documentar estado atual da comunicação com adquirentes. Se plaintext, criar ADR e iniciar migração para TLS.

**GAP-02 (parcial):** Implementar Emergency Revocation Push via Kafka (menor esforço, maior impacto imediato na janela de revogação).

**GAP-04:** Especificar e implementar AES-256-GCM para SiP buffer com Vault Transit Engine.

### Sprint 3-4 (P0 + P1 — Trust Infrastructure)

**GAP-01:** Implementar Multi-Key Trust Store no SDK e endpoint de Trust Anchor Discovery.

**GAP-02 (completo):** OCSP Responder + CRL Delta + OCSP Stapling no Ingress.

**GAP-06:** Defense in depth no Ingress (header stripping + assinatura HMAC).

### Sprint 5-6 (P1 — Governance, DR & Onboarding)

**GAP-05:** Approval gate no CI/CD + Svalinn Rule Policy Engine.

**GAP-12:** Vault snapshot automation + DR runbook + primeiro DR drill.

**GAP-14 (início):** Implementar validação de ActivationCode assinado no Svalinn (suporte dual). Vanir gera códigos assinados para novos merchants.

**GAP-07 (início):** Migrar Vault de Shamir para Cloud KMS auto-unseal. Criar módulo Crossplane para seal config multi-cloud.

### Sprint 7-8 (P1 + P2 — Hardening)

**GAP-07 (conclusão):** Hardening do node do Vault + SoftHSM no pipeline de dev/CI + DR cross-cloud runbook. Criar ADR-SEC-002.

**GAP-14 (conclusão):** Deprecar validação via Keycloak no onboarding (feature flag off). Criar ADR-SEC-012.

**GAP-09:** Namespacing + autenticação no Dragonfly.

**GAP-11:** Rate limiting no Svalinn API.

### Sprint 9-10 (P2 — Completeness)

**GAP-10:** Artifact Revocation List (ARL).

**GAP-15:** Canonical payload format + replay protection.

**GAP-13:** Trust Chain Dashboard + probe sintético.

### Backlog (P2 — Roadmap)

**GAP-08:** Agilidade criptográfica — PoC com ML-DSA-65.

---

## 5. Relação com o Objetivo "Não Usar OAuth2"

O Svalinn já atinge esse objetivo no fluxo transacional — mTLS substitui tokens de sessão. Os gaps identificados não comprometem esse design, mas o fortalecem:

- **GAP-01** garante que a confiança no mTLS (via chave pública embarcada) possa ser rotacionada sem depender de mecanismos de sessão.
- **GAP-02** fecha a janela de revogação, que é o maior risco de uma arquitetura sem tokens (sem token = sem "logout instantâneo" — a CRL é o equivalente, e precisa ser rápida).
- **GAP-06** protege o header `X-Merchant-ID` que é o substituto do "claim de um JWT" — precisa ter a mesma integridade.
- **GAP-15** garante que o payload signing (substituto do token de integridade) seja especificado sem ambiguidade.

Com o GAP-14, o Keycloak é eliminado do fluxo de onboarding — ActivationCodes passam a ser validados criptograficamente pelo Svalinn, sem intermediário de sessão. O Keycloak permanece exclusivamente para autenticação de humanos (Portal, Backoffice, APIs admin via OIDC), onde agrega valor real (SSO, MFA, federation). Nenhum fluxo de device — nem onboarding, nem transacional — depende de OIDC/OAuth2.
