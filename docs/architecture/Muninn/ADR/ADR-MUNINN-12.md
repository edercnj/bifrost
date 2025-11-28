# ADR-MUNINN-12: Rotação Automática de Identidade (Self-Rotation)

**Status:** Accepted
**Data:** 2025-11-28
**Decisores:** Bifrost SDK Team
**Impacto:** Muninn SDK, Svalinn

## Contexto

Certificados digitais têm validade finita (ex: 90 dias) por segurança.
Depender do usuário para atualizar o App ou realizar um processo manual de "Re-Onboarding" a cada 3 meses é inviável e gera atrito (churn).
O SDK precisa ser autônomo na gestão de sua própria identidade.

## Decisão

Implementar o padrão de **Self-Rotation** (Auto-Renovação) no SDK:

1.  **Monitoramento Ativo:** O SDK deve verificar a validade do seu certificado a cada inicialização.
2.  **Janela de Renovação:** Se a validade restante for menor que o limiar configurado (ex: 30 dias), inicia-se o processo de rotação.
3.  **Fluxo de Rotação:**
    - Gerar novo par de chaves no Secure Enclave.
    - Criar CSR assinado com a chave _nova_.
    - Autenticar a requisição de rotação no Svalinn usando o certificado _atual_ (ainda válido).
    - Substituir o certificado no Keystore após sucesso.
4.  **Falha Silenciosa:** Se a rotação falhar (rede, erro 500), o SDK continua operando com o certificado antigo e tenta novamente depois (Backoff), sem bloquear o usuário (enquanto o cert for válido).

## Justificativa

1.  **Continuidade de Negócio:** Evita paradas abruptas por expiração de certificado ("Timebomb").
2.  **Segurança:** Permite usar TTLs curtos (90 dias ou menos), o que é uma prática de segurança superior, sem impactar a operação.
3.  **Automação:** Remove o fator humano da manutenção de credenciais.

## Consequências

**Positivas:**

- Manutenção zero para o usuário final.
- Postura de segurança robusta com credenciais de curta duração.

**Negativas:**

- Lógica de estado complexa (Valid, NearExpiry, Expired).
- Risco de "Lockout" se o dispositivo ficar offline por mais de 30 dias (o certificado expira e a rotação não roda).

## Conformidade

- O SDK deve ter logs claros de "Rotation Started", "Rotation Success", "Rotation Failed".
- O Svalinn deve aceitar o certificado antigo para assinar a renovação do novo.

## Referências

- [ADR-MUNINN-10: Zero Trust](./ADR-MUNINN-10.md)
- Práticas de Short-Lived Certificates (Netflix, Google).
