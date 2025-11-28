---
id: vanir-lifecycle-growth
title: Vanir
type: Solution-Architecture
version: 1.0.0
tech_stack: ["Go 1.21", "Temporal.io", "Keycloak", "YugabyteDB (Global Tier)"]
domain: Lifecycle-Management
owners: ["Growth Team", "Risk Team"]
status: Draft
---

# 🌱 Vanir

**Tipo:** Especificação de Sistema (Lifecycle & Growth)
**Versão:** 1.0.0
**Status:** Draft
**Escopo:** Global (Management Stamp)

---

## 0. Glossário Ubíquo (Domain Dictionary)

| Termo                 | Definição                                                                                                                    |
| :-------------------- | :--------------------------------------------------------------------------------------------------------------------------- |
| **Vanir**             | Deuses da fertilidade e comércio. Sistema responsável pelo Ciclo de Vida de Entidades (Merchants, Devices, Users).           |
| **Management Stamp**  | Um cluster Kubernetes isolado fisicamente dos clusters transacionais. Focado em processos longos (Workflows) e consistência. |
| **Persona de Device** | Classificação do dispositivo que consome o SDK Muninn: _Android, iOS, Smart POS, TEF/PDV, Server-to-Server_.                 |
| **Product Rules**     | Regras comerciais que definem o que um Merchant pode transacionar (ex: Voucher, Crédito, Parcelado).                         |
| **Propagation Lag**   | O tempo aceitável entre o cadastro no Vanir e a disponibilidade no Huginn (ex: 5 minutos).                                   |

---

## 1. Sumário Executivo

O **Vanir** é a "Fábrica" do Bifrost. Enquanto o Huginn (Motor) consome entidades para processar pagamentos, o Vanir é responsável por **criar, validar e gerenciar** essas entidades.

Ele resolve o problema de **"Contaminação de Domínio"**. Processos de Onboarding (KYC, Upload de Documentos, Aprovação de Risco) são pesados, assíncronos e burocráticos. Se misturados com o fluxo transacional (que exige <200ms), colocam a operação em risco.

O Vanir opera em um **Management Stamp** dedicado, garantindo que uma "rajada de cadastros" nunca afete a performance de autorização de vendas.

---

## 2. Stack Tecnológico

| Componente          | Tecnologia              | Papel             | Justificativa                                                                               |
| :------------------ | :---------------------- | :---------------- | :------------------------------------------------------------------------------------------ |
| **Workflow Engine** | **Temporal.io**         | **Orquestração**  | Gerencia processos de longa duração (Sagas) como KYC, que podem levar dias para concluir.   |
| **Master Data**     | **YugabyteDB (Global)** | **Golden Record** | Onde o dado "oficial" é gravado para ser replicado para os Stamps Transacionais.            |
| **Data Access**     | **Yggdrasil Sidecar**   | **Proxy**         | Garante que o Vanir acesse o banco seguindo os padrões de segurança e topologia do Bifrost. |
| **Identity**        | **Keycloak**            | **IAM**           | Gestão de usuários, permissões e hierarquia de acesso aos portais.                          |

---

## 3. Princípios e Arquitetura

### 3.1 Isolamento de Stamp (The Factory vs. The Racetrack)

- **Transactional Stamps (Regionais):** Onde rodam Huginn/Brokkr. Focados em _Throughput_ e _Latência_.
- **Management Stamp (Global):** Onde roda o Vanir. Focado em _Consistência_, _Workflow_ e _Integração_.

### 3.2 Ciclo de Vida do Merchant

O Vanir gerencia a máquina de estados do Lojista:

1.  **Onboarding:** Captura de dados, Upload de Docs, Validação de KYC (Bureau).
2.  **Product Config:** Definição de Bandeiras (Visa/Master), Produtos (Crédito/Débito/Voucher) e Taxas (MDR).
3.  **Activation:** Geração de Chaves Criptográficas (via Svalinn).
4.  **Offboarding:** Bloqueio preventivo, Cancelamento e Churn.

### 3.3 Ciclo de Vida do Device (Personas)

O Vanir trata "Device" como qualquer entidade capaz de iniciar uma transação segura via Muninn SDK.

- **Tipos:**

  - `MOBILE_ANDROID` / `MOBILE_IOS`: Celulares de lojistas (Tap to Phone).
  - `SMART_POS`: Terminais Android dedicados (Sunmi, Gertec).
  - `TEF_PDV`: Computadores de caixa integrados via DLL.
  - `SERVER`: E-commerce ou Gateways integrados via API.

- **Fluxo:**
  1.  **Provisioning:** Cadastro do Serial Number (estoque).
  2.  **Binding:** Vinculação ao Merchant (Ativação Lógica).
  3.  **Key Exchange:** Troca de chaves inicial (LMK) via Svalinn.
  4.  **Kill Switch:** Comando remoto para desativar/limpar o device em caso de roubo ou fraude.

---

## 4. Estratégia de Propagação (Data Replication)

Para evitar complexidade de sincronização, o Vanir escreve diretamente no **YugabyteDB Global** (Tier 0) e confia na replicação nativa do banco.

```mermaid
flowchart LR
    subgraph Management_Stamp ["🏭 Management Stamp (Vanir)"]
        API[Vanir API] --> Workflow[Temporal Workflow]
        Workflow -- "1. Write (YSQL)" --> Sidecar[🌳 Yggdrasil Sidecar]
    end

    subgraph Global_Data ["🌍 Global Data Layer"]
        Sidecar -- "2. Persist" --> YugaGlobal[(YugabyteDB Global)]
    end

    subgraph Transactional_Stamp ["⚡ Transactional Stamp (Huginn)"]
        YugaGlobal -. "3. Async Replication (xCluster)" .-> YugaLocal[(YugabyteDB Local)]
        Huginn[🐦 Huginn] -- "4. Read Only" --> SidecarLocal[🌳 Yggdrasil Sidecar]
        SidecarLocal --> YugaLocal
    end
```

1.  **Direct Write:** O Vanir usa o Yggdrasil Sidecar para gravar os dados cadastrais diretamente no YugabyteDB Global.
2.  **xCluster Replication:** O YugabyteDB replica esses dados para os Stamps locais em background (assíncrono).
3.  **Local Read:** O Huginn lê do YugabyteDB Local, garantindo latência zero e isolamento de falha.

**Resultado:** Simplificação drástica. Removemos o PostgreSQL, o Kafka de replicação e o Worker customizado. O banco cuida da distribuição.

---

## 5. Sub-adquirentes e Parceiros

Parceiros (ISVs, Sub-adquirentes) são tratados como **Tenants** de primeira classe no Vanir.

- Eles possuem hierarquias próprias de Merchants.
- Possuem regras de _Split de Pagamento_ configuradas no nível do cadastro.
- Têm acesso a APIs de Onboarding (White-label) para cadastrar seus próprios clientes.

---

## 6. Dependências

| Dependência           | Criticidade | Impacto da Falha                                | Mitigação                                         |
| :-------------------- | :---------- | :---------------------------------------------- | :------------------------------------------------ |
| **Svalinn**           | **Crítica** | Não é possível gerar chaves para novos devices. | Retry automático no Workflow.                     |
| **YugabyteDB Global** | **Alta**    | Novos cadastros não chegam na ponta (Huginn).   | Queueing no Kafka até o banco voltar.             |
| **Bureaus (KYC)**     | **Média**   | Atraso na aprovação de novos lojistas.          | Fallback para aprovação manual ou fila de espera. |

---
