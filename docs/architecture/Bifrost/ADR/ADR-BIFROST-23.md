# ADR-BIFROST-23: LocalStack como Padrão de Ambiente Local/CI para AWS Mock

## Status

Accepted

## Contexto

Workflows locais e de CI precisam validar módulos Terraform e integrações AWS-like (S3 state, locks DynamoDB, validações básicas de VPC/EC2) sem depender de contas/cloud reais. A ausência de um mock consistente causa flakiness, bloqueio de contribuição e risco de uso indevido de recursos pagos ou com dados sensíveis.

## Decisão

Adotar **LocalStack** como implementação padrão para simular APIs AWS em ambientes **dev/CI**.

- Escopo suportado: S3 (state), DynamoDB (lock), STS/ IAM básicos e chamadas EC2/VPC suficientes para `terraform plan`/lint.  
- Configuração padrão: endpoint `http://localhost:4566`, credenciais fixas `AWS_ACCESS_KEY_ID=test` / `AWS_SECRET_ACCESS_KEY=test`, `force_path_style=true` para S3, `skip_credentials_validation=true`.  
- Imagens/release: `localstack/localstack:3` (pin mínimo).  
- Provisionamento base obrigatório: criar bucket de state `bifrost-terraform-state` e tabela `bifrost-terraform-locks`.  
- Não substitui ambientes **staging/prod** nem testes que dependam de features não suportadas (ex.: TGW, NAT, quotas reais).

## Consequências

### Positivas
- Reduz dependência de contas AWS para desenvolvimento e CI, acelerando `terraform init/plan` e lint.
- Padroniza configuração local, diminuindo inconsistências de ambiente.
- Evita custos acidentais e risco de uso de credenciais reais em pipelines.

### Negativas
- Cobertura parcial de APIs: `terraform plan` pode divergir do provider real para serviços não suportados ou incompletos.
- Risco de confiança excessiva: exige validação em conta real antes de qualquer rollout.

## Referências

- [docs/templates/golden-template-terraform.md](../../templates/golden-template-terraform.md)
- [docs/architecture/Sindri/US-BIF-01-vpc-provisioning.md](../Sindri/US-BIF-01-vpc-provisioning.md)
