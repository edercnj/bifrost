# PR Request: feat(infra): US-BIF-01 VPC Multi-Region Provisioning & LocalStack Setup

**Contexto**
Implementação da infraestrutura base para a user story **US-BIF-01**, focada no provisionamento de VPCs isoladas em duas regiões (`us-east-1` e `sa-east-1`) com conectividade privada via Transit Gateway Peering. Esta PR também inclui a adaptação necessária para executar a stack em ambiente de simulação local (**LocalStack**) e uma suíte de testes automatizados com **Terratest**.

**O que foi feito**
- **Network Module (`infra/terraform/modules/network`)**: Criação de um módulo reutilizável que provisiona:
  - VPC com CIDR dedicado.
  - Subnets Públicas (IGW) e Privadas (NAT Gateway por AZ).
  - Tabelas de Rotas e Associações.
  - Default Security Group com regras "Deny All" (prática de segurança).
- **Dev Environment (`infra/terraform/envs/dev`)**:
  - Instanciação do módulo de rede para `us-east-1` e `sa-east-1`.
  - Setup de **Transit Gateway (TGW)** em ambas as regiões.
  - Configuração de **TGW Peering** para habilitar tráfego entre `10.1.0.0/16` e `10.2.0.0/16`.
  - **Refatoração**: Separação do `backend.tf` para conformidade com padrões.
- **Adaptação LocalStack**:
  - Configuração dos providers AWS para apontar para `localhost:4566`.
  - Desabilitação de validação de credenciais e metadados para simulação local.
  - Alteração temporária do Backend Terraform para `local` para garantir estabilidade na simulação.
- **Testes Automatizados (Terratest)**:
  - Adicionado `tests/infra/network/vpc_test.go` para validação programática da criação da VPC e Subnets.

**Impacto em APIs**
- Nenhum. Alteração puramente de infraestrutura.

**Impacto em banco de dados**
- Nenhum.

**Testes realizados**
- `terraform fmt -recursive`: Verificação de formatação de código.
- `terraform validate`: Validação de sintaxe e configuração.
- `terraform plan`: Plano de execução verificado contra o **LocalStack** (criação de 44 recursos com sucesso).
- `terraform apply`: Aplicação bem-sucedida em ambiente **LocalStack** (44 recursos criados).
- `go test`: Testes unitários de infraestrutura adicionados (pendente de execução em ambiente com Go instalado).

**Observabilidade**
- Não aplicável para esta camada inicial de provisionamento (Flow Logs serão adicionados em tarefas futuras).

**Riscos / pontos de atenção**
- **Backend Local**: O `backend.tf` está configurado como `local` para evitar instabilidade com emulação S3 no LocalStack. Deve ser revertido para S3/DynamoDB antes de deploy em ambiente real AWS.
- **Credenciais Fake**: O provider está configurado para pular validação de credenciais (`skip_credentials_validation = true`), adequado apenas para desenvolvimento/simulação.

**Issues/tickets relacionados**
- `US-BIF-01`
