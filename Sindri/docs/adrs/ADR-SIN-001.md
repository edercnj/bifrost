# ADR-SIN-001: Domínio Canônico para CRDs do Sindri

**Status:** Aceita
**Data:** 2026-02-17
**Autor:** Eder

## Contexto

O Sindri define e gerencia múltiplos Custom Resource Definitions (CRDs) em Kubernetes para orquestração de infraestrutura. A documentação de arquitetura referencia esses CRDs de forma inconsistente, utilizando tanto `sindri.bifrost.io` quanto `sindri.io` como domínios para o apiVersion dos recursos.

Em Kubernetes, o domínio do apiVersion de um CRD deve ser **globalmente único** dentro do cluster. Dois CRDs com o mesmo grupo API (domínio) podem entrar em conflito, especialmente em cenários multi-tenant ou ao integrar com ecosistemas externos.

**Conflito identificado:**
- CRDs como `Stamp`, `InfrastructurePolicy` aparecem às vezes como `apiVersion: sindri.io/v1alpha1`
- Outras referências usam `apiVersion: sindri.bifrost.io/v1alpha1`
- Há risco de colisão com um futuro projeto externo denominado "sindri" que registre o domínio `sindri.io`

## Decisão

**Adotar `sindri.bifrost.io` como o domínio canônico para TODOS os CRDs gerenciados pelo Sindri.**

Todos os CRDs do Sindri seguirão o padrão:
```yaml
apiVersion: sindri.bifrost.io/v1alpha1
kind: Stamp
```

Exemplos específicos:
- `stamps.sindri.bifrost.io` (CRD para recurso Stamp)
- `policies.sindri.bifrost.io` (CRD para recurso InfrastructurePolicy)
- `stamprotations.sindri.bifrost.io` (CRD para rotação Blue/Green)

Este domínio reflete a propriedade institucional dentro da Bifrost e minimiza o risco de colisão com projetos externos.

## Alternativas Consideradas

### 1. Usar `sindri.io`
**Prós:**
- Mais conciso
- Alinha com convenção de "nome do projeto isolado"

**Contras:**
- Risco alto de colisão com futuro projeto externo denominado "Sindri"
- O domínio não está registrado e não é controlado pela Bifrost
- Violaria o princípio de cloud-agnostic (sem dependência de recursos globais não-controlados)

### 2. Usar `bifrost.io/sindri`
**Prós:**
- Mantém namespacing explícito

**Contras:**
- Viola a sintaxe padrão de Kubernetes (domínios devem estar no apiVersion no formato RFC 1123)
- Seria interpretado incorretamente pelo apiserver

## Consequências

### Positivas
✅ **Colisão Zero:** O domínio `sindri.bifrost.io` é único para a Bifrost e não será reivindicado por terceiros.
✅ **Consistência:** Documentação e código utilizam um padrão único e imutável.
✅ **Rastreabilidade:** O domínio deixa claro que todos esses CRDs pertencem ao componente Sindri da Bifrost.
✅ **Escalabilidade:** Novos CRDs do Sindri usarão o mesmo padrão sem reinterpretação.

### Negativas
❌ **Migração:** CRDs existentes com `sindri.io` precisam ser migrados (requer downtime mínimo ou duplicação temporária).
❌ **Scripts:** Qualquer automação que referencie `sindri.io` deve ser atualizada.

## Implementação

1. **Imediato:** Todas as especificações de novos CRDs no Sindri usam `sindri.bifrost.io`.
2. **Próximo Release:** Migrar CRDs existentes:
   - Criar versão `v1beta1` dos CRDs com domínio correto
   - Manter compatibilidade com `v1alpha1` por um release (deprecado)
   - Documentar procedimento de migração para usuários
3. **Documentação:** Atualizar todas as referências em ARCHITECTURE-OVERVIEW.md e ADRs associados.

## Referências Relacionadas
- ADR-SINDRI-002: Crossplane Core
- ADR-SINDRI-004: Global Control Plane
