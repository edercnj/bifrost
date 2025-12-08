---
id: ADR-YGGDRASIL-05
title: Segurança Zero-Trust no Data Plane com mTLS e Autenticação de Pod
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost Security Team", "Bifrost Data Team" ]
---

## Contexto

O plano de dados precisa garantir que:

- Credenciais de banco nunca sejam expostas diretamente às aplicações.
- Somente o Sidecar confiável possa abrir conexões com o banco.
- Apenas o processo certo (Huginn) dentro do Pod possa invocar a API gRPC do Sidecar.

O documento estabelece que o Sidecar:

- Usa mTLS com o banco, com certificados emitidos por PKI interna (SPIFFE/SPIRE).
- Autentica chamadas locais do Huginn via Service Account Token JWT. fileciteturn11file0

## Decisão

Definir os seguintes princípios de segurança para o Yggdrasil:

- **Entre Sidecar e Banco:**
  - Conexões estabelecidas apenas via mTLS.
  - Credenciais e certificados de banco ficam exclusivamente no Sidecar.

- **Entre Huginn e Sidecar (localhost):**
  - O Sidecar exige um token JWT válido emitido pelo Kubernetes para o ServiceAccount do Pod.
  - Apenas requisições com token que corresponda ao mesmo ServiceAccount são aceitas, mitigando cenários de RCE onde outro processo tenta usar o Sidecar.

## Consequências

### Positivas

- Reduz significativamente a superfície de exposição de credenciais de banco.
- Aumenta a defesa em profundidade: mesmo em caso de comprometimento parcial do container, ainda há uma camada de verificação.
- Alinha o plano de dados ao modelo Zero Trust global (Svalinn, mTLS, identidade forte).

### Negativas

- Exige integração com SPIFFE/SPIRE ou mecanismo similar de identidade para workloads.
- Adiciona um passo de autenticação nas chamadas gRPC locais, que precisa ser leve para não degradar desempenho.

## Alternativas Consideradas

- **Conexão banco ↔ app direta, com credenciais em Secrets**: mais simples, porém com maior superfície de ataque.
- **Sem autenticação entre app e Sidecar**: facilitaria ataques de movimento lateral dentro do cluster.

## Referências

- Zero Trust Architecture (NIST, BeyondCorp).
- SPIFFE/SPIRE para identidade de workloads.
- Práticas de uso de ServiceAccount Tokens em Kubernetes.
