---
id: ADR-SINDRI-06
title: Stamp Rotation e Blue/Green para Atualização de Clusters Kubernetes
status: Accepted
date: 2025-11-25
deciders: ["Platform Engineering Team"]
---

## Contexto

Atualizar clusters Kubernetes em produção **in-place** é arriscado:

- Possibilidade de _downtime_ amplo em caso de falha na atualização.
- Dificuldade de rollback limpo.
- Incompatibilidades de versão de API e componentes que só aparecem sob carga real.

O Sindri define uma estratégia de **Stamp Rotation** baseada em Blue/Green de clusters inteiros, em vez de upgrades in-place.

## Decisão

Para upgrades de versão de Kubernetes (e, se necessário, de banco/infra associada):

1. **Criação:**
   - Sindri cria um novo Stamp **V2** (por ex., K8s v1.30) ao lado do Stamp existente **V1** (K8s v1.29).
2. **Drenagem:**
   - Ordena o Brokkr do Stamp V1 a entrar em **Drain Mode**:
     - Parar de criar novas Cells no V1.
     - Migrar/recriar Cells para o Stamp V2, coordenado pelo Sindri.
3. **Destruição:**
   - Quando o Stamp V1 estiver vazio (0 Cells), Sindri chama APIs da cloud para destruir o cluster antigo.

Atualizações passam sempre por esse modelo, evitando upgrades destrutivos in-place.

## Consequências

### Positivas

- Reduz significativamente o risco de indisponibilidade durante upgrades.
- Oferece rollback implícito (enquanto V1 está vivo, tráfego pode ser mantido nele se V2 estiver com problemas).
- Mantém o padrão de Imutable Infrastructure: em vez de “remendar”, cria-se um ambiente novo.

### Negativas

- Pode aumentar temporariamente o custo (período com dois Stamps ativos).
- Exige automação robusta para migração/recriação de Cells sem impacto percebido.

## Alternativas Consideradas

- **Upgrade in-place do cluster**: menos custo temporário, porém risco operacional maior.
- **Manter clusters antigos indefinidamente**: não resolve problemas de versões antigas e aumenta custo/complexidade.

## Referências

- Blue/Green e Rolling Updates em clusters Kubernetes.
- Práticas de Imutable Infrastructure e _Phoenix Servers_.
