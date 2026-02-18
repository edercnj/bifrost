# ADR-BIF-003: mTLS Universal via Svalinn como única identidade

**Status:** Accepted
**Data:** 2026-02-17
**Autor:** Antigravity (Architect Agent)
**Deciders:** Security Tribe, Platform Engineering

## Contexto

Com a adoção da Arquitetura Celular e microsserviços distribuídos em nuvem híbrida (multi-tenant), precisamos garantir que a comunicação entre serviços seja autenticada, autorizada e criptografada de ponta a ponta. Não podemos confiar em segurança perimetral (VPN, VPC peering) porque o tráfego pode atravessar fronteiras não confiáveis.

Necessidades:

1.  **Identidade Forte:** Provar que o serviço A é quem diz ser.
2.  **Criptografia:** Tráfego ilegível na rede.
3.  **Autorização de Serviço:** Restringir quem pode falar com quem.
4.  **Escalabilidade:** Milhares de pods/instâncias efêmeras.

## Decisão

Adotamos **mTLS Universal (Mutual TLS)** gerenciado pelo componente **Svalinn** (PKI Global) como mecanismo único de identidade e criptografia interna.

- Todo componente (Microserviço, Sidecar, Operador) DEVE possuir um par de chaves e certificado X.509 emitido pelo Svalinn no startup.
- Todas as comunicações internas (Leste-Oeste) DEVEM ser obrigatoriamente via mTLS.
- O `SPIRE` (SPIFFE Runtime Environment) será usado como agente local para atestar a identidade da carga de trabalho e entregar os certificados (SVIDs).
- O `Svalinn` atua como a Autoridade Certificadora Raiz (Root CA) e distribui as raízes de confiança.

## Consequências

### Positivas

- **Zero Trust:** Não confiamos na rede; confiamos na identidade criptográfica.
- **Identidade Padronizada:** SPIFFE ID (`spiffe://bifrost.io/ns/svalinn/sa/issuer`) unifica a identidade independente da cloud ou k8s cluster.
- **Rotação Automática:** Certificados de vida curta (TTL < 24h) rotacionados automaticamente pelo SPIRE reduzem a janela de ataque em caso de vazamento.

### Negativas

- **Complexidade Operacional:** Exige infraestrutura de PKI (Svalinn) altamente disponível. Se a CA cair, novos pods não sobem.
- **Performance Overhead:** Handshake TLS em todas as conexões (mitigado por keep-alive/HTTP2).

### Riscos

- **Root CA Compromise:** Se a chave privada da Root CA do Svalinn vazar, toda a segurança do sistema colapsa. (Mitigação: HSM para Root CA, Sub-CAs regionais).

## Alternativas Consideradas

### Alternativa 1: Tokens JWT/OAuth2

- **Prós:** Simples, padrão web.
- **Contras:** Bearer tokens podem ser roubados e reusados; não garantem identidade do cliente com tanta força quanto mTLS (posse da chave privada); validação requer chamadas a IAM ou chave pública distribuída.

### Alternativa 2: VPN / IPSec

- **Prós:** Transparente para aplicação.
- **Contras:** Segurança perimetral (quebrou a casca, tem acesso a tudo); difícil de gerenciar em Kubernetes dinâmico.

## Referências

- Bifrost/docs/ARCHITECTURE-OVERVIEW.md (Seção Security)
- spiffe.io
