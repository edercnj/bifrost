# Skill: Dev Setup (Minikube + Kubernetes)

Gerencia o ambiente de desenvolvimento local usando Minikube e Kustomize.

## Quando Usar

- Quando o usuario pede para iniciar/parar o ambiente Kubernetes local
- Quando precisa rebuildar e redeployar no Minikube
- Quando quer verificar o status do ambiente
- Triggers: "dev setup", "start minikube", "k8s local", "kubernetes dev", "deploy local"

## Argumentos

| Argumento | Descricao |
|-----------|-----------|
| `--start` | Inicia Minikube, builda imagem, deploya, port-forward |
| `--stop` | Para port-forwards, deleta namespace, para Minikube |
| `--status` | Mostra pods, services e health checks |
| `--build` | Rebuilda imagem e rolling restart |
| (nenhum) | Mostra usage/help |

## Passo 1 — Verificar Prerequisitos

Antes de executar, verifique se as ferramentas estao instaladas:
- java 21+
- maven 3.9+
- docker
- minikube
- kubectl

Use o Bash tool para rodar: `which java mvn docker minikube kubectl`

## Passo 2 — Executar Script

Execute o script com o argumento fornecido:

```bash
./scripts/dev-setup.sh {argumento}
```

O script gerencia todo o ciclo de vida:
- `--start`: Inicia Minikube → habilita addons → builda imagem → aplica Kustomize → aguarda pods → port-forward
- `--stop`: Para port-forwards → deleta namespace → para Minikube
- `--status`: Mostra Minikube status → pods → services → health checks
- `--build`: Rebuilda Maven + Docker → rolling restart → aguarda rollout

## Passo 3 — Reportar Status

Apos execucao, reporte:
- Se bem-sucedido: URLs de acesso (REST API, ISO 8583, Health, Swagger)
- Se falhou: mensagem de erro e sugestao de correcao

## Troubleshooting

| Problema | Causa Provavel | Solucao |
|----------|---------------|---------|
| Minikube nao inicia | Docker nao esta rodando | `docker ps` para verificar, iniciar Docker Desktop |
| Pod CrashLoopBackOff | Erro na aplicacao | `kubectl -n bifrost-simulator logs <pod>` |
| ImagePullBackOff | Imagem nao existe no Minikube | `./scripts/dev-setup.sh --build` |
| Port-forward falha | Pod nao esta ready | `kubectl -n bifrost-simulator get pods` |
| Health check FAIL | Aplicacao ainda iniciando | Aguardar 30s, tentar novamente |
| DB connection error | PostgreSQL nao esta ready | `kubectl -n bifrost-simulator logs postgresql-0` |

## Arquivos Relacionados

- `scripts/dev-setup.sh` — Script principal
- `scripts/minikube-build.sh` — Helper de build dentro do Minikube
- `k8s/overlays/dev/kustomization.yaml` — Overlay de desenvolvimento
- `k8s/base/` — Manifests base Kustomize
- `.claude/rules/23-kubernetes.md` — Regras de Kubernetes
