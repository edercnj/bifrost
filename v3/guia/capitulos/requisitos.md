# O que precisa ser verdade

O resultado esperado é uma compra explicável de ponta a ponta e uma falha de cliente que se consegue conter. Os requisitos abaixo valem para mais de uma jornada. Cada ficha detalha o comportamento e o teste correspondente.

## Quem participa das decisões

| Interessado | Necessidade | Evidência e responsabilidade proposta |
|---|---|---|
| Comprador e loja | Sem cobrança indevida, com via recuperável | Produto valida linguagem e desfecho nos três canais. Lojista indica como finaliza. |
| Integradora e fabricante do canal | Contrato estável e recuperável após reinício | Integradora prova persistência da referência e reenvio correto por versão. |
| Adquirente, bandeira e emissor | Mensagens e vínculos compreendidos | Homologação registra regras de cada produto junto à adquirente, inclusive silêncio e consulta. |
| Operação e suporte financeiro | Descobrir origem, estado e pendência | Plantão demonstra caso com resposta tardia e encaminhamento para conferência. |
| Risco, segurança e privacidade | Limitar acesso e exposição, reagir a fraude | Responsáveis validam permissões, vigência, revogação e trilha. |
| Plataforma e custos | Mudar destino e dimensionar reserva | Engenharia comprova independência, uso, folga e retorno. Comercial delimita a garantia vendida. |
| Engenharia e qualidade | Entregar incrementos verificáveis | Autoria entrega testes e versões. Revisão independente confronta resultados com a jornada. |

## Requisitos funcionais e aceite

- **RF01** · Ativar só o vínculo aprovado, com produto e destino prontos. — OP10, OP12, RNF05, RNF06
- **RF02** · Separar autorização e confirmação explícita do cliente. — OP01, OP05, OP06, RNF01, RNF08
- **RF03** · Recuperar resultado e comprovante nos canais integrados. — OP01, OP07, OP08, RNF01, RNF08
- **RF04** · Arbitrar o desfazimento e verificar compensações incertas. — OP01, OP06, OP07, RNF01, RNF03
- **RF05** · Devolver um valor dentro do saldo e preservar a ligação com a venda. — OP07, OP12, OP16, RNF01, RNF03
- **RF06** · Conter excesso por filial e por integradora mantendo vendas. — OP11, OP12, OP13, RNF02, RNF04
- **RF07** · Bloquear e isolar por fraude, com revisão para liberar. — OP09, OP13, RNF02, RNF06
- **RF08** · Alocar e mudar destino com continuidade de consulta. — OP11, OP12, OP14, RNF03, RNF05
- **RF09** · Provisionar e reconciliar infraestrutura sob demanda. — OP02, OP11, RNF03, RNF09
- **RF10** · Distinguir falha de registro e falha de publicação. — OP05, OP15, RNF01, RNF05, RNF08
- **RF11** · Versionar dialetos, tabelas e regras por parceiro. — OP03, OP10, OP16, RNF05, RNF07
- **RF12** · Emitir, renovar, revogar e auditar identidades de cada canal. — OP09, OP12, RNF06
- **RF13** · Validar protocolos e simular falhas repetíveis. — OP02, OP03, OP04, RNF07, RNF09
- **RF14** · Tratar pré-autorização, expiração e captura vinculada. — OP17, RNF01, RNF07
- **RF15** · Qualificar transporte, benefícios e facilitadores separadamente. — OP18, RNF01, RNF07
- **RF16** · Acompanhar no console o estado e a idade de cada pendência. — OP14, OP15, RNF05, RNF08

## Qualidade exigida por cenário

| ID | Requisito e medida | Situação de prova |
|---|---|---|
| RNF01 | Integridade da compra. Zero segunda cobrança ou desfazimento não solicitado pelo gateway nos ensaios de recuperação. | Repetir pedido no mesmo segundo, após reinício e em outro ambiente. Contar efeitos externos e conferir o comprovante. |
| RNF02 | Isolamento. A fila de consulta de um grupo não consome a capacidade de venda dos demais. | Comparar controle saudável sob quatro rajadas. Fixar carga, p99 e margem aceitável antes do ensaio. |
| RNF03 | Recuperação. Um dono de escrita por vínculo, origem histórica preservada e objetivo de retirada de Stamp da SPEC-035. | Cortar comunicação, conferir gerações e demonstrar devolução da compra anterior. |
| RNF04 | Desempenho. Publicar percentis regional e por parceiro, erros e volume. | Metas históricas p95 do Huginn abaixo de 150 ms e p99 regional abaixo de 200 ms. Fixar fronteiras e carga de referência antes de adotar como compromisso. |
| RNF05 | Atualidade. Medir tempo de propagação e idade real do dado em cada destino. | Interromper eventos e medir atraso de mapa, cadastro e relatório. Meta histórica abaixo de 5 s para mapa crítico e atraso de consumo. |
| RNF06 | Confiança e privacidade. Vínculo verificado, acesso mínimo e operação sensível auditável. | Revogar durante troca de rota, conferir propagação, negar acesso cruzado e revisar registros filtrados. |
| RNF07 | Evolução de protocolo. Preservar versão e conteúdo das operações abertas. | Comparar bytes com vetor independente, atualizar perfil e confirmar compra antiga. |
| RNF08 | Operabilidade. Toda pendência tem origem, idade, responsável e próxima ação. | Reconstituir A17 entre canais, filas, histórico e comprovante com o relatório atrasado. |
| RNF09 | Reprodutibilidade. Provar a mesma revisão de ponta a ponta. | Ambiente limpo, contrato versionado, parâmetros fixados, execução e retorno documentados. |

Os limites de capacidade por cliente, a duração de retenção da via e as janelas por adquirente não foram fixados nesta conversa. Usar os números de demonstração para experimento, nunca como compromisso contratado.

## Quando o trabalho pode avançar

Para entrar em desenvolvimento, o objetivo precisa de ator, cenário, estado de partida, interfaces, regras de exceção, dados de teste e responsável pelo aceite. Deixar a parte materialmente indefinida em refinamento. Para encerrar, comprovar caminhos positivo e negativo, concorrência e retorno quando aplicáveis. Juntar versões, testes executados, falhas, itens ignorados, revisão, CI e evidência do comportamento visível.

A [matriz de navegação](../cobertura.html) conserva as fontes. O [plano de implementação](../plano.html) ordena dependências. Os [pacotes de trabalho](../forge.html) detalham tarefas e saídas.
