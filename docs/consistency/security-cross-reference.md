# Bifrost Security Cross-Reference

Este documento mapeia os controles de segurança implementados em cada componente, garantindo que o modelo **Zero Trust** e **Defense in Depth** seja consistente em toda a plataforma.

## 1. Matriz de Controles de Segurança

| Componente     | Autenticação             | Autorização                 | Criptografia em Repouso     | Criptografia em Trânsito | Integridade                      |
| :------------- | :----------------------- | :-------------------------- | :-------------------------- | :----------------------- | :------------------------------- |
| **Muninn SDK** | **mTLS** (Cert. Cliente) | **Token Opaque** (panToken) | **Secure Enclave** (Chaves) | **TLS 1.3** + Pinning    | **Merkle Proofs** (Topologia)    |
| **Huginn**     | **SPIFFE** (SVID)        | **RBAC** (Policy)           | **Disk Enc** (K8s)          | **mTLS** (Mesh)          | **Ledger** (Audit Log)           |
| **Heimdall**   | **SPIFFE**               | **N/A** (Public Read)       | **Bucket Enc** (MinIO)      | **HTTPS** (CDN)          | **ECDSA Signatures** (Mapas)     |
| **Yggdrasil**  | **SPIFFE**               | **ACL** (Data)              | **Yugabyte TDE**            | **mTLS** (Internal)      | **Cryptographic Chain** (immuDB) |
| **Svalinn**    | **Root CA**              | **Admin Only**              | **HSM / Vault**             | **mTLS** (Critical)      | **CRL Signing**                  |

## 2. Definições de Segurança (Cross-Component)

### 2.1 Identidade e Acesso (Zero Trust)

- Todos os serviços internos (Leste-Oeste) devem possuir uma identidade **SPIFFE** emitida pelo **Svalinn**.
- A comunicação padrão é **mTLS** obrigatório. Não há tráfego HTTP plano dentro da malha.

### 2.2 Proteção de Dados (Data Privacy)

- **panToken:** O PAN (Número do Cartão) nunca trafega em texto claro. Ele é tokenizado na origem (Muninn/POI) e só é detokenizado dentro de um ambiente PCI seguro (Vault/HSM) no momento da transação com a bandeira.
- **PII:** Dados pessoais monitorados e mascarados em logs.

### 2.3 Integridade e Não-Repúdio

- **Bifrost Chain:** Todas as mudanças de estado crítico (Vendas, Configurações, Topologia) são registradas no **Yggdrasil Ledger** (immuDB).
- **Assinatura Digital:** Configurações (Topology Maps) e Transações Financeiras são assinadas na origem.

## 3. Conformidade

- **PCI-DSS:** Escopo reduzido ao mínimo (CDE isolado).
- **LGPD/GDPR:** Direito ao esquecimento via _Crypto-Shredding_ (apagar a chave de criptografia do registro do usuário).
