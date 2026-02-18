---
name: k8s-operator
description: Development of Kubernetes Operators using Go, controller-runtime, and Kubebuilder.
---

# Kubernetes Operator Development (Go)

This skill covers the creation and maintenance of Kubernetes Operators for the Bifrost platform (specifically Sindri and Brokkr).

## 1. Stack

- **Language:** Go 1.22+
- **Framework:** Operator SDK / Kubebuilder
- **Libraries:** controller-runtime, client-go

## 2. Project Structure

Standard Kubebuilder layout:

```text
├── api/v1alpha1/      # CRD Definitions (Go structs)
├── cmd/main.go        # Manager entrypoint
├── config/            # Kustomize manifests (crd, rbac, manager)
├── internal/controller/ # Reconciler logic
└── go.mod             # Dependencies
```

## 3. Workflow

### 3.1 Create API (CRD)

```bash
operator-sdk create api --group bifrost --version v1alpha1 --kind MyResource --resource --controller
```

### 3.2 Implement Reconciler

1.  **Fetch Resource:** Get the CR object from the cache.
2.  **Define Desired State:** Construct the child objects (Deployment, Service) in memory.
3.  **Compare state:** Check if actual state differs from desired.
4.  **Apply/Update:** Use `client.Patch` (Server-Side Apply) or `Update`.
5.  **Update Status:** Reflect the result in `.Status`.

### 3.3 Building

```bash
make build
make docker-build IMG=my-operator:v1
```

## 4. Best Practices

- **Idempotency:** Reconcile loops must be idempotent.
- **Level Triggered:** Don't rely on edge triggering. Always check the full state.
- **Status Subresource:** Use `.Status` to communicate with users/tools.
- **Finalizers:** Use finalizers for external cleanup (e.g. cloud resources).

## 5. Testing

- **EnvTest:** Use `sigs.k8s.io/controller-runtime/pkg/envtest` for integration tests without a real cluster.
- **Table Driven Tests:** For unit testing helper functions.
