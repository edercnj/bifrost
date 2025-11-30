# História de Usuário: Integração iOS Keychain

**ID:** US-MUN-10
**TYPE:** Feature
**Epic:** Platform Specifics & DevExp
**Componente:** `muninn-ios-sdk`

---

## Descrição

Como **Desenvolvedor iOS**,
Eu quero **que o SDK use o Secure Enclave via Keychain Services**,
Para que **as chaves privadas mTLS tenham proteção de hardware nível Apple**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Geração no Secure Enclave

**Dado** a inicialização do SDK
**Quando** gero a chave
**Então** devo usar `kSecAttrTokenIDSecureEnclave`
**E** definir políticas de acesso restritas (`kSecAttrAccessibleWhenUnlockedThisDeviceOnly`)

### Cenário 2: Uso da Chave

**Dado** uma conexão mTLS
**Quando** o handshake ocorre
**Então** o sistema operacional deve assinar o desafio sem expor a chave privada para a memória da aplicação

---

## Requisitos Técnicos

1.  **API:** Security Framework (Keychain Services).
2.  **Linguagem:** Swift / Objective-C.

---

## Dependências

- Dispositivo iOS com Secure Enclave (iPhone 5s+).

## Referências

- [Bifrost.md] Seção 6.1 - Matriz de Autenticação
