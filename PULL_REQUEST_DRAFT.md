# PR Request: feat(infra): US-BIF-02 Kubernetes Stamp provisioning

## Contexto
- Adição do módulo `infra/terraform/modules/k8s_stamp` responsável por criar Stamps EKS 1.29 com node groups Spot/On-Demand, addons obrigatórios (vpc-cni, coredns, kube-proxy, aws-ebs-csi) e IRSA para EBS CSI.
- Atualização do ambiente `infra/terraform/envs/dev` para suportar o blueprint via flag `enable_k8s_stamp`, com alternância automática entre LocalStack e AWS real.
- Documentação arquitetural (`docs/architecture/Sindri/US-BIF-02-k8s-stamp.md`) descrevendo objetivo, componentes, pipeline e riscos.

## Principais mudanças
1. **Terraform**
   - Novo módulo `k8s_stamp` com SGs dedicados, IAM roles, node groups e outputs.
   - Ambiente `dev` passa a provisionar os Stamps e TGW usando as novas chaves KMS regionais com policies explícitas.
   - Providers agora alternam para AWS real quando `enable_k8s_stamp=true`.
2. **Tests**
   - Terratest `TestK8sStampModuleValidate` garante que o módulo valida em isolamento, copiando para diretório temporário.
3. **Documentação**
   - Blueprint detalhado em `docs/architecture/Sindri/US-BIF-02-k8s-stamp.md`.

## Testes
- `cd tests/infra/network && go test -run TestK8sStampModuleValidate -count=1`
- `terraform -chdir=infra/terraform/modules/k8s_stamp validate`
- `terraform -chdir=infra/terraform/envs/dev validate`

> Teste legado `TestNetworkModule` depende de AWS real e permanece fora do escopo local.

## Checklist
- [x] Código/Infra atualizados
- [x] Testes executados
- [x] Documentação atualizada

