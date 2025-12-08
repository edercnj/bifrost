# História de Usuário: Ingress e Service Mesh

**ID:** US-BIF-03
**TYPE:** Feature
**Epic:** Foundation & Networking
**Componente:** `Infrastructure (K8s)`

---

## Descrição

Como **Engenheiro de SRE**,
Eu quero **configurar um Ingress Controller e Service Mesh**,
Para que **eu possa expor serviços para a internet e garantir mTLS entre serviços internos**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Exposição Externa

**Dado** um serviço `huginn-gateway`
**Quando** crio um recurso `Ingress`
**Então** um Load Balancer Cloud (ALB/NLB) deve ser provisionado
**E** o tráfego na porta 443 deve ser roteado para o serviço

### Cenário 2: mTLS Interno

**Dado** dois serviços no mesh
**Quando** o Serviço A chama o Serviço B
**Então** a comunicação deve ser automaticamente criptografada (mTLS)
**E** a identidade do chamador deve ser validada

### Cenário: Observabilidade

**Dado** que o Ingress Controller está rodando
**Então** métricas de requisições (RPS, Latência, Erros) devem ser exportadas para o Prometheus
**E** Access Logs devem ser gerados para todas as requisições

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Ingress:** Nginx Ingress ou Istio Gateway.
2.  **Mesh:** Linkerd ou Istio (Sidecar injection).
3.  **Certificados:** Integração com Cert-Manager para TLS automático.

---

## Dependências

- Cluster K8s operante (US-BIF-02).

## Referências

- [Bifrost.md] Seção 6.1 - Matriz de Autenticação
