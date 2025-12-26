# História de Usuário: Hot Reload de Configuração

**ID:** US-YGG-10
**TYPE:** Feature
**Epic:** Operations & DevExp
**Componente:** `yggdrasil-sidecar`

---

## Descrição

Como **SRE**,
Eu quero **alterar timeouts e circuit breakers sem reiniciar a aplicação**,
Para que **eu possa reagir a incidentes sem causar downtime**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Detecção de Mudança

**Dado** que altero o ConfigMap `yggdrasil-config`
**Quando** o K8s atualiza o volume montado
**Então** o sidecar deve detectar a mudança (fsnotify) e recarregar a configuração em memória

### Cenário 2: Aplicação Gradual

**Dado** novas conexões
**Então** elas devem usar os novos timeouts
**Mas** conexões antigas em voo devem terminar graciosamente

### Cenário: Observabilidade

**Dado** que a configuração muda
**Então** logs devem confirmar o reload
**E** métricas de "config_reload_success" devem ser atualizadas

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Lib:** Viper ou fsnotify.
2.  **Métrica:** `yggdrasil_config_reload_success_total`.

---

## Dependências

- Nenhuma.

## Referências

- [Yggdrasil.md] Seção 6 - Operação
