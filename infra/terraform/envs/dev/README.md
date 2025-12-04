# Ambiente Dev (esqueleto)

Stack mínima para conectar módulos de rede e Stamp Kubernetes em desenvolvimento.

## Como validar

```bash
terraform -chdir=infra/terraform/envs/dev validate
```

## Próximos passos

- Preencher provedores e backend remoto antes de criar recursos reais.
- Propagar variáveis de `environment`, `bounded_context`, `service_name` para os módulos.
- Adicionar `tfvars` fora do versionamento para credenciais e parâmetros sensíveis.
