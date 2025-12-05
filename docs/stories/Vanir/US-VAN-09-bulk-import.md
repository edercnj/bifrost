# História de Usuário: Importação em Massa (Bulk Import)

**ID:** US-VAN-09
**TYPE:** Feature
**Epic:** Data Operations & Compliance
**Componente:** `vanir-worker`

---

## Descrição

Como **Engenheiro de Migração**,
Eu quero **importar milhões de merchants de arquivos CSV/Parquet**,
Para que **eu possa migrar a base legada para o Bifrost em janelas curtas**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Ingestão Assíncrona

**Dado** um arquivo `merchants_export.parquet` no Object Storage
**Quando** disparo o job de importação
**Então** o Vanir deve processar em chunks paralelos
**E** alocar cada merchant em uma célula usando a engine de placement

### Cenário 2: Tratamento de Erros

**Dado** um registro inválido no meio do arquivo
**Então** o job NÃO deve parar
**Mas** deve gravar o erro em um arquivo `errors.csv` para correção posterior

### Cenário: Observabilidade

**Dado** que a importação roda
**Então** logs de progresso (registros processados/total) devem ser emitidos
**E** métricas de taxa de ingestão (records/sec) devem ser monitoradas

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Performance:** Processar 1 milhão de registros em < 1 hora.
2.  **Idempotência:** Re-rodar o arquivo não deve duplicar dados.

---

## Dependências

- Bucket de Object Storage.

## Referências

- [Vanir.md] Seção 5 - Migração
