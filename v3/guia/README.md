# Bifrost V3 · Uma venda, um destino

Abra [index.html](index.html) em um navegador. A leitura principal e os desenhos funcionam localmente, sem servidor. A [edição contínua](continuo.html) une os 20 capítulos principais. Os anexos ficam disponíveis pelos links. Para ler em outro computador, descompacte a pasta inteira antes de abrir.

## Como percorrer o projeto

1. Acompanhe [a história da filial 05](livro.html) e [as regras confirmadas e em aberto](perguntas.html).
2. Entenda [a autorização e a confirmação](confirmacao.html), [a recuperação](venda.html) e [a arquitetura](arquitetura.html).
3. Explore os [cenários de rotas](index.html), a [capacidade](operacao.html) e os [bytes de uma mensagem](iso.html).
4. Consulte [as divergências](decisoes.html), [o teste da biblioteca](biblioteca.html), [os requisitos](requisitos.html) e [a ordem de construção](plano.html).
5. Localize uma [jornada](jornadas.html), seu [fluxo individual](trilhas.html), [operação para refinamento](forge.html) e [fonte](cobertura.html).

## Pinpad e adquirentes

O [capítulo 14](emv.html#pinpad) incorpora o [anexo da SPEC-032](../fase-3-control-plane/pinpad-abecs.md). A OP08 exercita o cliente com um dispositivo simulado, a OP10 publica os dados por rede e a OP12 integra as duas frentes. O [acervo TEF e ABECS](../referencias/tef-pinpad/README.md) fica ao lado das demais referências. O inventário e as páginas de origem continuam retratando a revisão histórica indicada. Consulte o Markdown atual para o schema por adquirente.

## Entrega para planejamento

- [Missão e cinco objetivos](forge/MISSAO.md), 18 operações com três tarefas candidatas cada e [dados estruturados](forge/plano.json).
- [Jornadas em Markdown](forge/JORNADAS.md) e [fluxos por domínio](forge/FLUXOS.md). São visões que se cruzam.
- [Inventário com hashes](forge/fontes.json) e [ocorrências de cenários por linha](forge/cenarios.json). Incluem versões, exemplos e duplicações históricas.
- `capitulos/` contém os textos por capítulo e fontes dos diagramas próprios em Mermaid. `figuras/` contém os SVGs. `provas/` contém o ensaio independente da b8583. Os arquivos de texto delimitados por barras verticais são bases de edição do catálogo. A edição HTML é estática, alterações no Markdown não atualizam automaticamente as páginas.

## Correção da leitura do tipo de mensagem

O [capítulo da b8583](capitulos/biblioteca.md) preserva o teste da revisão original e aponta para as correções da biblioteca e do simulador. Para executar o exemplo histórico, ajuste a variável `REPO` para o caminho local da biblioteca.

## Autoridade e limites

A orientação de produto de 15/12/2026 prevalece sobre as versões reunidas no acervo. O plano está em rascunho. A preparação não cria registros, executa tarefas ou concede aprovação no Forge. Não contempla liquidação Base 2. As referências externas dependem de acesso à rede e aos repositórios. A leitura do guia não requer os manuais originais.

Veja a [verificação da entrega](provas/VERIFICACAO.md).
