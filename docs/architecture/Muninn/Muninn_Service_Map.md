# 🦅 Muninn — Mapa de Serviços, Operadores e Componentes

## 1. Visão Geral

O **Muninn** não é um serviço backend, mas um **Smart SDK** distribuído que roda na borda (dispositivos móveis, POS, servidores de parceiros). Ele atua como o **Client-Side Load Balancer (CSLB)** e ponto de entrada seguro para a plataforma Bifrost.

Este mapa detalha os artefatos de biblioteca e a infraestrutura de suporte necessária para que o SDK opere.

---

## 2. Serviços e Sidecars a serem criados

_Nota: Como o Muninn é um SDK, "serviços" aqui referem-se aos artefatos de biblioteca distribuídos._

| Nome do Artefato | Linguagem  | Plataforma Alvo       | Responsabilidade                                                          | Origem                | Observações                                      |
| :--------------- | :--------- | :-------------------- | :------------------------------------------------------------------------ | :-------------------- | :----------------------------------------------- |
| `muninn-android` | Kotlin     | Android (POS/Mobile)  | SDK nativo para terminais Android e Apps. Implementa CSLB, mTLS e Jitter. | `Muninn.md`, `ADR-01` | Publicado via Maven Central / S3 Privado.        |
| `muninn-ios`     | Swift      | iOS (Mobile)          | SDK nativo para iPhones/iPads (Tap to Pay).                               | `Muninn.md`, `ADR-01` | Publicado via CocoaPods / Swift Package Manager. |
| `muninn-pos-cpp` | C++17      | Linux Embarcado (POS) | SDK de alta performance para terminais POS legados ou RTOS.               | `Muninn.md`, `ADR-01` | Cross-compiled para ARMv7/ARM64.                 |
| `muninn-node`    | TypeScript | Backend (Node.js)     | SDK para integrações Server-to-Server (E-commerce).                       | `Muninn.md`, `ADR-01` | Publicado via NPM Privado.                       |
| `muninn-go`      | Go         | Backend (Go)          | SDK para serviços internos ou parceiros Go.                               | `Muninn.md`, `ADR-01` | Go Modules.                                      |

---

## 3. Operadores, CRDs e Infra Declarativa

_Não aplicável diretamente ao cliente, mas o SDK depende de configurações globais._

---

## 4. Databases, Schemas e Storage

| Nome Lógico      | Tipo           | Engine          | Papel                                                                                                         | Origem      | Observações                                        |
| :--------------- | :------------- | :-------------- | :------------------------------------------------------------------------------------------------------------ | :---------- | :------------------------------------------------- |
| `topology-cache` | **Local File** | JSON / SQLite   | **Cache:** Armazena o último mapa de topologia válido para boot rápido.                                       | `ADR-05`    | Persistido no armazenamento seguro do dispositivo. |
| `offline-queue`  | **Local File** | Encrypted Queue | **Resiliência:** (Opcional) Fila de transações para envio posterior em caso de falha total (Store & Forward). | `Muninn.md` | _Feature futura ou específica de POS._             |

---

## 5. Tópicos, Filas e Event Streams

_O Muninn é produtor de requisições síncronas, não consome filas diretamente._

---

## 6. SDKs e Bibliotecas Internas

_O próprio Muninn é a biblioteca. Ele consome:_

| Nome da Lib             | Linguagem | Propósito                                                              | Origem   |
| :---------------------- | :-------- | :--------------------------------------------------------------------- | :------- |
| `boringssl` / `openssl` | C/C++     | Primitivas criptográficas para mTLS e validação de assinatura do mapa. | `ADR-04` |

---

## 7. Infraestrutura de Suporte (Dependencies)

| Componente        | Tipo         | Papel                       | Origem                                                                                             | Observações |
| :---------------- | :----------- | :-------------------------- | :------------------------------------------------------------------------------------------------- | :---------- | ------------------------------------- |
| `cdn.bifrost.io`  | **CDN**      | Cloudflare / AWS CloudFront | Distribui o arquivo de topologia (`topology.json`) globalmente com baixa latência.                 | `ADR-03`    |
| `seed.bifrost.io` | **DNS Zone** | Route53 / NS1               | **Seed Nodes:** Entradas DNS rotativas que apontam para IPs de entrada de emergência (Bypass CDN). | `ADR-06`    | Deve suportar GeoDNS e Health Checks. |

---

## 8. Diagramas Necessários

1.  **Diagrama de Classes do SDK:** Mostrar a estrutura interna (TopologyManager, HttpClient, CryptoProvider, RetryPolicy).
2.  **Diagrama de Sequência de Boot:** Detalhar a lógica de Cache -> CDN -> Seed Nodes com Jitter.

---

## 9. Alterações necessárias no arquivo de arquitetura

- [ ] **Detalhar matriz de suporte:** Especificar versões mínimas de Android, iOS e Linux suportadas.
- [ ] **Documentar processo de release:** Como garantir que todas as linguagens (Kotlin, Swift, C++) mantenham paridade de features (CSLB, Jitter, etc.).
