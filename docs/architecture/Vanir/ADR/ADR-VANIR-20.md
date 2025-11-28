---
id: ADR-VANIR-20
title: Vanir como Centralized Master Data Hub e Fonte Única de Verdade
status: Accepted
date: 2025-11-28
deciders: ["Bifrost Architecture Team", "Vanir Team"]
---

## Contexto

Em arquiteturas distribuídas como o Bifrost, a proliferação de cópias de dados cadastrais (Merchants, Terminais, Produtos) gera inconsistências críticas. Cenários comuns incluem:

- Merchant ativo em um Stamp mas suspenso em outro.
- Taxas diferentes para o mesmo produto em regiões distintas.
- Dificuldade de auditoria por não haver uma fonte autoritativa clara.
- Fragmentação da visão do cliente (Customer 360).

Era necessário definir um componente que detivesse a "verdade" sobre os dados cadastrais, garantindo consistência global antes da distribuição para as pontas.

## Decisão

Definir o **Vanir** como o **Centralized Master Data Hub** da plataforma.

- **Fonte Única de Verdade:** O Vanir é a autoridade final sobre o estado de qualquer entidade cadastral.
- **Write-Through:** Todas as operações de escrita (criação, atualização, revogação) ocorrem exclusivamente no Vanir.
- **Read-Only Consumers:** Os Stamps (Data Plane) são consumidores somente-leitura. Eles nunca escrevem diretamente no Master Data; apenas materializam projeções locais baseadas em eventos do Vanir.

## Consequências

### Positivas

- **Governança Simplificada:** Auditoria centralizada e clara de todas as mudanças cadastrais.
- **Consistência Garantida:** Elimina a possibilidade de "Split-Brain" de cadastro entre regiões.
- **Compliance:** Facilita a aplicação de políticas globais (ex: suspensão de fraude) de forma atômica.

### Negativas

- **Single Point of Failure (SPOF):** Se o Vanir falhar, operações de cadastro (onboarding, edição) param. (Mitigado por HA do YugabyteDB).
- **Latência de Escrita:** Escrever no Vanir (Control Plane) é mais lento do que escrever localmente em um Stamp.
- **Dependência de Conectividade:** Stamps precisam receber eventos do Vanir para se manterem atualizados (Mitigado por TTLs e caches locais).

## Alternativas Consideradas

- **Master-Master Replication entre Stamps:** Complexidade extrema de resolução de conflitos e consistência eventual difícil de gerenciar.
- **Sharding de Cadastro por Região:** Dificultaria a visão global e a mobilidade de Merchants entre regiões (Re-homing).

## Referências

- Arquitetura de Master Data Management (MDM).
- Padrão Golden Source.
