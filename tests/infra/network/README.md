# Terratest – Network (esqueleto)

Suite inicial para exercitar os módulos Terraform `network` e `k8s_stamp`.

## Comandos
- Teste seguro (apenas validate): `go test -run TestK8sStampModuleValidate -count=1`
- Teste completo (provisiona cloud): `go test ./...` com credenciais AWS configuradas.

## Status atual
- `network_validate_test.go` apenas faz `t.Skip` até que os recursos e casos de teste sejam implementados.

## Próximos passos
- Adicionar Terratest copiando os módulos para diretório temporário e executando `terraform validate`.
- Introduzir testes condicionais para execução live (AWS) com variáveis de ambiente e teardown automático.
