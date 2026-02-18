# Glossário Unificado Bifrost

Este documento consolida as definições de termos, componentes e conceitos chave utilizados em toda a plataforma Bifrost. Ele serve como a **Linguagem Ubíqua** (Ubiquitous Language) para alinhar engenharia, produto e negócio.

---

## 1. Entidades Mitológicas (Componentes)

| Componente    | Papel           | Mitologia              | Definição Técnica                                                                                                               |
| :------------ | :-------------- | :--------------------- | :------------------------------------------------------------------------------------------------------------------------------ |
| **Bifrost**   | Plataforma      | A Ponte Arco-Íris      | Plataforma global de _Payments-as-Infrastructure_. O sistema como um todo.                                                      |
| **Huginn**    | Orquestrador    | O "Pensamento" (Corvo) | Unidade computacional (_Compute Shard_) stateless onde roda a lógica de domínio e regras de negócio.                            |
| **Muninn**    | SDK / Edge      | A "Memória" (Corvo)    | SDK inteligente que roda no dispositivo do cliente, responsável por coleta de dados, roteamento (CSLB) e verificação de provas. |
| **Yggdrasil** | Dados / Ledger  | A Árvore da Vida       | Camada de dados verificável (_Data Mesh_). Mantém o _Bifrost Chain_ (blockchain privada) e o _Global Ledger_.                   |
| **Heimdall**  | Discovery       | O Vigia                | Serviço de descoberta que entrega o mapa de topologia assinado para os clientes.                                                |
| **Forseti**   | Settlement      | Deus da Justiça        | Motor de liquidação financeira e reconciliação (_Financial Settlement Engine_). Garante integridade contábil.                   |
| **Vanir**     | Master Data     | Deuses da Sabedoria    | Hub Global de Master Data e Placement. Fonte única de verdade para dados cadastrais e regras de alocação.                       |
| **Svalinn**   | PKI / Segurança | O Escudo Solar         | Autoridade de Certificação (CA) e Gestão de Identidade. Emite certificados mTLS e _Validator IDs_.                              |
| **Sindri**    | Provisioning    | O Ferreiro (Irmão 1)   | Operador Global (_Cluster Provisioner_) que cria _Infrastructure Stamps_ quando a capacidade se esgota.                         |
| **Brokkr**    | Operador Local  | O Ferreiro (Irmão 2)   | Operador Local (_Cell Lifecycle Manager_) que gerencia as Células (_Cells_) dentro de um Stamp.                                 |
| **Mimir**     | Protocolo       | A Fonte da Sabedoria   | Módulo de tradução de protocolos e gestão de parâmetros EMV.                                                                    |

---

## 2. Infraestrutura e Arquitetura

- **Stamp:** Unidade de deploy física padronizada (Kubernetes + DB + VPC) em uma região. Define o isolamento físico.
- **Stamp-MGMT:** Stamp especial dedicado ao _Control Plane Global_ (Vanir, Sindri, Heimdall Origin).
- **Cell (Célula):** Unidade atômica de escala e falha dentro de um Stamp. Contém instâncias do Huginn e recursos associados.
- **Sidecar (Yggdrasil Sidecar):** Proxy de dados acoplado ao Pod do Huginn/Client. Resolve cache L1, mTLS com DB e bufferização offline.
- **CSLB (Client-Side Load Balancing):** Padrão onde o cliente (Muninn) escolhe para qual Célula enviar a requisição, eliminando Load Balancers centrais.
- **Anycast:** Metodologia de rede onde um único IP global roteia para o datacenter mais próximo.
- **Geo-Partitioning:** Estratégia de fixar dados fisicamente em regiões geográficas específicas (Data Residency).
- **Survival Unit:** Capacidade de uma Célula sobreviver e operar sozinha (modo offline) mesmo se desconectada do resto do mundo.

---

## 3. Dados e Consenso (Yggdrasil)

- **Ledger (Global Ledger):** O "Coração Imutável". Banco de dados criptográfico (_immuDB_) que armazena o histórico auditável de _BlockHeaders_.
- **World State:** Representação consultável do estado atual ("SQL View"). Derivado matematicamente do Ledger.
- **Merkle Tree:** Estrutura de dados onde cada nó é o hash de seus filhos. Permite verificação eficiente e segura de grandes volumes de dados.
- **Merkle Proof:** Prova criptográfica que permite verificar se um dado faz parte do Ledger sem baixar o banco inteiro.
- **Global Root Hash:** Hash que representa a assinatura única do estado global do sistema em um dado momento.
- **CQRS:** _Command Query Responsibility Segregation_. Separação entre modelos de escrita (Command) e leitura (Query).
- **Event Sourcing:** Paradigma onde o estado é derivado de um histórico imutável de eventos.

---

## 4. Domínio Financeiro (Forseti / Huginn / Mimir)

- **Settlement:** Efetivação do pagamento (transferência de fundos do adquirente para o lojista).
- **Clearing:** Processo de compensação e confirmação da transação entre bandeiras e emissores.
- **MDR (Merchant Discount Rate):** Taxa percentual cobrada do lojista sobre cada transação.
- **Agenda de Recebíveis:** Cronograma de pagamentos futuros devidos ao lojista.
- **D+N:** Prazo de liquidação (ex: D+1, D+30).
- **Double-Entry Bookkeeping:** Sistema contábil de partidas dobradas (Débito = Crédito).
- **CNAB:** Padrão brasileiro para arquivos de remessa/retorno bancário.
- **BIN / IIN:** _Bank Identification Number_. Primeiros 6-8 dígitos do cartão, identificam o emissor e produto.
- **EMV AID:** _Application Identifier_. Identifica a aplicação no chip do cartão (ex: Visa Electron).
- **panToken:** Envelope criptografado (E2EE) contendo os dados sensíveis do cartão (PAN). O SDK não tem a chave para abri-lo.

---

## 5. Resiliência e Segurança

- **SiP (Stand-in Processing):** Modo de contingência onde transações são aceitas e bufferizadas localmente quando o banco global está indisponível.
- **Blind Reversal:** Estorno "às cegas" enviado para uma Célula de Failover quando a Célula original está offline, validado por prova criptográfica.
- **Ghost Transaction:** Transação que deu timeout lógico para o cliente, mas foi aprovada tardiamente pela adquirente. Exige estorno automático.
- **Jitter:** Atraso aleatório introduzido em retries para evitar o problema de _Thundering Herd_ (manada).
- **Bulkhead:** Padrão de isolamento de falhas (ex: separar processos de conectores diferentes).
- **Secure Enclave:** Hardware seguro do dispositivo (Mobile/PoA) onde chaves privadas são geradas e armazenadas.
- **Zero Trust:** Modelo de segurança onde nenhuma entidade é confiável por padrão, exigindo autenticação mútua (mTLS) constante.
