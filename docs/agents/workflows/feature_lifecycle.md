# Workflow: Ciclo Completo de Desenvolvimento de Feature

Este fluxo descreve como os comandos e subagentes se encaixam no ciclo de uma feature.

Etapas:

1. **Design de Arquitetura (se necessário)**
   - Comando: `design_architecture`
   - Subagente principal: Arquiteto
   - Saída: visão de arquitetura, decisões-chave, impactos esperados.

2. **Implementação da Feature**
   - Comando: `implement_feature`
   - Subagente principal: Desenvolvedor
   - Subagentes de apoio: Arquiteto, QA, Segurança
   - Saída: código implementado, testes básicos, plano de testes mais amplo.

3. **Code Review**
   - Comando: `code_review`
   - Subagentes: Desenvolvedor, Arquiteto, Segurança, Observabilidade
   - Saída: lista de melhorias, ajustes de código e riscos identificados.

4. **Revisão de Segurança**
   - Comando: `security_review`
   - Subagentes: Segurança, Desenvolvedor, Infra
   - Saída: recomendações de mitigação, ajustes em código/IaC.

5. **Análise de Performance (quando relevante)**
   - Comando: `performance_analysis`
   - Subagentes: Observabilidade, Desenvolvedor, Arquiteto
   - Saída: hipóteses de gargalos e recomendações concretas.

6. **Refatorações Localizadas**
   - Comando: `refactor`
   - Subagente principal: Desenvolvedor
   - Subagentes de apoio: QA, Arquiteto
   - Saída: código mais limpo, modular e sustentável.

7. **Planejamento e Execução de Testes**
   - Comando: `run_tests`
   - Subagentes: QA, Desenvolvedor, Observabilidade
   - Saída: suíte de testes adequada ao risco da mudança.

Cada etapa pode ser executada chamando o comando correspondente no ambiente do Claude Code e instruindo o agente a usar a persona/subagente adequado.
