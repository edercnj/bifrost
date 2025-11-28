# Relatório de Impacto Arquitetural - Vanir Services

**Data:** 2025-11-28
**Escopo:** Avaliação do impacto da implantação dos serviços definidos em `Vanir_Service_Map.md`.

## 1. Inventário de Análise

Os seguintes documentos foram analisados para avaliar as integrações e dependências:

- `docs/architecture/Vanir/Vanir.md` (Alvo)
- `docs/architecture/Sindri/Sindri.md` (Infra Provider)
- `docs/architecture/Heimdall/Heimdall.md` (Discovery)
- `docs/architecture/Svalinn/Svalinn.md` (Security)
- `docs/architecture/Brokkr/Brokkr.md` (Local Operator)

## 2. Matriz de Impacto

| Componente     | Nível de Impacto | Natureza do Impacto         | Detalhes                                                                                                                                                                                                                                               |
| :------------- | :--------------- | :-------------------------- | :----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Sindri**     | **Médio**        | **Operational / Bootstrap** | O `Sindri` é responsável pelo bootstrap dos Stamps. O **Catalog Service** (consumidor dos eventos do Vanir) precisa ser adicionado à lista de "Base Apps" instalados pelo Sindri em novos Stamps. Atualmente, `Sindri.md` não lista o Catalog Service. |
| **Heimdall**   | **Baixo**        | **Integration (Event)**     | O `heimdall-publisher` já espera consumir eventos de `HomeAssigned`. A criação da exchange `bifrost.vanir.events` (RabbitMQ) é um pré-requisito para o Heimdall funcionar corretamente.                                                                |
| **Svalinn**    | **Baixo**        | **Integration (API)**       | O `svalinn-api` depende da interface gRPC do Vanir para validar status de Merchants. O serviço `vanir-core` deve garantir a exposição e estabilidade deste contrato.                                                                                   |
| **Brokkr**     | **Baixo**        | **Nenhum Direto**           | O Brokkr gerencia UBCs. Se o Catalog Service for um componente de Stamp (Base App), o Brokkr não o gerencia diretamente, mas pode depender dele para informações locais se necessário (embora não haja dependência explícita documentada).             |
| **Legacy ERP** | **Médio**        | **Integration (Data)**      | A introdução do `vanir-cdc-connector` exige configuração de CDC no banco legado e conectividade de rede segura entre o ambiente legado e o Control Plane do Bifrost.                                                                                   |

## 3. Riscos e Mitigações

### Risco 1: "Ovo e a Galinha" no Bootstrap de Stamps

- **Descrição:** Se o Catalog Service não for implantado pelo Sindri durante a criação do Stamp, o Stamp não terá dados de Merchants e não poderá processar transações.
- **Mitigação:** Atualizar o Helm Chart de Bootstrap do Sindri para incluir o `catalog-service`.

### Risco 2: Assincronia de Eventos

- **Descrição:** O Heimdall depende de eventos para atualizar rotas. Se o RabbitMQ falhar, novas rotas não são publicadas.
- **Mitigação:** Monitoramento rigoroso da exchange `bifrost.vanir.events` e implementação de DLQs (Dead Letter Queues).

## 4. Plano de Ação Recomendado

1.  **Atualizar Sindri:** Incluir `catalog-service` na definição de "Base Apps" do Stamp em `Sindri.md` e na implementação do provisionador.
2.  **Implementar Vanir:** Seguir o `Vanir_Service_Map.md` para criar `vanir-core`, `vanir-db-global` e `vanir-cdc-connector`.
3.  **Validar Contratos:** Garantir que o Protofile do Vanir atenda aos requisitos do Svalinn (`GetMerchantStatus`).

## 5. Conclusão

A arquitetura do Vanir é consistente com os demais componentes. O principal ponto de atenção é a **operacionalização do Catalog Service nos Stamps**, que é uma responsabilidade compartilhada com o Sindri. A implantação do `vanir-core` e seus satélites é segura, desde que as dependências de mensageria e banco de dados sejam atendidas.
