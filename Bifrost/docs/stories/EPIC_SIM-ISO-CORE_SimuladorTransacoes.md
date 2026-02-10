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

| ID                                                             | Título                              | Dependências (Blocked By) |
| :------------------------------------------------------------- | :---------------------------------- | :------------------------ |
| [SIM-FIN-000](./STORY_SIM-FIN-000_EngineMensageria.md)         | Engine de Mensageria ISO8583        | -                         |
| [SIM-FIN-001](./STORY_SIM-FIN-001_InfraSocketEcho.md)          | Infraestrutura Socket e Echo Test   | SIM-FIN-000               |
| [SIM-FIN-002](./STORY_SIM-FIN-002_VendaDebito.md)              | Venda Financeira Débito (1200)      | SIM-FIN-000, SIM-FIN-001  |
| [SIM-FIN-003](./STORY_SIM-FIN-003_VendaCreditoParcelado.md)    | Venda Crédito e Parcelado (1200)    | SIM-FIN-002               |
| [SIM-FIN-004](./STORY_SIM-FIN-004_CancelamentoDesfazimento.md) | Cancelamento e Desfazimento (1420)  | SIM-FIN-002               |
| [SIM-FIN-005](./STORY_SIM-FIN-005_TransacoesTransporte.md)     | Transações de Transporte (MTT/KFT)  | SIM-FIN-002               |
| [SIM-FIN-006](./STORY_SIM-FIN-006_RecuperacaoDebito.md)        | Recuperação de Débito em Transporte | SIM-FIN-005               |
| [SIM-FIN-007](./STORY_SIM-FIN-007_TransacoesVoucher.md)        | Transações de Voucher (Benefício)   | SIM-FIN-002               |
| [SIM-FIN-008](./STORY_SIM-FIN-008_PreAuthCaptura.md)           | Pré-Auth (1100) e Captura (1200)    | SIM-FIN-002               |
| [SIM-FIN-009](./STORY_SIM-FIN-009_CadastroEstabelecimentos.md) | API de Cadastro de Estabelecimentos | -                         |
| [SIM-FIN-010](./STORY_SIM-FIN-010_SubAdquirenteDebito.md)      | Venda Débito Sub-Adquirente         | SIM-FIN-002               |
| [SIM-FIN-011](./STORY_SIM-FIN-011_SubAdquirenteCredito.md)     | Venda Crédito Sub-Adquirente        | SIM-FIN-003, SIM-FIN-010  |
| [SIM-FIN-012](./STORY_SIM-FIN-012_SubAdquirenteVoucher.md)     | Venda Voucher Sub-Adquirente        | SIM-FIN-007, SIM-FIN-010  |
