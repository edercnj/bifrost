# Guia de Desenvolvimento Local

Objetivo: padronizar o ambiente local para contribuir com o Bifrost, usando mocks de nuvem e serviços mínimos.

## Requisitos
- Go 1.22+
- Python 3 (para utilitários/servidor estático)
- Docker + Docker Compose
- Terraform 1.6+
- kubectl (opcional) e KinD/K3d para testes de manifests

## Stack local (Docker Compose)
Arquivo: `infra/local/docker-compose.yml`

Serviços incluídos:
- LocalStack (S3/STS/Dynamo mocks).
- MinIO (S3 compatível, útil para artefatos/topology maps).
- RabbitMQ (mensageria).
- Keycloak (IdP dev-mode).
- YugabyteDB (YSQL/YCQL + UI) para simular o data plane.

Como subir:
```bash
docker compose -f infra/local/docker-compose.yml up -d
```

Como derrubar (limpando volumes):
```bash
docker compose -f infra/local/docker-compose.yml down -v
```

Portas padrão:
- LocalStack: 4566
- MinIO API: 9000 / Console: 9001 (user/password: minioadmin/minioadmin)
- RabbitMQ: 5672 (AMQP) / 15672 (console, guest/guest)
- Keycloak: 8080 (admin: admin / password: admin)
- YugabyteDB: 5433 (YSQL), 9042 (YCQL), 15433 (UI)

Credenciais iniciais:
- Keycloak: `admin` / `admin` (realm/master). Ajuste após o primeiro login.
- MinIO: `minioadmin` / `minioadmin`.
- RabbitMQ: `guest` / `guest`.
- YugabyteDB: sem auth por padrão (modo dev).

## Cluster Kubernetes local (k3d)
Use k3d (ou KinD) para testar manifests/Operators de Brokkr/Sindri/Yggdrasil Sidecar.

Instalação (macOS, Homebrew):
```bash
brew install k3d
```

Criar cluster (exemplo):
```bash
k3d cluster create bifrost \
  --servers 1 --agents 2 \
  --kubeconfig-switch-context \
  --wait
kubectl config current-context    # deve apontar para k3d-bifrost
kubectl get nodes -o wide         # valida nodes prontos
```

Remover:
```bash
k3d cluster delete bifrost
```

## Fluxo local recomendado
1) Suba o compose: `docker compose -f infra/local/docker-compose.yml up -d`.
2) Landing page: `cd src/bifrost-landing && python3 -m http.server 8000` e abra `http://localhost:8000`.
3) Terraform validate (sem provisionar cloud): `terraform -chdir=infra/terraform/envs/dev validate`.
4) Tests Go (placeholder): `cd tests/infra/network && go test -run TestK8sStampModuleValidate -count=1`.
5) Suba o cluster k3d (`k3d cluster create ...`) para testar manifests/Operators localmente; use `kubectl config current-context` para validar.

## Configuração de endpoints em dev/local
- Endpoints de S3: usar MinIO (`http://localhost:9000`) ou LocalStack (`http://localhost:4566`); configurar credenciais via variáveis de ambiente e desabilitar TLS se necessário.
- Mensageria: RabbitMQ em `amqp://guest:guest@localhost:5672/`.
- Evite hardcode: prefira variáveis de ambiente ou arquivos `.env.local` (não versionar).

## Boas práticas
- Limpe volumes (`docker compose ... down -v`) se os mocks ficarem inconsistentes.
- Use dados sintéticos; nunca copie dumps reais para o ambiente local.
- Formate Terraform (`terraform fmt -recursive`) e `gofmt` antes de abrir PR.
- Siga as tags padrão em scripts de provisionamento: `environment`, `bounded_context`, `service_name`.
