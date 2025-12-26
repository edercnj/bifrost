# História de Usuário: Bootstrap do Ambiente (Local & CI)

**ID:** US-BIF-00
**TYPE:** Feature
**Epic:** Foundation & Networking
**Componente:** `Developer Experience (DevEx)`

---

## Descrição

Como **Desenvolvedor Bifrost**,
Eu quero **um comando único para subir todo o ambiente de desenvolvimento (Infra + K8s)**,
Para que **eu possa iniciar meu trabalho imediatamente sem configurar manualmente dezenas de serviços**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Cold Start (Ambiente Limpo)

**Dado** que não tenho nada rodando (Docker limpo)
**Quando** executo `./dev-env.sh up`
**Então** o script deve:

1. Criar a rede Docker `bifrost-dev-net`
2. Subir containers de suporte (LocalStack, YugabyteDB, MinIO, RabbitMQ, Dragonfly)
3. Provisionar um cluster Kubernetes (Kind/K3d) conectado a essa rede
4. Aplicar os CRDs base e Namespaces
   **E** ao final, o comando `kubectl get nodes` deve retornar `Ready`

### Cenário: Observabilidade

**Dado** que o script é executado
**Quando** ocorre uma falha ou sucesso
**Então** logs detalhados de cada etapa devem ser exibidos no console
**E** erros devem ser reportados com clareza para debug

### Cenário: Validação de Deploy Localia

**Dado** que o ambiente já está rodando
**Quando** executo `./dev-env.sh up` novamente
**Então** o script deve detectar que os containers/cluster já existem
**E** não deve falhar ou duplicar recursos

### Cenário 3: Hard Reset (Nuke)

**Dado** que meu ambiente está instável ou corrompido
**Quando** executo `./dev-env.sh destroy` (ou script equivalente)
**Então** toda a infraestrutura (Containers, Volumes, Cluster K8s, Redes) deve ser removida
**E** meu ambiente deve voltar ao estado limpo

---

## Requisitos Técnicos

1.  **Ferramentas:** Docker, K3d (ou Kind), LocalStack.
2.  **Performance:** O setup completo deve levar < 5 minutos em um MacBook M1/M2/M3.
3.  **Isolamento:** O ambiente não deve conflitar com outros projetos (usar portas mapeadas ou aleatórias se possível, mas portas fixas são aceitáveis para Dev).

---

## Dependências

- Docker Desktop ou OrbStack instalado.
- CLI tools: `kubectl`, `helm`, `k3d`.

## Referências

- [Bifrost.md] Seção 2.3 - Estratégia de Computação
- `dev-environment/dev-env.sh`
