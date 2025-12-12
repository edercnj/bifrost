# ADR-YGGDRASIL-23: Internal CDN (Nginx) para Topologia

## Status

Aceito

## Contexto

O ecossistema Bifrost projeta uma escala de **3 milhões de Pods** (Sidecars) ativos. O padrão arquitetural exige que cada Sidecar consulte a topologia (Topology Store) periodicamente para rotear requisições.

Se cada Sidecar fizer polling a cada 30 segundos:

- `3.000.000 / 30s` = **100.000 requests/segundo (RPS)** constantes.
- Um serviço Go com Banco de Dados (YugabyteDB) exigiria recursos computacionais massivos para servir a mesma resposta JSON estática 100k vezes por segundo.

## Decisão

Introduzir uma camada de **Internal CDN (Content Delivery Network)** baseada em **Nginx** na frente do serviço de topologia (`yggdrasil-topology`).

### Estratégia de Caching

1.  **Cache Transparente:** O Sidecar não sabe que existe Nginx. Ele aponta para o Service Kubernetes.
2.  **Protocolo HTTP Standard:** Utilizamos RFC 7234.
    - O serviço emite: `Cache-Control: public, max-age=600` (10 minutos).
    - O serviço emite: `ETag: "v1023"` (Versão da Topologia).
3.  **Reverse Proxy Cache:**
    - O Nginx intercepta o request.
    - Se o cache local (memória/disco) for válido, retorna `200 OK` (ou `304`) imediatamente.
    - **Collapse Forwarding:** Se 1000 requests chegarem simultaneamente para um cache expirado, o Nginx faz **apenas 1 request** ao Backend (Go), atualiza o cache e serve os 1000 clientes.

## Consequências

### Positivas

- **Proteção do Backend:** O tráfego no serviço Go cai de 100k RPS para < 5 RPS (apenas refreshs de cache).
- **Latência:** Respostas servidas da memória do Nginx em < 1ms.
- **Custo:** Redução drástica de CPU/Memória no Control Plane.

### Negativas

- **Complexidade:** Adiciona um container extra (Nginx) no Pod do Topology Service ou um Deployment separado de Gateway.
- **Stale Data:** A topologia pode ficar "velha" por até 10 minutos (configurável). Isso é aceitável pois a topologia muda raramente (semanalmente/mensalmente).

## Implementação Ténica (Reference)

```nginx
proxy_cache_path /var/cache/nginx levels=1:2 keys_zone=topology_cache:10m max_size=1g inactive=60m use_temp_path=off;

server {
    location /topology/ {
        proxy_cache topology_cache;
        proxy_cache_lock on; # Collapse Forwarding
        proxy_cache_valid 200 302 10m;
        proxy_cache_use_stale error timeout updating http_500;
        add_header X-Cache-Status $upstream_cache_status;

        proxy_pass http://topology-service:8080;
    }
}
```
