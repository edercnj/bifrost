# Glossário Unificado Bifrost

Este glossário define os termos onipresentes na plataforma Bifrost.
**Regra:** Use estes termos EXATAMENTE como definidos aqui no código, documentação e comunicação verbal.

## Conceitos Arquiteturais

### Cell (Célula)

Unidade lógica de isolamento. Uma célula contém todos os serviços necessários para processar transações de um conjunto de Tenants.

- **Contexto:** Brokkr, Heimdall.
- **Atributos:** `CellID`, `Region`, `Capacity`.

### Stamp (Selo)

Unidade física de infraestrutura (Cluster K8s + Database Node). Um Stamp pode hospedar múltiplas Cells.

- **Contexto:** Sindri, Infra.
- **Atributos:** `StampID`, `CloudProvider`, `VPC`.

### Tenant (Inquilino)

O cliente final da plataforma (ex: um Banco, uma Fintech).

- **Contexto:** Vanir, Todos.
- **Atributos:** `TenantID` (UUID), `Name`.

## Conceitos de Negócio (Pagamentos)

### Acquirer (Adquirente)

Instituição que processa o pagamento (ex: Rede, Cielo). No nosso caso, nós somos o processador.

### Issuer (Emissor)

Banco que emitiu o cartão (ex: Nubank, Itaú).

### Scheme (Bandeira)

A rede de pagamentos (ex: Visa, Mastercard, Elo).

### Merchant (Estabelecimento)

O lojista que aceita o pagamento.

- **ID:** `MerchantID` (MID).

### Terminal (PDV/POS)

O dispositivo físico ou lógico que captura a transação.

- **ID:** `TerminalID` (TID).

### PAN (Primary Account Number)

O número do cartão (16-19 dígitos).

- **Segurança:** Nunca logar em claro. Mascarar (6 primeiros, 4 últimos).

### STAN (System Trace Audit Number)

Número sequencial de rastreamento (1-999999) gerado pelo terminal. Reinicia diariamente.

### RRN (Retrieval Reference Number)

Identificador único global da transação (12 caracteres). Chave primária lógica para idempotência.
