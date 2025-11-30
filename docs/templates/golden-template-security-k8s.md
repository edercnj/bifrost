# 🟥 Bifrost — Golden Template Security (Kubernetes & Aplicação)

Padrão de segurança para serviços Bifrost em Kubernetes.

---

## 1. Objetivo

Garantir que todos os serviços:

- rodem como **non-root**;
- tenham **mínimos privilégios** (RBAC, NetworkPolicy);
- tratem **secrets corretamente**;
- reduzam superfície de ataque.

---

## 2. Pod & Container SecurityContext

### 2.1. Pod SecurityContext (Deployment)

```yaml
spec:
  template:
    spec:
      securityContext:
        runAsNonRoot: true
        runAsUser: 1000
        runAsGroup: 1000
        fsGroup: 1000
```

### 2.2. Container SecurityContext

```yaml
containers:
  - name: api
    securityContext:
      allowPrivilegeEscalation: false
      readOnlyRootFilesystem: true
      capabilities:
        drop: ["ALL"]
```

Regra: todo serviço Bifrost deve seguir esse padrão, exceto casos muito específicos e justificados.

---

## 3. NetworkPolicy

Padrão: default-deny com regras específicas.

- Bloquear todo tráfego entre namespaces por padrão.
- Permitir:
  - ingress a partir do Ingress/Gateway/APIGW autorizado.
  - egress apenas para:
    - DB (Yugabyte, etc.)
    - broker (Rabbit/Kafka)
    - observabilidade (OTel Collector)
    - serviços explícitos.

---

## 4. Secrets

Regra:

- Nenhum secret é definido diretamente em manifest estático com valores sensíveis.
- Usar external-secrets ou provider equivalente:

Exemplo (simplificado):

```yaml
apiVersion: external-secrets.io/v1beta1
kind: ExternalSecret
metadata:
  name: bifrost-payment-secrets
spec:
  refreshInterval: 1h
  secretStoreRef:
    name: bifrost-secret-store
    kind: ClusterSecretStore
  target:
    name: bifrost-payment-secrets
  data:
    - secretKey: DB_DSN
      remoteRef:
        key: bifrost/payments/db_dsn
```

---

## 5. RBAC

- `ServiceAccount` específico por serviço/namespace.
- Names de roles e rolebindings:

```text
bifrost-<bounded-context>-<service>-role
bifrost-<bounded-context>-<service>-rolebinding
```

- Conceder apenas os verbs necessários (`get`, `list`, `watch`, etc.).
- Preferir `Role` por namespace em vez de `ClusterRole`, exceto quando realmente necessário.

---

## 6. Segurança em Aplicação

- Nunca logar:
  - PAN, CVV, senhas, tokens, chaves.
- Criptografar dados sensíveis em repouso (seguindo padrões de arquitetura).
- Validar todas entradas de API:
  - campos obrigatórios,
  - formatos,
  - limites de tamanho.

---

## 7. Checklist para IA (Segurança)

Ao gerar manifestos ou código:

1. Sempre incluir `securityContext` com `runAsNonRoot`, `readOnlyRootFilesystem`, `drop: ["ALL"]`.
2. Sempre sugerir NetworkPolicy com abordagem default-deny + allow explícito.
3. Nunca incluir secrets em texto plano.
4. Sugerir uso de External Secrets / Secret Manager.
5. Garantir que logs não incluam dados sensíveis.
