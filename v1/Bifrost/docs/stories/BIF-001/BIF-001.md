# Épico: Simulador Transacional ISO8583:1993 Full-Stack (Parser, Rules & Socket)

**Autor:** Product Owner (Especialista em Pagamentos)
**Data:** 29 de Janeiro de 2026
**Versão:** 7.4
**Status:** Em Refinamento

## 1. Visão Geral

**Chave Jira:** SIM-ISO-CORE

Este épico abrange a construção de um Simulador de Bandeira/Emissor compatível
com a norma **ISO 8583:1993**. O sistema deve operar via Socket TCP
(Persistente/Não-Persistente), validar rigorosamente a estrutura das mensagens
recebidas e aplicar regras de negócio configuráveis.

O foco transacional é a mensagem **Financial Transaction (MTI 1200)**. O
simulador deve atuar como um "Autorizador", recebendo a venda, persistindo-a e
devolvendo a resposta (1210) com base em regras de Terminal (TID),
Estabelecimento (MID) e Valor (Centavos).

## 2. Anexos e Referências

- **ISO 8583:1993 spec** (Internal Link)

## 3. Definições de Qualidade Globais

### Global Definition of Ready (DoR)

- Especificação técnica dos campos (Tamanho, Tipo, Obrigatoriedade) validada
  conforme ISO 8583:1993 Annex C.
- Mapa de Bits de Request e Response definidos e validados.
- Dependências de infraestrutura (Banco de Dados, Docker) resolvidas.

### Global Definition of Done (DoD)

- **Cobertura:** > 90% Testes Unitários.
- **Testes Automatizados:** Testes de integração cobrindo fluxos de Sucesso,
  Erro de Negócio e Timeout.
- **Documentação:** Diagrama C4 e Diagrama de Sequência atualizados.
- **Persistência:** 100% das Requests e Responses salvas no banco.
- **Performance:** < 1s (exceto timeouts forçados).

## 4. Regras de Negócio Transversais (Source of Truth)

| ID             | Título                         | Descrição                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                    |
| :------------- | :----------------------------- | :----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **[RULE-001]** | Regra dos Centavos (Aprovação) | O simulador decide o Código de Resposta (DE 39) baseado nos centavos do valor (DE 4):<br>`xx,00` -> Aprovada ('00')<br>`xx,51` -> Saldo Insuficiente ('51')<br>`xx,05` -> Erro Genérico ('05')                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                               |
| **[RULE-002]** | Regra de Timeout               | Se um TID (terminal) ou MID (Estabelecimento) estiver configurado com a flag `TIMEOUT`, o simulador deve forçar um `sleep` de **35 segundos** antes de responder (ou encerrar a conexão, configurável). A regra de timeout deve ser aplicada antes de qualquer outra regra de negócio. A flag do TID tem prioridade sobre a flag do MID.<br><br>**Cenários de aplicação da regra:**<br><br> Se o TID não estiver configurado com a flag timeout, mas o MID estiver, o simulador **não deve aplicar a regra de timeout**<br> Se o TID estiver configurado com a flag timeout, mas o MID não estiver, o simulador **deve aplicar a regra de timeout** <br> Se ambos estiverem configurados com a flag timeout, o simulador **deve aplicar a regra de timeout** |

## 5. Índice de Histórias

| ID                                                         | Título                              | Dependências (Blocked By) |
| :--------------------------------------------------------- | :---------------------------------- | :------------------------ |
| [STORY-001](./STORY_STORY-001_InfraSocketEcho.md)          | Infraestrutura Socket e Echo Test   | -                         |
| [STORY-002](./STORY_STORY-002_VendaDebito.md)              | Venda Financeira Débito (1200)      | STORY-001                 |
| [STORY-003](./STORY_STORY-003_VendaCreditoParcelado.md)    | Venda Crédito e Parcelado (1200)    | STORY-002                 |
| [STORY-004](./STORY_STORY-004_CancelamentoDesfazimento.md) | Cancelamento e Desfazimento (1420)  | STORY-002                 |
| [STORY-005](./STORY_STORY-005_TransacoesTransporte.md)     | Transações de Transporte (MTT/KFT)  | STORY-002                 |
| [STORY-006](./STORY_STORY-006_RecuperacaoDebito.md)        | Recuperação de Débito em Transporte | STORY-005                 |
| [STORY-007](./STORY_STORY-007_TransacoesVoucher.md)        | Transações de Voucher (Benefício)   | STORY-002                 |
| [STORY-008](./STORY_STORY-008_PreAuthCaptura.md)           | Pré-Auth (1100) e Captura (1200)    | STORY-002                 |
| [STORY-009](./STORY_STORY-009_CadastroEstabelecimentos.md) | API de Cadastro de Estabelecimentos | -                         |
| [STORY-010](./STORY_STORY-010_SubAdquirenteDebito.md)      | Venda Débito Sub-Adquirente         | STORY-002                 |
| [STORY-011](./STORY_STORY-011_SubAdquirenteCredito.md)     | Venda Crédito Sub-Adquirente        | STORY-003, STORY-010      |
| [STORY-012](./STORY_STORY-012_SubAdquirenteVoucher.md)     | Venda Voucher Sub-Adquirente        | STORY-007, STORY-010      |
