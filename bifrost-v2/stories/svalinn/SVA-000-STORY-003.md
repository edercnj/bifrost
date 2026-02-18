# SVA-000 / STORY-003: CRL Distribution (Worker + MinIO)

**Epic:** SVA-000
**Status:** Draft
**Bloqueada Por:** STORY-001
**Prioridade:** ALTA

## Objetivo

Implementar geração e distribuição de Certificate Revocation Lists (CRL) em menos de 60 segundos via MinIO S3-compatible storage. Todo certificado revogado deve aparecer em CRL antes de ser rejeitado em TLS handshakes.

## Especificação

### Arquitetura de Distribuição

```
Vault (Revoked Certs)
    ↓
Svalinn CRL Distributor (Worker)
    │
    ├→ YugabyteDB: query revoked certificates
    │
    ├→ Generate CRL (X.509 v3)
    │  - issuer: Intermediate CA
    │  - thisUpdate: now()
    │  - nextUpdate: now() + 5min
    │  - revoke list entries: {serial_number, revocation_time, reason}
    │  - sign with Intermediate CA private key
    │
    ├→ MinIO: PUT /crls/{version}/crl.pem
    │
    └→ immuDB: log CRL generation event

Yggdrasil Sidecar:
    ├→ Poll MinIO every 30 seconds
    ├→ Download latest CRL
    ├→ Verify signature (Intermediate CA public key)
    └→ Use in TLS handshake verification
```

### Componentes

| Componente | Tecnologia | TTL |
|:---|:---|:---|
| CRL Generation | Java Worker, Bouncy Castle | 5 minutos |
| CRL Storage | MinIO (Stamp-MGMT) | immutable |
| CRL Distribution | S3 API (GETs), replicated | global |
| CRL Polling | Yggdrasil Sidecar | 30 segundos |

### State Machine: CRL Lifecycle

```
[GENERATION] → [SIGNING] → [PUBLICATION] → [REPLICATION] → [READY]
   ↓              ↓           ↓                 ↓              ↓
T+0s            T+2s        T+5s             T+10-30s      T+60s max
```

### Specifications

**CRL X.509 v3 Structure:**
```
Certificate List:
  Version: v2 (X.509 v3)
  Signature Algorithm: SHA256withECDSA
  Issuer: CN=Bifrost Intermediate CA v1, O=Bifrost Inc.
  thisUpdate: [timestamp]
  nextUpdate: [timestamp + 5 minutes]

  RevokedCertificates:
    Serial: XXXX, revocationDate: [timestamp], reason: keyCompromise
    Serial: YYYY, revocationDate: [timestamp], reason: cessationOfOperation
    ...

  AuthorityKeyIdentifier: [Intermediate CA key ID]
  CRL Number: [incremental counter]
  IssuingDistributionPoint: ldap://[url] or http://[s3-url]
```

**MinIO Bucket Structure:**
```
s3://bifrost-crls/
  v1/
    crl.pem                    # Latest CRL (signed)
    crl.pem.sig                # Signature (if needed for verification)
    crl-metadata.json          # {version, issued_at, expires_at, entries_count}
  v2/
    crl.pem                    # Future version

  manifest.json              # Index of all CRL versions
```

### Algorithms

**CRL Generation (Pseudo-code):**
```java
CRL generateCRL() {
  // 1. Query Vault for revoked certificates
  List<RevokedCert> revoked = vault.listRevokedCertificates();

  // 2. Build CRL entries
  List<RevokedCertificateEntry> entries = new ArrayList<>();
  for (RevokedCert cert : revoked) {
    entries.add(new RevokedCertificateEntry(
      serialNumber: cert.getSerialNumber(),
      revocationDate: cert.getRevokedAt(),
      reason: RevocationReason.from(cert.getReason())
    ));
  }

  // 3. Create CRL
  X509CRLBuilder crlBuilder = new X509CRLBuilder()
    .setIssuer(intermediateCert.getIssuer())
    .setThisUpdate(Instant.now())
    .setNextUpdate(Instant.now().plus(Duration.ofMinutes(5)));

  entries.forEach(crlBuilder::addRevokedCertificate);

  X509CRL crl = crlBuilder.build();

  // 4. Sign CRL with Intermediate CA private key
  crl.sign(intermediateCaPrivateKey, "SHA256withECDSA");

  // 5. Publish to MinIO
  byte[] crlPem = convertToPEM(crl);
  s3Client.putObject(
    bucket: "bifrost-crls",
    key: "v1/crl.pem",
    body: crlPem,
    metadata: {lastModified: now(), entryCount: entries.size()}
  );

  // 6. Audit log
  immuDB.append({
    event: "CRL_GENERATED",
    timestamp: now(),
    entries_count: entries.size(),
    bucket: "bifrost-crls",
    version: "v1"
  });

  return crl;
}
```

**CRL Verification (Sidecar):**
```java
boolean verifyCRL(byte[] crlPem) {
  X509CRL crl = parsePEM(crlPem);

  // 1. Verify signature
  boolean isValid = crl.verify(intermediateCaPublicKey);
  if (!isValid) {
    LOG.error("CRL signature invalid");
    return false;
  }

  // 2. Check freshness
  Instant nextUpdate = crl.getNextUpdate().toInstant();
  if (Instant.now().isAfter(nextUpdate)) {
    LOG.warn("CRL stale (nextUpdate: {})", nextUpdate);
    return false;  // Use cached CRL if available
  }

  return true;
}

boolean isCertificateRevoked(X509Certificate cert, X509CRL crl) {
  X509CRLEntry entry = crl.getRevokedCertificate(cert.getSerialNumber());
  return entry != null;
}
```

### Performance SLAs

| Metric | Target | Justification |
|:---|:---|:---|
| CRL Generation | < 5 seconds | Revoked cert count expected < 100k |
| CRL Upload to MinIO | < 10 seconds | Network latency + replication |
| Replication (Global) | < 60 seconds | Yggdrasil tolerance |
| Sidecar CRL Pull | Every 30 seconds | Trade-off: freshness vs. network load |
| CRL Size | < 1 MB | ~100k revoked certs * ~10 bytes = ~1 MB |

### Monitoring & Alerting

```
Prometheus Metrics:
  svalinn_crl_generation_duration_seconds
  svalinn_crl_entries_count
  svalinn_crl_minio_upload_duration_seconds
  svalinn_crl_replication_lag_seconds
  svalinn_crl_generation_errors_total

Alerts:
  CRL generation failures > 3 in a row
  CRL freshness > 5 minutes old
  MinIO S3 upload failures
```

## Gherkin Acceptance

```gherkin
Scenario: CRL Generation and Publication
  Given Svalinn has revoked 5 certificates in the last 30 seconds
  When CRL Worker cron job runs
  Then worker queries Vault for revoked certificates
  And builds X.509 v3 CRL with 5 entries
  And signs CRL with Intermediate CA
  And publishes CRL to MinIO s3://bifrost-crls/v1/crl.pem
  And audit log records CRL_GENERATED event
  And status is SUCCESS

Scenario: Yggdrasil Sidecar pulls and verifies CRL
  Given MinIO has published CRL with 10 entries
  When Sidecar polls for CRL updates every 30 seconds
  Then Sidecar retrieves latest CRL from MinIO
  And verifies CRL signature with Intermediate CA public key
  And validates CRL not stale (nextUpdate > now())
  And caches CRL locally
  Then subsequent mTLS handshakes use this CRL for revocation check

Scenario: Revoked certificate is rejected in TLS
  Given Certificate was revoked 2 minutes ago
  And CRL was published < 60 seconds after revocation
  When peer attempts TLS handshake with revoked certificate
  Then Sidecar retrieves certificate serial number
  And checks CRL for this serial
  And finds entry (revoked)
  And rejects TLS handshake (verification_failed)
```

---

**Próxima Story:** STORY-004 (OPA Policy Engine)
