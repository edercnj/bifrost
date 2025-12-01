# Network Module (esqueleto)

Módulo placeholder para rede básica do Bifrost. Expanda com VPC, sub-redes, tabelas de rota, gateways e políticas de segurança.

## Variáveis
- `environment` (string, default `dev`)
- `bounded_context` (string, default `bifrost`)
- `service_name` (string, default `network`)

## Saídas
- `module_ready`: bool marcador para pipelines até que recursos reais sejam definidos.

## Próximos passos
- Adicionar recursos de rede conforme ADRs de infraestrutura.
- Taggear todos os recursos com `environment`, `bounded_context`, `service_name`.
