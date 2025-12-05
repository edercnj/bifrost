# História de Usuário: Safety Rails (Cap/Cooldown)

**ID:** US-BRO-05
**TYPE:** Feature
**Epic:** Intelligent Auto-Scaling
**Componente:** `brokkr-operator`

---

## Descrição

Como **Engenheiro de Plataforma**,
Eu quero **impor limites físicos e temporais ao auto-scaling**,
Para que **o operador não consuma todos os recursos do cluster ou oscile (flapping)**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Respeito ao Stamp Cap

**Dado** que o limite do Stamp é 50 células e já existem 50
**Quando** o gatilho de Mitose é acionado
**Então** devo bloquear a criação da 51ª célula
**E** emitir um alerta crítico "Stamp Full"

### Cenário 2: Cooldown Period

**Dado** que acabei de criar uma célula há 2 minutos
**E** o cooldown configurado é de 10 minutos
**Quando** recebo novo alerta de carga
**Então** devo ignorar o alerta e aguardar o fim do cooldown

### Cenário: Observabilidade

**Dado** que um safety rail é ativado
**Então** um alerta crítico deve ser disparado
**E** logs devem registrar a tentativa de violação

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Configuração:** Ler limites do CRD `CellAutoscaler`.
2.  **Estado:** Manter timestamp da última escala em memória ou no Status do CRD.
3.  **ADR Compliance:** Seguir `ADR-BROKKR-08` (Safety Rails).

---

## Dependências

- Nenhuma.

## Referências

- [ADR-BROKKR-08] Safety Rails de Auto-Scaling
