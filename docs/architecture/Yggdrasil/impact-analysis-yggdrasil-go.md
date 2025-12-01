# Relatório de Impacto Arquitetural: Yggdrasil Core (Rust → Go)

## 1. Metadados da Análise

- **Data:** 2025-12-01
- **Autor:** Senior Solutions Architect (AI Agent)
- **Mudança Proposta:** Substituir a linguagem do componente `yggdrasil-core-node` de Rust para Go.
- **Tipo de Mudança:** `TECHNOLOGY_SWAP`
- **Prioridade:** High

## 2. Fase 0 — Inventário de Arquivos Afetados

| Arquivo                                               | Tipo    | Relevância | Motivo                                                                              |
| :---------------------------------------------------- | :------ | :--------- | :---------------------------------------------------------------------------------- |
| `docs/architecture/Yggdrasil/Yggdrasil.md`            | Spec    | Crítica    | Define a stack tecnológica e arquitetura de containers.                             |
| `docs/architecture/Yggdrasil/ADR/ADR-YGGDRASIL-14.md` | ADR     | Crítica    | ADR que justifica a escolha do Rust. Precisará ser **Revogado** ou **Substituído**. |
| `docs/architecture/Bifrost/ADR-CATALOG.md`            | Catalog | Alta       | Lista o ADR-14 que será alterado.                                                   |
| `docs/architecture/Bifrost/Bifrost.md`                | Spec    | Média      | Pode mencionar a stack poliglota (Rust/Go).                                         |

## 3. Fase 1 — Análise Detalhada por Dimensão

### 3.1 Estrutura e Manutenibilidade

- **Impacto Positivo:** Unificação da stack. Atualmente, o `yggdrasil-sidecar`, `huginn`, `sindri` e `brokkr` são todos em Go. Remover Rust elimina a necessidade de manter expertise em duas linguagens de sistemas distintas no mesmo time (Bifrost Data Team).
- **Impacto Negativo:** Perda das garantias estritas de memória do Rust em tempo de compilação.

### 3.2 Performance e Latência (Consenso)

- **Risco (GC Pauses):** O principal argumento do `ADR-YGGDRASIL-14` para usar Rust foi evitar "Stop-the-World" do Garbage Collector. Mudar para Go reintroduz esse risco no loop de consenso (HotStuff/PoS).
- **Mitigação:** O Go moderno (1.20+) tem GC de baixíssima latência (< 500µs). Para um slot time de 2s (mencionado no `Yggdrasil.md`), o impacto do GC é provavelmente negligenciável se bem tunado (`GOGC`, `GOMEMLIMIT`).

### 3.3 Ecossistema e Bibliotecas

- **Networking (libp2p):** O `Yggdrasil.md` especifica `libp2p`. A implementação `go-libp2p` é a referência oficial (usada pelo IPFS/Filecoin) e é extremamente madura, talvez até mais que a `rust-libp2p`.
- **Storage (RocksDB):** Go usa CGO para acessar RocksDB (`gorocksdb`). Isso introduz overhead de chamada CGO e complexidade de build, enquanto Rust tem bindings mais nativos/seguros.
- **Criptografia:** Go tem uma stdlib de criptografia excelente (`crypto/ed25519`), mas Rust tem crates como `blst` (BLS signatures) que são padrão da indústria blockchain.

## 4. Fase 2 — Análise Cross-Cutting

- **Pipeline de CI/CD:** Simplificação. Não será mais necessário manter toolchains de Rust (`cargo`, `rustc`) nos agentes de CI do Yggdrasil, apenas Go.
- **Onboarding de Devs:** Redução da curva de aprendizado. Engenheiros do Huginn (Go) poderão contribuir no Core Node (agora Go).

## 5. Fase 3 — Impacto em Diagramas

- **C4 Container (Yggdrasil.md):** O diagrama `mermaid` que mostra `yggdrasil-core-node (Rust)` precisará ser atualizado para `(Go)`.

## 6. Fase 6 — Plano de Mudança (Change Plan)

### Onda 1: Formalização da Decisão

1.  **Criar `ADR-YGGDRASIL-19` (Supersedes ADR-14):** Documentar a decisão de mudar para Go, citando a unificação da stack e a maturidade do `go-libp2p` como justificativas que superam o risco de GC.
2.  **Deprecar `ADR-YGGDRASIL-14`:** Marcar como "Superseded" no cabeçalho.

### Onda 2: Atualização de Especificações

3.  **Atualizar `Yggdrasil.md`:**
    - Alterar `Tech Stack` para remover Rust.
    - Atualizar diagrama C4.
    - Atualizar referências ao ADR-14.
4.  **Atualizar `ADR-CATALOG.md`:** Refletir a mudança de status dos ADRs.

## 7. Sumário Executivo e Recomendação

**Recomendação: APROVAR COM RESSALVAS.**

A mudança traz benefícios imensos de **Velocidade de Desenvolvimento** e **Homogeneidade de Time**. O risco de performance devido ao GC do Go é real para sistemas de _high-frequency trading_, mas para um consenso com slot de 2 segundos, é perfeitamente gerenciável. A maturidade do ecossistema Go para sistemas distribuídos (Kubernetes, Etcd, CockroachDB são todos Go) prova que é viável criar data planes robustos na linguagem.

**Ganhos:**

- Stack única (Go) em todo o backend.
- Simplificação de CI/CD.
- Compartilhamento de código (structs, utils) entre Sidecar e Core Node.

**Riscos:**

- Tuning de GC necessário sob alta carga.
- Overhead de CGO para RocksDB.
