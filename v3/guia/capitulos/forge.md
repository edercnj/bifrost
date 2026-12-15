# Do desenho ao Forge

**Missão proposta** — permitir que um sistema integrado faça uma venda, confirme sua conclusão, recupere o comprovante e continue atendendo enquanto o Bifrost contém uma falha em outro cliente.

O [pacote em Markdown](../forge/MISSAO.md) e o [mapa em JSON](../forge/plano.json) preservam a ordem, as tarefas e as provas. São rascunhos para refinamento. Nenhum item foi criado no Forge. Os códigos locais não correspondem a números de Issues.

## Antes de abrir trabalho

1. Confirmar a revisão de cada repositório que receberá código. Vincular a missão aos objetivos de produto e engenharia. Registrar as regras do operador como critérios rastreáveis.
2. Para cada operação abaixo, escolher um repositório responsável. Se o trabalho atravessar repositórios, dividir por contrato, provedor, consumidor e integração. Registrar os pais, a ordem e a revisão de base no momento de abrir a operação.
3. Cada tarefa deve ter arquivos ou módulos próprios, entrada e saída, critério de aceitação e evidência. Uma tarefa não abre seu próprio PR no modelo de formulário consultado. A operação agrega revisão e entrega.
4. Antes de promover, anexar resultado do teste, SHA, versão do perfil, relatório de cenários, revisão independente, CI e plano de retorno. Manter em rascunho enquanto uma decisão material daquela fatia estiver aberta.

## Cinco objetivos para refinamento

- [O1 · Provar a comunicação](../forge/O1.md)
- [O2 · Preservar uma venda completa](../forge/O2.md)
- [O3 · Dar endereço e identidade](../forge/O3.md)
- [O4 · Limitar o impacto de falhas](../forge/O4.md)
- [O5 · Qualificar parceiros e produtos](../forge/O5.md)

A estrutura segue os campos dos modelos locais de objetivo, arquitetura de sistema e serviço, mapa de implementação, operação, tarefa e plano de teste. Os modelos exigem refinamento próprio por repositório. O material organiza os insumos e não simula o aceite do Forge.

[Fluxos por domínio em Markdown](../forge/FLUXOS.md) · [Requisitos e aceite](../requisitos.html) · [Matriz de cobertura](../cobertura.html)

## Pacotes de trabalho

- [OP01 · Fechar o vocabulário da venda](../forge/OP01.md)
- [OP02 · Subir um ambiente mínimo repetível](../forge/OP02.md)
- [OP03 · Fixar os bytes do contrato](../forge/OP03.md)
- [OP04 · Criar uma contraparte que também falha](../forge/OP04.md)
- [OP05 · Autorizar uma única vez](../forge/OP05.md)
- [OP06 · Receber a segunda requisição](../forge/OP06.md)
- [OP07 · Restituir a venda e o comprovante](../forge/OP07.md)
- [OP08 · Demonstrar os canais de ponta a ponta](../forge/OP08.md)
- [OP09 · Estabelecer confiança mínima](../forge/OP09.md)
- [OP10 · Vincular integradora, filial e produto](../forge/OP10.md)
- [OP11 · Preparar origem, reserva e contenção](../forge/OP11.md)
- [OP12 · Distribuir destino e proteger a origem](../forge/OP12.md)
- [OP13 · Conter a rajada sem perder vendas](../forge/OP13.md)
- [OP14 · Evacuar e retornar sem dois donos](../forge/OP14.md)
- [OP15 · Qualificar falhas parciais](../forge/OP15.md)
- [OP16 · Habilitar um perfil de adquirente](../forge/OP16.md)
- [OP17 · Acrescentar reserva e captura](../forge/OP17.md)
- [OP18 · Separar transporte, benefícios e facilitadores](../forge/OP18.md)

## Onde estão os insumos dos modelos do Forge

| Modelo observado | Onde começar | O que falta fixar na abertura |
|---|---|---|
| Objective | Problema e envolvidos nos cinco objetivos, [RF e RNF](../requisitos.html), jornadas e evidências | Responsável, indicadores de campo, recorte contratado e horizonte |
| Architecture System e Service | [Visão estática](../arquitetura.html), [implantação](../infra.html), contratos de cada serviço e [decisões](../decisoes.html) | Revisões permitidas e orçamento real de capacidade |
| Architecture Plan | Sequências da venda, reserva de capacidade, relações entre serviços e perfis | Interfaces definitivas e teste de compatibilidade de cada parceiro |
| Implementation Map | [Grafo de precedência e ordem de criação](../plano.html) | Bloqueios nativos e estimativas da equipe |
| Operation e Task | Pacote OP, três tarefas candidatas, escopo, falha, prova e retorno | Repositório e arquivos por tarefa, contratos da revisão selecionada e divisão em PRs |
| Test Plan | [Aceite por jornada](../jornadas.html), [variações](../trilhas.html), casos históricos e ensaio da b8583 | Ambiente, fixtures, testes unitários, integração, falha, desempenho e resultados da revisão executada |

A separação acima evita adivinhar pacotes Java, branches ou aprovações antes de decidir a superfície de cada entrega. Não confundir as pessoas atendidas pelo produto com os papéis dos especialistas de execução.

## O que conferir no próprio Forge

O [levantamento anterior](../lacunas-forge.html) registrou 16 lacunas sobre uma versão antiga do Forge. O clone local consultado para os formulários estava em `a8068c9577`. As lacunas antigas são hipóteses de verificação. Não se presume que a ferramenta atual importe este pacote automaticamente.

| Antes de iniciar | Ensaio de habilitação | Se faltar capacidade |
|---|---|---|
| Primeira operação | Preservar referências, critérios e bytes sintéticos na passagem para o plano | Vincular fonte imutável e digest, revisar a transcrição, não regenerar campos normativos por inferência. |
| Biblioteca e simulador | Rodar o projeto Java existente, teste de protocolo binário e verificação de contrato | Criar trabalho de habilitação explícito para o executor faltante. |
| Gestão e infraestrutura | Qualificar Quarkus, Go, recursos Kubernetes, Terraform, migração de banco e contratos de eventos | Separar a habilitação do Forge da feature Bifrost. Não reduzir o teste a compilação. |
| Piloto | Registrar provas de carga, falha, recuperação, revisão e retorno por revisão | Não avançar para uso real enquanto um requisito obrigatório não tiver evidência. |

O desenho foi comparado aos formulários de [Mission](https://github.com/edercnj/forge/blob/a8068c95776a62e43d10e6ddcdd4bba60ce46e11/.github/ISSUE_TEMPLATE/forge-mission.yml), [Engineering Objective](https://github.com/edercnj/forge/blob/a8068c95776a62e43d10e6ddcdd4bba60ce46e11/.github/ISSUE_TEMPLATE/forge-engineering-objective.yml), [Product Objective](https://github.com/edercnj/forge/blob/a8068c95776a62e43d10e6ddcdd4bba60ce46e11/.github/ISSUE_TEMPLATE/forge-product-objective.yml), [Operation](https://github.com/edercnj/forge/blob/a8068c95776a62e43d10e6ddcdd4bba60ce46e11/.github/ISSUE_TEMPLATE/forge-operation.yml) e [Task](https://github.com/edercnj/forge/blob/a8068c95776a62e43d10e6ddcdd4bba60ce46e11/.github/ISSUE_TEMPLATE/forge-task.yml).
