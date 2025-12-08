# ADR-MUNINN-10: Estratégia Zero Trust com mTLS Obrigatório na Borda

**Status:** Accepted
**Data:** 2025-11-28
**Decisores:** Bifrost SDK Team
**Impacto:** Muninn SDK, Svalinn, Yggdrasil Sidecar

## Contexto

O SDK roda em dispositivos não confiáveis (celulares, POS Android) conectados via redes públicas (Internet, 4G).
Confiar apenas em autenticação de aplicação (API Key, Login) é insuficiente, pois não garante a identidade do dispositivo nem protege contra Man-in-the-Middle (MitM) sofisticado.
O modelo de segurança do Bifrost exige que **nenhuma conexão seja aceita** sem prova criptográfica de identidade do dispositivo.

## Decisão

Adotar uma postura de **Zero Trust** baseada em **mTLS (Mutual TLS)**:

1.  **Identidade de Dispositivo:** Cada instalação do SDK deve possuir um par de chaves (ECC P-256) gerado no Secure Enclave e um certificado X.509 assinado pelo Svalinn.
2.  **Autenticação Mútua:** O SDK deve apresentar seu certificado cliente no handshake TLS com o Sidecar/Ingress. O servidor valida a cadeia de confiança e a revogação (CRL/OCSP).
3.  **Pinning:** O SDK deve realizar Certificate Pinning (ou Public Key Pinning) do servidor para evitar interceptação.
4.  **Bloqueio:** Conexões sem certificado válido devem ser rejeitadas na camada de transporte (TCP/TLS), antes de chegar à aplicação.

## Justificativa

1.  **Segurança em Profundidade:** Protege contra roubo de credenciais de usuário (o atacante precisaria também do dispositivo físico com a chave privada).
2.  **Integridade:** Garante que o canal de comunicação é criptografado e autenticado ponta a ponta.
3.  **Governança:** Permite revogar acesso de dispositivos específicos (via CRL) sem afetar o usuário (que pode logar em outro device).

## Consequências

**Positivas:**

- Eleva drasticamente a barreira de entrada para atacantes.
- Simplifica a camada de aplicação, que já recebe a conexão autenticada.

**Negativas:**

- Complexidade de onboarding (geração de chaves, CSR, assinatura).
- Overhead de handshake TLS (mitigado por TLS 1.3 e Session Resumption).
- Risco de "Bricking" se o certificado expirar e a renovação falhar (exige re-onboarding).

## Conformidade

- O SDK deve falhar o boot (Panic Mode) se não tiver um certificado válido.
- Testes de penetração devem verificar se é possível conectar sem mTLS (deve falhar).

## Referências

- [ADR-MUNINN-01: Smart SDK](./ADR-MUNINN-01.md)
- NIST SP 800-207 (Zero Trust Architecture)
