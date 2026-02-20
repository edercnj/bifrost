# Plano do Ambiente de Dev com LocalStack Free

Este documento descreve o ambiente local para desenvolvimento do ecossistema Bifrost usando LocalStack Free, Kubernetes local e containers auxiliares.

## Objetivo

Simular o máximo possível do ambiente produtivo, mantendo:

- Kubernetes como Stamp local
- Serviços AWS básicos via LocalStack Free
- Bancos e mensageria via containers locais

## Topologia

Serviços levantados:

- K3D cluster: `bifrost-stamp-dev`

- LocalStack Free: S3, DynamoDB, SQS, SNS, Lambda, API Gateway, STS, IAM
- YugabyteDB
- RabbitMQ
- Dragonfly (Redis)
- MinIO

## Configuração AWS para dev

```bash
AWS_ACCESS_KEY_ID=test
AWS_SECRET_ACCESS_KEY=test
AWS_REGION=us-east-1
AWS_ENDPOINT=http://localstack:4566
```

## Fluxo para testes

1. Subir ambiente com `dev-env.sh up`
2. Instalar charts no cluster k3d
3. Criar recursos AWS via LocalStack
4. Executar testes de integração ponta-a-ponta

## Limitações

- Não simula EKS real, RDS real, MSK real
- Não há HA ou latência real de multi-AZ
