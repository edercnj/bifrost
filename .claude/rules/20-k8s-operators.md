# Regra 20 — Desenvolvimento de Operadores Kubernetes (Go)

## Visão Geral

Esta regra se aplica EXCLUSIVAMENTE aos componentes:

- **Sindri** (Global Provisioner)
- **Brokkr** (Local Cell Manager)

Estes componentes são desenvolvidos em **Go** utilizando o padrão **Operator Pattern**.

## Stack Tecnológico

- **Linguagem:** Go 1.22+
- **Framework:** Keybular / Kubebuilder / Operator SDK
- **Core Lib:** `controller-runtime`
- **Client:** `client-go`

## Estrutura do Projeto (Standard Go Layout)

```
.
├── Makefile                # Automação de build/test/deploy
├── PROJECT                 # Configuração do Kubebuilder
├── go.mod                  # Dependências
├── main.go                 # Entrypoint (Manager init)
├── api/
│   └── v1alpha1/           # Definições de API (CRDs)
│       ├── xxx_types.go    # Structs do CRD
│       └── groupversion.go # Scheme registration
├── cmd/                    # Comandos principais
├── internal/
│   ├── controller/         # Lógica de Reconciliação (Reconciler)
│   │   └── xxx_controller.go
│   └── webhook/            # Validating/Mutating Webhooks
└── config/                 # Manifestos K8s gerados (Kustomize)
    ├── crd/
    ├── rbac/
    └── manager/
```

## Regras de Implementação

### 1. Reconcile Loop

O método `Reconcile(ctx, req)` deve ser **idempotente**.

- Sempre assuma que o loop pode rodar múltiplas vezes para o mesmo estado.
- Use `client.Patch` ou `Server-Side Apply` preferencialmente a `Update` para evitar conflitos de versão.

### 2. Status Subresource

- Use o sub-recurso `.Status` para reportar o estado atual.
- Nunca use `.Spec` para guardar estado observado.
- Utilize `Conditions` (padrão `metav1.Condition`) para reportar saúde/progresso (ex: `Ready`, `Provisioning`, `Failed`).

### 3. Finalizers

- Use Finalizers para limpeza de recursos externos (ex: deletar bucket S3 ao deletar o CR).
- O padrão é checar `!obj.DeletionTimestamp.IsZero()` no início do Reconcile.

### 4. Logging

- Use `logr` (estruturado).
- `log.Info` para mudanças de estado (ex: "Reconciling Stamp", "Resource created").
- `log.Error` para falhas que requerem requeuing.

### 5. Testes

- **Unitários:** Testar lógica de negócio isolada.
- **Integração (EnvTest):** Usar `controller-runtime/pkg/envtest` para subir um API Server local e testar o controller real contra etcd real.
- **E2E (KUTTL/Chainsaw):** Testes em cluster real.

## Padrões de Código (Go)

- Seguir **Effective Go**.
- `err != nil` handling explícito.
- Context propagation (`ctx`) em todas as chamadas I/O.
