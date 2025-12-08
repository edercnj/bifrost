# ADR-MUNINN-11: Estratégia Offline First Parcial (Store & Forward)

**Status:** Accepted
**Data:** 2025-11-28
**Decisores:** Bifrost SDK Team
**Impacto:** Muninn SDK, Huginn

## Contexto

Redes móveis são inerentemente instáveis. Falhas de conectividade durante uma transação são esperadas.
Se o SDK falhar imediatamente ao perder conexão, a experiência do usuário é prejudicada e transações legítimas são perdidas.
Por outro lado, permitir autorizações financeiras totalmente offline (sem saldo/limite) acarreta risco de fraude e inadimplência inaceitável para o modelo de negócio atual.

## Decisão

Adotar uma estratégia de **Offline First Parcial** (Store & Forward) focada na finalização de estados:

1.  **Autorização (Online Obrigatório):** O início da transação (Authorize) exige conexão ativa. Se falhar, a venda é negada.
2.  **Confirmação/Cancelamento (Store & Forward):** Mensagens de finalização (Confirm/Cancel) devem ser enfileiradas localmente se a rede falhar.
    - O SDK deve persistir essas mensagens em disco (fila segura).
    - Um worker de background deve tentar reenviá-las assim que a conectividade retornar.
    - O backend deve estar preparado para receber confirmações tardias (Idempotência).

## Justificativa

1.  **Consistência Eventual:** Garante que, se uma venda foi autorizada, ela será eventualmente confirmada ou desfeita, evitando "limbo" financeiro.
2.  **UX:** O usuário não precisa esperar a rede voltar para sair da loja (o app diz "Aprovado" e cuida da confirmação depois).
3.  **Risco Controlado:** Não autorizamos risco offline, apenas garantimos a integridade do ciclo de vida.

## Consequências

**Positivas:**

- Redução de transações "pendentes" ou inconsistentes.
- Melhor experiência em locais com sinal intermitente (elevador, subsolo).

**Negativas:**

- Complexidade de sincronização (fila, retries, expiração).
- Risco de perda de dados se o app for desinstalado antes do envio (mitigado por persistência em disco).

## Conformidade

- Testes de caos (desligar rede após Authorize) devem validar se o Confirm é enviado ao religar.

## Referências

- [ADR-MUNINN-08: Idempotency Key](./ADR-MUNINN-08.md)
- Padrões de "Offline Sync" em mobile apps.
