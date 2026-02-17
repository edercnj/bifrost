# MIM-000 / STORY-004: Controller ETL (Python Mandate Ingestion)

**Epic:** MIM-000 — Fundação Mimir
**Status:** Draft
**Priority:** P1
**Blocked By:** STORY-001, STORY-003
**Author:** Bifrost Payments Team

---

## Objetivo

Implementar **mimir-controller**, um worker Python 3.12 que **ingere mandates** de bandeiras (Visa, Mastercard, Elo) via SFTP/API e aplica mudanças ao banco de dados com:
- **Validação HMAC-SHA256** (RULE-MIM-03)
- **Parsing de múltiplos formatos** (CSV, XML, JSON)
- **Atomic transactions** (tudo-ou-nada)
- **Auditoria completa** (logs em `mandate_audit`)

**RULE-MIM-04:** Todos os packages assinados por Svalinn PKI

---

## Contexto

Card Schemes (Visa, Mastercard, Elo) emitem **mandates** periodicamente:
- Novas AIDs (produto novo)
- CAPK rotations (chaves atualizadas)
- BIN updates (cambio de issuer)
- Configuration changes (TAC, Floor Limit)

Mandates chegam como arquivos ZIP/CSV via SFTP ou API, sempre assinados. O mimir-controller:
1. **Download** do SFTP ou webhook
2. **Unzip** e parse (CSV, XML, JSON)
3. **Validar HMAC** contra certificado Svalinn
4. **Transform** para schema interno
5. **Apply** atomicamente (transação no Postgres)
6. **Audit log** cada mudança

---

## Especificação

### 1. Architecture

```mermaid
graph LR
    Visa["Visa SFTP<br/>(mandates/)"]
    MC["Mastercard API<br/>(webhook)"]
    Elo["Elo SFTP"]

    Visa -->|SFTP download| Controller["mimir-controller<br/>(Python)"]
    MC -->|HTTP POST| Controller
    Elo -->|SFTP download| Controller

    Controller -->|Validate HMAC| Svalinn["Svalinn PKI<br/>(cert chain)"]
    Controller -->|Parse| Parser["Mandate Parser<br/>(CSV, XML, JSON)"]
    Parser -->|Transform| Transform["Domain Mapper<br/>(→ EmvAid, CapkCert)"]
    Transform -->|Atomic TX| DB["YugabyteDB<br/>(simulator schema)"]

    DB -->|Audit| Audit["mandate_audit<br/>table"]

    style Controller fill:#F5A623,color:#000
    style Svalinn fill:#4A90E2,color:#fff
    style DB fill:#7ED321,color:#000
```

### 2. Configuration (Python)

**File: `mimir_controller/config.py`**

```python
from dataclasses import dataclass
from enum import Enum

class SchemeType(Enum):
    VISA = "VISA"
    MASTERCARD = "MASTERCARD"
    ELO = "ELO"
    AMEX = "AMEX"

@dataclass
class SchemeSftpConfig:
    """Config para download SFTP de mandates"""
    scheme: SchemeType
    host: str
    port: int
    username: str
    password: str  # Or private_key_path
    remote_path: str  # "/mandates/2026-02/"
    polling_interval_hours: int = 24

@dataclass
class SchemeWebhookConfig:
    """Config para recebimento via webhook"""
    scheme: SchemeType
    webhook_path: str  # "/webhooks/visa"
    api_key: str  # Shared secret para validação

@dataclass
class MimirControllerConfig:
    schemes: dict[SchemeType, SchemeSftpConfig]
    db_url: str  # "postgresql://user:pass@host/db"
    svalinn_cert_path: str  # Path local para Svalinn cert chain
    svalinn_cert_url: str  # URL para refresh automático
    hmac_algorithm: str = "sha256"
    max_retry: int = 3
    retry_backoff_minutes: int = 5
```

### 3. ETL Pipeline (Python Classes)

**File: `mimir_controller/mandate_processor.py`**

```python
from abc import ABC, abstractmethod
import hashlib
import hmac
from datetime import datetime
from typing import List, Dict, Any

class MandateSource(ABC):
    """Abstract base for mandate sources (SFTP, webhook, API)"""

    @abstractmethod
    async def fetch(self) -> List[bytes]:
        """Fetch mandate files"""
        pass

class SftpMandateSource(MandateSource):
    """Fetch mandates via SFTP"""

    async def fetch(self) -> List[bytes]:
        # Connect to SFTP, download *.zip files
        pass

class WebhookMandateSource(MandateSource):
    """Receive mandates via HTTP webhook"""

    async def fetch(self) -> List[bytes]:
        # Validate signature, return payload
        pass

class MandateValidator:
    """Validate mandate signature & format"""

    def validate_hmac(self, payload: bytes, signature_hex: str, svalinn_cert: str) -> bool:
        """
        RULE-MIM-03: Verify HMAC-SHA256 signature
        Never use MD5
        """
        try:
            cert = self._load_cert(svalinn_cert)
            expected_sig = hmac.new(
                cert.public_key().encode(),
                payload,
                hashlib.sha256
            ).hexdigest()
            return hmac.compare_digest(expected_sig, signature_hex)
        except Exception as e:
            logger.error(f"HMAC validation failed: {e}")
            return False

    def parse_manifest(self, manifest_json: dict) -> dict:
        """Parse mandate manifest"""
        return {
            "source": manifest_json["source"],
            "mandate_id": manifest_json["mandate_id"],
            "mandate_type": manifest_json["type"],
            "effective_date": datetime.fromisoformat(manifest_json["effective_at"]),
            "payload": manifest_json["payload"]  # CSV, XML, JSON
        }

class MandateTransformer:
    """Transform mandate data to domain model"""

    def transform_aid_mandate(self, payload: Dict[str, Any]) -> EmvAid:
        """CSV/JSON → EmvAid"""
        return EmvAid(
            rid=payload["rid"],
            pix=payload["pix"],
            name=payload["name"],
            card_scheme=payload["scheme"],
            kernel_id=payload["kernel"],
            floor_limit_cents=payload["floor_limit"],
            tac_denial=payload["tac_denial"],
            tac_online=payload["tac_online"],
            tac_default=payload["tac_default"]
        )

    def transform_capk_mandate(self, payload: Dict[str, Any]) -> CapkCertificate:
        """CSV/JSON → CapkCertificate"""
        return CapkCertificate(
            rid=payload["rid"],
            ca_public_key_index=payload["ca_index"],
            hsm_key_id=f"svalinn://{payload['key_id']}",
            certificate_pem=payload["pem"],
            expiry_date=datetime.fromisoformat(payload["expiry"]),
            lifecycle_stage="CANARY"
        )

class MandateApplier:
    """Apply mandates to database atomically"""

    async def apply_mandate(self, mandate: Mandate, db_session) -> MandateAudit:
        """
        Atomic application:
        BEGIN;
            INSERT/UPDATE EmvAid or CapkCertificate
            INSERT MandateAudit (status=APPLIED)
        COMMIT;
        """
        try:
            async with db_session.begin():
                audit_entry = MandateAudit(
                    source=mandate.source,
                    mandate_id=mandate.mandate_id,
                    status="VALIDATING"
                )

                # Apply changes based on mandate type
                if mandate.mandate_type == "AID_ADDITION":
                    db_session.add(mandate.transformed_aid)
                elif mandate.mandate_type == "CAPK_UPDATE":
                    db_session.add(mandate.transformed_capk)

                audit_entry.status = "APPLIED"
                audit_entry.applied_date = datetime.utcnow()
                db_session.add(audit_entry)

                logger.info(f"Mandate {mandate.mandate_id} applied successfully")
                return audit_entry
        except Exception as e:
            logger.error(f"Failed to apply mandate: {e}")
            audit_entry.status = "QUARANTINED"
            audit_entry.quarantine_reason = str(e)
            db_session.add(audit_entry)
            raise

class MandateProcessor:
    """Orchestrate mandate ingestion pipeline"""

    async def process_all(self):
        source = SftpMandateSource(self.config)
        files = await source.fetch()

        for file_bytes in files:
            try:
                await self._process_one(file_bytes)
            except Exception as e:
                logger.error(f"Failed to process mandate: {e}")

    async def _process_one(self, file_bytes: bytes):
        # 1. Extract ZIP
        # 2. Validate HMAC
        # 3. Parse manifest
        # 4. Transform to domain
        # 5. Apply atomically
        # 6. Log audit entry
        pass
```

### 4. Database Integration

**Flyway Migration: `V4__mandate_audit_indexes.sql`**

```sql
CREATE INDEX idx_mandate_quarantined
    ON simulator.mandate_audit (status)
    WHERE status = 'QUARANTINED';

CREATE INDEX idx_mandate_applied_by_date
    ON simulator.mandate_audit (applied_date DESC)
    WHERE status = 'APPLIED';
```

### 5. Kubernetes Deployment

**File: `k8s/base/mimir/controller-deployment.yaml`**

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: mimir-controller
spec:
  replicas: 2  # High availability
  template:
    spec:
      serviceAccountName: mimir-controller
      containers:
      - name: controller
        image: bifrost/mimir-controller:v3.0.0
        imagePullPolicy: IfNotPresent
        resources:
          requests:
            memory: "512Mi"
            cpu: "500m"
          limits:
            memory: "2Gi"
            cpu: "2000m"
        env:
        - name: DB_URL
          valueFrom:
            secretKeyRef:
              name: mimir-db
              key: url
        - name: SVALINN_CERT_URL
          value: "https://svalinn.bifrost.io/certs/mimir"
        volumeMounts:
        - name: sftp-keys
          mountPath: /var/secrets/sftp
          readOnly: true
      volumes:
      - name: sftp-keys
        secret:
          secretName: sftp-credentials
          defaultMode: 0400
```

---

## Critérios de Aceitação (Gherkin)

```gherkin
Feature: Mandate Ingestion & Validation

  Scenario: Validar HMAC-SHA256 (RULE-MIM-03)
    Given mandate ZIP com HMAC válido assinado por Svalinn
    When controller valida hmac_sha256
    Then validação passa
    And mandate é processado

  Scenario: Rejeitar HMAC inválido
    Given mandate com HMAC corrompido
    When controller tenta aplicar
    Then validação falha
    And mandate_audit.status = "QUARANTINED"
    And quarantine_reason = "HMAC validation failed"

  Scenario: Aplicar AID mandate atomicamente
    Given mandate com 5 novas AIDs
    When controller aplica no banco
    Then:
      | Todas 5 AIDs inseridas |
      | OU nenhuma inserida (transação) |
      | mandate_audit.status = "APPLIED" |
      | applied_date é registrado |

  Scenario: Retry com exponential backoff
    Given DB indisponível por 30 segundos
    When controller tenta aplicar
    Then:
      | 1º retry após 5 min |
      | 2º retry após 10 min |
      | 3º retry após 20 min |
    And se todos falham, quarantine

  Scenario: Suportar múltiplos formatos
    Given 3 mandates (CSV, XML, JSON)
    When controller processa
    Then todos 3 são parseados corretamente
    And transformados para schema comum

  Scenario: Log auditoria completa
    Given mandate aplicado com sucesso
    Then simulator.mandate_audit contém:
      | source | VISA |
      | status | APPLIED |
      | hmac_valid | true |
      | applied_date | IS NOT NULL |
      | correlation_id | (tracing) |
```

---

## Sub-tarefas

- [ ] **TASK-001:** Setup Python project (Poetry/pip, dev dependencies)
- [ ] **TASK-002:** Implementar SftpMandateSource (pysftp)
- [ ] **TASK-003:** Implementar WebhookMandateSource (aiohttp)
- [ ] **TASK-004:** Implementar MandateValidator (HMAC-SHA256, RULE-MIM-03)
- [ ] **TASK-005:** Implementar CSV/XML/JSON parsers
- [ ] **TASK-006:** Implementar MandateTransformer (→ EmvAid, CapkCert)
- [ ] **TASK-007:** Implementar MandateApplier (atomic PostgreSQL transactions)
- [ ] **TASK-008:** Integração com SQLAlchemy ORM
- [ ] **TASK-009:** Retry logic com exponential backoff
- [ ] **TASK-010:** OpenTelemetry logging (correlation_id, tracing)
- [ ] **TASK-011:** Kubernetes deployment manifest
- [ ] **TASK-012:** Testes (mocking SFTP, HMAC validation)
- [ ] **TASK-013:** Documentação (setup, local dev)

---

## Justificativa Python (ADR-008)

O Mimir Controller é escrito em **Python 3.12** (exceção ao padrão Java) porque:

1. **Data Science Ecosystem:**
   - Pandas para manipulação CSV/XML em larga escala
   - Polars para performance em volumes gigantescos (10M BINs)
   - NumPy para validação de dados

2. **Async I/O:**
   - asyncio para download paralelo de múltiplos SFTP
   - aiohttp para webhooks
   - Evita blocking em operações I/O

3. **Ease of Maintenance:**
   - Scripts Python menores que Java para tarefas de ETL
   - Menos boilerplate (sem annotations, builders)
   - Melhor readability para lógica de parse

4. **Community Standards:**
   - Apache Airflow (para scheduler se necessário)
   - Great Expectations (para validação de dados)
   - DBT (para transformações complexas no futuro)

---

## Métricas

| Métrica | Tipo | Descrição |
|---------|------|-----------|
| `mimir.mandate.ingested.total` | Counter | Total mandates ingestados |
| `mimir.mandate.applied.total` | Counter | Mandates applied com sucesso |
| `mimir.mandate.quarantined.total` | Counter | Mandates quarantined (erro) |
| `mimir.mandate.process.duration` | Histogram | Tempo de processamento end-to-end |

---

## Referências

- [STORY-001 (EMV Tables)](./STORY-001.md)
- [STORY-005 (CAPK Security)](./STORY-005.md)
- [MIM-000 Epic](./MIM-000.md)
- Python asyncio: https://docs.python.org/3/library/asyncio.html
- SQLAlchemy async: https://docs.sqlalchemy.org/20/orm/extensions/asyncio.html
