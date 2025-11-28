# Relatório de Impacto Arquitetural - Remoção do Elasticsearch

**Data:** 2025-11-28
**Escopo:** Avaliação do impacto da remoção do componente `Elasticsearch` da arquitetura do Bifrost.

## 1. Inventário de Análise

Os seguintes documentos foram identificados contendo referências ao Elasticsearch:

- `docs/architecture/Bifrost/Bifrost.md` (Principal)
- `docs/architecture/Vanir/Vanir.md` (Possível referência indireta)
- `docs/architecture/Brokkr/Brokkr.md` (Possível referência em logs/stack)
- `docs/architecture/Sindri/Sindri.md` (Possível referência em stack)

## 2. Matriz de Impacto

| Componente        | Nível de Impacto | Natureza do Impacto         | Detalhes                                                                                                                                                                                                                       |
| :---------------- | :--------------- | :-------------------------- | :----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Bifrost Core**  | **Alto**         | **Structural / Behavioral** | O Elasticsearch é listado como componente principal no `Tech Stack`, `C4 Container Diagram`, `Infrastructure Configs` e `Circuit Breakers`. A API de `Search Entities` depende explicitamente de "Elasticsearch Query String". |
| **Mimir**         | **Crítico**      | **Functional**              | O componente `Mimir` (Read-Side) é descrito como "Elasticsearch + YugabyteDB". A remoção do Elasticsearch exige que o Mimir passe a usar apenas YugabyteDB (Text Search) ou outra solução.                                     |
| **Vanir**         | **Baixo**        | **Documentation**           | Referências prováveis em exemplos ou diagramas antigos.                                                                                                                                                                        |
| **Brokkr/Sindri** | **Nulo**         | **Nenhum**                  | Não parecem ter dependência funcional, apenas menções em listas de tecnologias ou logs.                                                                                                                                        |

## 3. Riscos e Mitigações

### Risco 1: Perda de Capacidade de Busca Full-Text

- **Descrição:** A API `GET /api/v1/search` depende de query strings do Elasticsearch.
- **Mitigação:** Migrar a busca para **YugabyteDB (PostgreSQL Text Search)** ou **Dragonfly (Search Module)** se aplicável. Para o escopo atual, assumimos que a funcionalidade será removida ou simplificada para SQL `LIKE` / Trigram indexes.

### Risco 2: Quebra de Contratos de API

- **Descrição:** O parâmetro `q` da API de busca menciona "Elasticsearch Query String".
- **Mitigação:** Atualizar a documentação da API para refletir a nova sintaxe de busca (ex: "Termo de busca simples").

## 4. Plano de Ação

1.  **Bifrost.md:**

    - Remover `Elasticsearch` do Tech Stack.
    - Remover `Elasticsearch` do Diagrama de Containers (C4).
    - Remover configurações de `number_of_shards`.
    - Remover Circuit Breaker do Elasticsearch.
    - Atualizar descrição do `Mimir` para remover menção ao Elasticsearch.
    - Atualizar documentação da API `/search`.

2.  **Outros Arquivos:**
    - Varrer e remover menções residuais em `Vanir.md`, `Brokkr.md`, etc.

## 5. Conclusão

A remoção é viável, mas exige refatoração significativa na documentação do **Bifrost.md** e redefinição da arquitetura do componente **Mimir**. O sistema passará a depender exclusivamente do YugabyteDB para persistência e busca, simplificando a stack operacional.
