# Matriz de Compatibilidade Bifrost

## Versões Suportadas

| Componente     | Versão Atual | Versão Mínima Suportada | EOL  | Notas                             |
| -------------- | ------------ | ----------------------- | ---- | --------------------------------- |
| **Java**       | 21 (LTS)     | 21                      | 2028 | Obrigatório para Virtual Threads. |
| **Quarkus**    | 3.15+        | 3.10                    | -    |                                   |
| **Go**         | 1.22         | 1.21                    | -    | Apenas para Operators.            |
| **PostgreSQL** | 16           | 14                      | -    |                                   |
| **Redis**      | 7.2          | 6.2                     | -    |                                   |
| **RabbitMQ**   | 3.13         | 3.11                    | -    | Quorum Queues obrigatórias.       |

## Protocolo ISO 8583

| Versão ISO | Suporte | Parser Lib | Notas                                  |
| ---------- | ------- | ---------- | -------------------------------------- |
| 1987       | ✅ Full | `b8583`    | Padrão legado (maioria dos acquirers). |
| 1993       | ✅ Full | `b8583`    | Pouco uso.                             |
| 2003       | ❌ Não  | -          | Não planejado.                         |
| 2021       | ⚠️ Beta | `b8583`    | JSON-based encoding em análise.        |

## Plataforma (Infra)

| Recurso       | Padrão           | Alternativa                   |
| ------------- | ---------------- | ----------------------------- |
| Orchestration | Kubernetes 1.29+ | OpenShift 4.14+               |
| Service Mesh  | Linkerd          | Istio (se cliente exigir)     |
| Ingress       | NGINX            | Traefik                       |
| Secrets       | Vault            | AWS Secrets Manager (via CSI) |

## Client SDK (Muninn)

| OS      | Arch  | Status                           |
| ------- | ----- | -------------------------------- |
| Linux   | amd64 | ✅ Stable                        |
| Linux   | arm64 | ✅ Stable                        |
| Windows | amd64 | ⚠️ Experimental                  |
| Android | arm64 | ❌ Não Suportado (usar API REST) |
