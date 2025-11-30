# Arquitetura — US-BIF-01 VPC Multi-Region

## 1. Objetivo e Escopo

- Provisionar VPCs isoladas em **us-east-1** e **sa-east-1** com CIDRs não sobrepostos, subnets públicas/privadas e NAT por AZ.
- Garantir **Default Security Group deny-all** no VPC root.
- Habilitar **conectividade privada** entre as VPCs via **Transit Gateway peering**.
- Padronizar IaC em **Terraform** seguindo o `golden-template-terraform.md` (modules + envs + remote state).

Out-of-scope imediato: Crossplane CRDs para VPC (pode ser adicionado como provider alternativo em um próximo incremento).

## 2. Componentes e Contratos

- **Módulo Terraform `network`** (`infra/terraform/modules/network`)
  - **Entradas**: `cidr_block`, `public_subnets[] {az,cidr}`, `private_subnets[] {az,cidr}`, `environment`, `bounded_context`, `service_name`, `tags`.
  - **Saídas**: `vpc_id`, `public_subnet_ids`, `private_subnet_ids`, `private_route_table_ids`, `nat_gateway_ids`, `default_security_group_id`.
  - **Regras**: cria IGW, NAT por AZ, RTs públicas/privadas, `aws_default_security_group` sem ingress/egress.
- **Ambiente Terraform `envs/dev`**
  - Dois providers AWS (`us-east-1`, `sa-east-1`) e backend remoto S3+DynamoDB.
  - Instancia o módulo `network` para cada região e cria **Transit Gateways** + **peering attachment** + rotas para trafegar CIDRs remotos via TGW.
- **Tags obrigatórias**: `Project=Bifrost`, `BifrostBoundedContext`, `BifrostService`, `Environment`, `Owner` (+ tags extras via `var.tags`).

## 3. Fluxo de Provisionamento (alto nível)

1) Configurar `backend.tf` (S3+DynamoDB) e providers AWS com aliases para as duas regiões.  
2) Aplicar `module.network` em cada região com CIDRs exclusivos.  
3) Criar TGW em cada região + `aws_ec2_transit_gateway_vpc_attachment` para as subnets privadas.  
4) Criar **peering attachment** entre TGWs (`use1 -> sae1`) e aceitar no par.  
5) Propagar rotas no TGW para o CIDR remoto e adicionar rotas de VPC privadas apontando para o TGW.  
6) Validar: subnets públicas têm saída via IGW; subnets privadas saem via NAT; tráfego `10.1.0.0/16 <-> 10.2.0.0/16` flui por TGW usando IP privado.

## 4. Segurança, Resiliência e Observabilidade

- **Deny-all** no SG padrão do VPC; regras explícitas devem ser definidas por consumidores (workloads).  
- **State lock** obrigatório (S3+DynamoDB) para evitar race conditions em multi-região.  
- **Blast radius**: TGW peering + VPCs isoladas reduzem impacto de falha regional.  
- **Logs**: habilitar VPC Flow Logs e TGW Flow Logs em incremento posterior (bucket/CloudWatch central).  
- **Rotação de CIDR**: listas de subnets parametrizadas para facilitar novos Stamps e evitar sobreposição.

## 5. Riscos e Próximos Passos

- **Custos**: NAT por AZ e TGW peering têm custo fixo; ajustar número de NATs se for preciso otimizar (1 por região vs. 1 por AZ).  
- **Crossplane**: expor o módulo via XRD/Composition para o Sindri operar via Kubernetes (pendente).  
- **Compliance**: adicionar SCP/IAM boundaries e VPC Flow Logs para auditoria.  
- **Teste**: validar rotas com `aws ec2 reachability-analyzer` ou `ping` privado entre Stamps após deploy real.

## 6. Execução local / CI com LocalStack

Para rodar `terraform plan`/validações sem depender de conta AWS, usar LocalStack simulando S3+DynamoDB (state) e EC2/VPC (plan). Limitado a testes de sintaxe/plan; não substitui provisionamento real.
Referência: [ADR-BIFROST-23](../Bifrost/ADR/ADR-BIFROST-23.md).

1. Subir LocalStack com serviços mínimos:

```bash
docker run --rm -it -p 4566:4566 -e SERVICES="s3,dynamodb,ec2,iam,sts" localstack/localstack:3
awslocal s3 mb s3://bifrost-terraform-state
awslocal dynamodb create-table \
  --table-name bifrost-terraform-locks \
  --attribute-definitions AttributeName=LockID,AttributeType=S \
  --key-schema AttributeName=LockID,KeyType=HASH \
  --provisioned-throughput ReadCapacityUnits=1,WriteCapacityUnits=1
```

2. Apontar `backend.tf` e providers para `http://localhost:4566` (ver `docs/templates/golden-template-terraform.md` para snippet de backend e provider).

3. Executar `terraform init`/`plan` com credenciais de teste:

```bash
AWS_ACCESS_KEY_ID=test AWS_SECRET_ACCESS_KEY=test terraform init -upgrade
terraform plan -out=tfplan
```

Observações:

- O plan pode falhar para recursos ainda não suportados pelo LocalStack; validar no AWS real antes de qualquer rollout.
- Não usar LocalStack para cenários de conectividade real (TGW, NAT). Serve apenas para lint/sanity check de módulos.
