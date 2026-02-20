# Prompt de Criação de Componentes

Analise o sistema e faça a criação de seus documentos de componentes seguindo os padrões abaixo.

**Diretório Alvo:** `{sistema}/docs/components`

---

## Padrão de Componentes (Arquitetura CQRS/Async)

### 1. [NOME-DO-SISTEMA]-API

- **Objetivo Genérico:** Atuar como a porta de entrada síncrona/assíncrona que conecta o mundo externo ao Core do sistema.
- **Responsabilidades:**
  - **Segurança:** Implementar autenticação, autorização e _rate limiting_.
  - **Validação de Contrato:** Validar a integridade estrutural da requisição (schema) antes de acionar o domínio.
  - **Roteamento (Write Path):** Receber intenções de mudança de estado e encaminhá-las para o Core. Isso pode ocorrer de forma síncrona (chamada RPC/HTTP direta) ou assíncrona (publicação em filas), dependendo dos requisitos de latência e consistência.
  - **Otimização de Leitura (Read Path):** Atuar como _proxy_ ou _aggregator_ para consultas, isolando o cliente da topologia interna dos microserviços e bancos de dados.

### 2. [NOME-DO-SISTEMA]-CORE (Domain Engine)

- **Objetivo Genérico:** Atuar como o núcleo central de lógica de negócio e autoridade de domínio do sistema.
- **Responsabilidades:**
  - **Acesso Restrito:** Ser acessado exclusivamente pelo componente API (Gateway), garantindo controle de entrada.
  - **Processamento Flexível:** Executar intenções de negócio recebidas da API. O modelo (síncrono ou assíncrono) segue o padrão de interação definido pela API, sem impor obrigatoriedade de filas se não for necessário.
  - **Lógica de Domínio:** Executar todas as regras de negócio complexas, validações de integridade e decisões de estado.
  - **Persistência:** Ser o único componente autorizado a gravar modificações no banco de dados (escrita "forte") através do `yggdrasil-sidecar`.
  - **Emissão de Eventos:** Após processar e persistir, publicar eventos de domínio (_Events_) para notificar mudanças de estado.

---

## Estrutura do Documento de Componente

Cada documento de componente criado deve seguir rigorosamente a estrutura de seções abaixo:

### 1. Visão Geral

- **Objetivo:** Definir a identidade do componente.
  - Deve explicar _o que_ ele é e qual seu propósito de alto nível (a "missão" dele no sistema).
  - Listar suas responsabilidades principais.
  - Diferenciar claramente o papel deste componente em relação aos demais (fronteiras).

### 2. Arquitetura

- **Objetivo:** Fornecer a representação visual e estrutural do componente.
  - Deve incluir diagramas (como **C4 Container**) mostrando dependências internas, conexões com sistemas externos e tecnologias utilizadas.

### 3. Fluxos de Uso

- **Objetivo:** Detalhar os cenários práticos de operação.
  - Insira **Diagramas de Sequência** que mostram a interação passo-a-passo e o comportamento síncrono/assíncrono (ex: "O que acontece quando X é solicitado?").

### 4. Interface / API

- **Objetivo:** Listar os principais pontos de entrada ou contato do componente.
  - Criar tabelas de endpoints REST, tópicos de mensageria, comandos CLI ou assinaturas de funções/interfaces.
  - Incluir colunas para permissões necessárias e breve descrição.

### 5. Observabilidade

- **Objetivo:** Definir como o componente é monitorado.
  - Listar métricas chave (KPIs técnicos), logs importantes e alertas que o componente emite.

### 6. Referências

- **Objetivo:** Conectar este documento ao restante do ecossistema.
  - Links para documentação de componentes relacionados, arquitetura macro ou especificações externas (OpenAPI, AsyncAPI).
